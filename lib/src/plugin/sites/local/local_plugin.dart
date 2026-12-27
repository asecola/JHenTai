import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;

import '../../../model/gallery_image.dart';
import '../../../service/gallery_download/gallery_download_service.dart';
import '../../../service/local_gallery_service.dart';
import '../../../service/log.dart';
import '../../../service/path_service.dart';
import '../../../setting/download_setting.dart';
import '../../../utils/file_util.dart';
import '../../../widget/loading_state_indicator.dart';
import '../../plugin_exception.dart';
import '../../plugin_models.dart';
import '../../site_plugin.dart';
import 'local_gallery_mapper.dart';

/// Plugin exposing the host's own local galleries as a site: the scan result
/// of [LocalGalleryService] over downloadSetting.extraGalleryScanPath. No
/// network is involved - covers and images are local file paths carried in
/// PluginImage.path / PluginComic.coverPath and rendered by EHImage's file
/// mode, exactly like the local gallery download page does.
///
/// Entries: one 'all' entry plus one entry per scan root directory when
/// there are several (grouping is done by path prefix filtering, reusing
/// the service's scan instead of re-scanning).
class LocalPlugin extends SitePlugin {
  @override
  String get id => 'local';

  @override
  String get name => '本地';

  @override
  IconData get iconData => Icons.folder_special;

  @override
  bool get editableBaseUrl => false;

  @override
  String get defaultBaseUrl => '';

  List<String> get scanRoots => downloadSetting.extraGalleryScanPath;

  /// Image paths per gallery directory (same relative shape as the
  /// service's GalleryImage.path, so the picked cover is directly usable
  /// by EHImage), natural-ordered, used to apply the owner-fixed cover
  /// rule without touching the service's own scan result. Cleared on
  /// refresh so renamed files are picked up.
  final Map<String, List<String>> _imagePathsCache = {};

  @override
  List<PluginEntry> get entries {
    List<PluginEntry> result = [
      PluginEntry(id: 'all', label: 'pluginEntryAll', path: pluginLocalRootPath, paginated: false),
    ];
    for (String root in scanRoots) {
      if (root.isEmpty) {
        continue;
      }
      List<String> segments = root.split(Platform.pathSeparator).where((String s) => s.isNotEmpty).toList();
      String label = segments.isEmpty ? root : segments.last;
      result.add(PluginEntry(id: root, label: label, path: root, paginated: false));
    }
    return result;
  }

  @override
  String? get settingsSummary {
    List<String> scanPaths = scanRoots;
    if (scanPaths.isEmpty) {
      return 'pluginLocalSummaryNotConfigured';
    }
    return scanPaths.first;
  }

  @override
  String? get emptyListHint {
    if (scanRoots.isEmpty) {
      return 'pluginLocalEmptyHint';
    }
    return 'pluginLocalNoGalleryHint';
  }

  @override
  Future<void> onRefresh() async {
    await localGalleryService.refreshLocalGalleries();
    _imagePathsCache.clear();
  }

  /// Progress key is 'local:<gallery path>': the directory path is the stable
  /// identity across refreshes and cover-file renames, and matches the
  /// '<pluginId>:<id>' shape the other plugins use.
  @override
  String readProgressKey(PluginComic comic) => localReadProgressKey(comic.id);

  /// The startup scan of localGalleryService may still be running when the
  /// user opens this plugin right after app start; wait (bounded) so the
  /// first list is not a false empty one.
  Future<void> _waitForScan() async {
    for (int i = 0; i < 60 && localGalleryService.loadingState == LoadingState.loading; i++) {
      await Future.delayed(const Duration(milliseconds: 250));
    }
  }

  List<String> _imagePathsOf(LocalGallery gallery) {
    List<String>? cached = _imagePathsCache[gallery.path];
    if (cached != null) {
      return cached;
    }
    List<String> paths = [];
    try {
      String visibleDir = pathService.getVisibleDir().path;
      paths = Directory(gallery.path)
          .listSync()
          .whereType<File>()
          .where((File file) => FileUtil.isImageExtension(file.path))
          .map((File file) => p.relative(file.path, from: visibleDir))
          .toList();
    } catch (e, stack) {
      log.error('LocalPlugin list images failed: ' + gallery.path, e, stack);
    }
    paths.sort(FileUtil.naturalCompare);
    _imagePathsCache[gallery.path] = paths;
    return paths;
  }

  List<LocalGalleryBrief> _briefs() {
    List<LocalGalleryBrief> briefs = [];
    for (LocalGallery gallery in localGalleryService.allGalleries) {
      List<String> imagePaths = _imagePathsOf(gallery);
      briefs.add(LocalGalleryBrief(
        title: gallery.title,
        path: gallery.path,
        coverPath: gallery.cover.path,
        imageCount: imagePaths.length,
        imagePathsInNaturalOrder: imagePaths,
      ));
    }
    return briefs;
  }

  /// Galleries under [entry]: 'all' keeps everything, any other entry id is
  /// a scan root directory and keeps its subtree only. Paths are compared with
  /// '/' separators on every platform, otherwise a Windows scan root would
  /// never match gallery paths that carry backslashes.
  List<LocalGalleryBrief> _briefsOf(PluginEntry entry) {
    List<LocalGalleryBrief> briefs = _briefs();
    if (entry.id == 'all') {
      return briefs;
    }
    String root = entry.id.replaceAll('\\', '/');
    if (!root.endsWith('/')) {
      root = root + '/';
    }
    return [
      for (LocalGalleryBrief brief in briefs)
        if (brief.path.replaceAll('\\', '/').startsWith(root)) brief,
    ];
  }

  @override
  Future<PluginListResult> fetchList(PluginEntry entry, int page, {String? nextUrl}) async {
    if (page > 1) {
      return PluginListResult(const [], null);
    }
    await _waitForScan();
    return PluginListResult(mapLocalGalleriesToComics(_briefsOf(entry)), null);
  }

  @override
  Future<PluginListResult> search(String keyword, int page) async {
    if (page > 1) {
      return PluginListResult(const [], null);
    }
    await _waitForScan();
    List<PluginComic> comics = mapLocalGalleriesToComics(_briefs());
    return PluginListResult(filterLocalComicsByTitle(comics, keyword), null);
  }

  @override
  Future<PluginComicDetail> fetchDetail(PluginComic comic) async {
    await _waitForScan();

    LocalGallery gallery = LocalGallery(
      title: comic.title,
      path: comic.id,
      cover: GalleryImage(url: '', path: comic.coverPath, downloadStatus: DownloadStatus.downloaded),
    );

    List<GalleryImage> images;
    try {
      images = localGalleryService.getGalleryImages(gallery);
    } catch (e, stack) {
      log.error('LocalPlugin fetchDetail failed: ' + comic.id, e, stack);
      throw PluginSiteException(message: 'pluginLocalGalleryMissing'.tr);
    }

    if (images.isEmpty) {
      throw PluginSiteException(message: 'pluginLocalGalleryMissing'.tr);
    }

    return PluginComicDetail(
      comic: comic,
      imageUrls: const [],
      images: [for (GalleryImage image in images) PluginImage.path(image.path!)], 
      tags: const [],
    );
  }
}
