import 'dart:io';

import 'package:get/get.dart';
import 'package:path/path.dart' as p;

import '../service/gallery_download/download_path_resolver.dart';
import '../service/jh_service.dart';
import '../setting/download_setting.dart';
import '../utils/file_util.dart';
import 'plugin_exception.dart';
import 'plugin_http.dart';
import 'plugin_library_data.dart';
import 'plugin_models.dart';
import 'plugin_registry.dart';
import 'site_plugin.dart';

/// Status of one plugin comic's download, surfaced on the detail page.
enum PluginDownloadStatus { downloading, completed, failed }

class PluginDownloadProgress {
  final String key;
  final int completed;
  final int total;
  final PluginDownloadStatus status;
  final String? error;

  const PluginDownloadProgress({
    required this.key,
    required this.completed,
    required this.total,
    required this.status,
    this.error,
  });

  double get progress => total == 0 ? 0 : completed / total;
}

/// Downloads all images of a plugin comic into the host's local gallery scan
/// path so the result is immediately visible in the local plugin. Credentials
/// stay in request headers resolved by each plugin; urls and errors are never
/// logged with query strings or user info.
PluginDownloadService pluginDownloadService = PluginDownloadService();

class PluginDownloadService extends GetxController
    with JHLifeCircleBeanErrorCatch
    implements JHLifeCircleBean {
  static const int concurrency = 4;

  final Map<String, PluginDownloadProgress> _progress = {};
  final Set<String> _cancelled = {};

  @override
  Future<void> doInitBean() async {
    Get.put(this, permanent: true);
  }

  @override
  Future<void> doAfterBeanReady() async {}

  PluginDownloadProgress? progressOf(String key) => _progress[key];

  bool isDownloading(String key) =>
      _progress[key]?.status == PluginDownloadStatus.downloading;

  void cancel(String key) => _cancelled.add(key);

  /// Destination root reused from the host's download settings: the first
  /// configured local gallery scan path (what the local plugin reads), falling
  /// back to the main download path if no scan path is set.
  static String? targetRoot() {
    for (String path in downloadSetting.extraGalleryScanPath) {
      if (path.trim().isNotEmpty) {
        return path.trim();
      }
    }
    String fallback = downloadSetting.downloadPath.value.trim();
    return fallback.isEmpty ? null : fallback;
  }

  /// Stable, filesystem-safe directory name. The short hash of the composite
  /// key keeps two comics with the same sanitized title from overwriting each
  /// other.
  static String computeDirectoryName(
    String pluginId,
    String comicId,
    String title,
  ) {
    const int suffixLength = 9; // '-' + 8 hex digits
    String sanitized = DownloadPathResolver.computeSanitizedGalleryTitle(
      '[$pluginId] $title',
      suffixLength,
    ).trim();
    if (sanitized.isEmpty) {
      sanitized = 'plugin';
    }
    String hash = _shortHash(PluginLibraryData.keyOf(pluginId, comicId));
    return '$sanitized-$hash';
  }

  static String _shortHash(String input) {
    int hash = 0x811c9dc5;
    for (int i = 0; i < input.length; i++) {
      hash ^= input.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return (hash & 0xffffffff).toRadixString(16).padLeft(8, '0');
  }

  static String _extensionOf(String source) {
    String path = source;
    try {
      path = Uri.parse(source).path;
    } catch (_) {}
    String name = p.basename(path);
    int dot = name.lastIndexOf('.');
    if (dot >= 0) {
      String ext = name.substring(dot).toLowerCase();
      if (FileUtil.isImageExtension('x$ext')) {
        return ext;
      }
    }
    return '.jpg';
  }

  Future<void> startDownload(
    SitePlugin plugin,
    PluginComic comic,
    PluginComicDetail detail,
  ) async {
    String key = PluginLibraryData.keyOf(plugin.id, comic.id);
    if (isDownloading(key)) {
      return;
    }
    _cancelled.remove(key);

    List<PluginImage> images = detail.pluginImages;
    if (images.isEmpty) {
      _set(key, PluginDownloadProgress(
        key: key,
        completed: 0,
        total: 0,
        status: PluginDownloadStatus.failed,
        error: 'pluginDownloadFailed'.tr,
      ));
      return;
    }

    String? root = targetRoot();
    if (root == null) {
      _set(key, PluginDownloadProgress(
        key: key,
        completed: 0,
        total: images.length,
        status: PluginDownloadStatus.failed,
        error: 'pluginDownloadPathMissing'.tr,
      ));
      return;
    }

    Directory targetDir = Directory(
      p.join(root, computeDirectoryName(plugin.id, comic.id, comic.title)),
    );
    try {
      await targetDir.create(recursive: true);
    } catch (_) {
      _set(key, PluginDownloadProgress(
        key: key,
        completed: 0,
        total: images.length,
        status: PluginDownloadStatus.failed,
        error: 'pluginDownloadFailed'.tr,
      ));
      return;
    }

    _set(key, PluginDownloadProgress(
      key: key,
      completed: 0,
      total: images.length,
      status: PluginDownloadStatus.downloading,
    ));

    int nextIndex = 0;
    int done = 0;
    String? error;

    Future<void> worker() async {
      while (true) {
        if (_cancelled.contains(key)) {
          return;
        }
        int index = nextIndex++;
        if (index >= images.length) {
          return;
        }
        try {
          await _downloadOne(images[index], targetDir, index + 1, plugin);
        } catch (e) {
          error ??= _describeError(e);
        }
        done++;
        _set(key, PluginDownloadProgress(
          key: key,
          completed: done,
          total: images.length,
          status: PluginDownloadStatus.downloading,
        ));
      }
    }

    await Future.wait([
      for (int i = 0; i < concurrency; i++) worker(),
    ]);

    bool cancelled = _cancelled.remove(key);
    if (cancelled) {
      _set(key, PluginDownloadProgress(
        key: key,
        completed: done,
        total: images.length,
        status: PluginDownloadStatus.failed,
        error: 'pluginDownloadCancelled'.tr,
      ));
      return;
    }

    if (error != null) {
      _set(key, PluginDownloadProgress(
        key: key,
        completed: done,
        total: images.length,
        status: PluginDownloadStatus.failed,
        error: error,
      ));
      return;
    }

    /// Rescan so the newly downloaded directory appears in the local plugin
    /// right away, and clear its per-gallery image-path cache.
    try {
      await PluginRegistry.byId('local')?.onRefresh();
    } catch (_) {}

    _set(key, PluginDownloadProgress(
      key: key,
      completed: done,
      total: images.length,
      status: PluginDownloadStatus.completed,
    ));
  }

  Future<void> _downloadOne(
    PluginImage image,
    Directory targetDir,
    int index,
    SitePlugin plugin,
  ) async {
    // Resolve the source right before fetching so expiring direct links (115)
    // stay valid; headers (WebDAV Authorization) never enter the url.
    PluginDownloadSource source = await plugin.resolveDownloadSource(image);
    String ext = _extensionOf(source.url ?? source.path ?? '');
    File destination = File(p.join(targetDir.path, '$index$ext'));
    File temp = File('${destination.path}.part');

    try {
      List<int> bytes;
      if (source.path != null) {
        String filePath = source.path!;
        if (!p.isAbsolute(filePath) &&
            !RegExp(r'^[A-Za-z]:[\\/]').hasMatch(filePath)) {
          filePath =
              DownloadPathResolver.computeImageDownloadAbsolutePathFromRelativePath(filePath);
        }
        bytes = await File(filePath).readAsBytes();
      } else {
        bytes = await pluginHttp.getBytes(
          source.url!,
          headers: source.headers,
        );
      }
      await temp.writeAsBytes(bytes, flush: true);
      if (await destination.exists()) {
        await destination.delete();
      }
      await temp.rename(destination.path);
    } catch (_) {
      try {
        if (await temp.exists()) {
          await temp.delete();
        }
      } catch (_) {}
      rethrow;
    }
  }

  String _describeError(Object error) {
    if (error is PluginSiteException) {
      return error.message;
    }
    return 'pluginDownloadFailed'.tr;
  }

  void _set(String key, PluginDownloadProgress progress) {
    _progress[key] = progress;
    update([key]);
  }
}
