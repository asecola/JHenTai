import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../enum/config_enum.dart';
import '../../model/gallery_image.dart';
import '../../model/read_page_info.dart';
import '../../plugin/plugin_download_service.dart';
import '../../plugin/plugin_library_data.dart';
import '../../plugin/plugin_library_service.dart';
import '../../plugin/plugin_models.dart';
import '../../routes/routes.dart';
import '../../service/gallery_download/gallery_download_service.dart';
import '../../service/local_config_service.dart';
import '../../service/log.dart';
import '../../service/read_progress_service.dart';
import '../../utils/route_util.dart';
import '../../widget/loading_state_indicator.dart';
import 'plugin_comic_detail_page_state.dart';
import 'plugin_comic_list_page_state.dart';

class PluginComicDetailPageLogic extends GetxController {
  final String bodyId = 'pluginComicDetailBodyId';

  PluginComicDetailPageArgument get _argument => Get.arguments;

  late final PluginComicDetailPageState state =
      PluginComicDetailPageState(plugin: _argument.plugin, comic: _argument.comic);

  String get downloadKey =>
      PluginLibraryData.keyOf(state.plugin.id, state.comic.id);

  PluginComicSnapshot get _snapshot =>
      PluginComicSnapshot.fromComic(state.plugin.id, state.detail?.comic ?? state.comic);

  PluginDownloadProgress? get downloadProgress =>
      pluginDownloadService.progressOf(downloadKey);

  @override
  void onInit() {
    super.onInit();
    fetchDetail();
  }

  Future<void> fetchDetail() async {
    state.loadingState = LoadingState.loading;
    update([bodyId]);

    try {
      state.detail = await state.plugin.fetchDetail(state.comic);
      state.loadingState = LoadingState.success;
    } catch (e) {
      log.error('PluginComicDetailPage load failed: ${state.comic.detailUrl}', e);
      state.errorMsg = e.toString();
      state.loadingState = LoadingState.error;
    }
    update([bodyId]);
  }

  /// Toggle the favorite state of this comic (unique per site + comic id).
  Future<void> toggleFavorite() async {
    await pluginLibrary.toggleFavorite(_snapshot);
  }

  /// Open the host read page in local mode with prefilled images: the
  /// reading experience (layouts, progress, gestures) is fully reused.
  /// [initialIndex] defaults to the read progress recorded before.
  Future<void> startReading({int? initialIndex}) async {
    PluginComicDetail? detail = state.detail;
    if (detail == null || detail.pluginImages.isEmpty) {
      return;
    }

    String storageKey = state.plugin.readProgressKey(detail.comic);
    int index = initialIndex ?? 0;
    if (initialIndex == null) {
      String? progress = await localConfigService.read(configKey: ConfigEnum.readIndexRecord, subConfigKey: storageKey);
      index = int.tryParse(progress ?? '') ?? 0;
    }

    /// Unified images: local file paths come back as GalleryImage.path (the
    /// host's own local gallery pages render them exactly the same way),
    /// network urls stay plain urls - WebDAV credentials travel in request
    /// headers resolved by EHImage, not in the url.
    List<GalleryImage> images = [
      for (PluginImage image in detail.pluginImages)
        image.path != null
            ? GalleryImage(url: '', path: image.path!, downloadStatus: DownloadStatus.downloaded)
            : GalleryImage(url: image.url!),
    ];
    ReadPageInfo readPageInfo = ReadPageInfo(
      mode: ReadMode.local,
      galleryTitle: detail.comic.title,
      galleryUrl: detail.comic.detailUrl,
      initialIndex: index.clamp(0, images.length - 1),
      pageCount: images.length,
      readProgressRecordStorageKey: storageKey,
      images: images,
      useSuperResolution: false,
    );

    /// Record the visit when reading starts; the same comic updates its
    /// existing history entry instead of stacking duplicates.
    await pluginLibrary.recordHistory(
      PluginComicSnapshot.fromComic(state.plugin.id, detail.comic),
      readPage: readPageInfo.initialIndex + 1,
    );
    await toRoute(Routes.read, arguments: readPageInfo);

    /// Reading page writes progress on exit; prefer its synchronous cache to
    /// avoid racing the unawaited DB flush, then keep the history entry's page
    /// number in sync without changing its visit time.
    String? finalProgress = await localConfigService.read(
      configKey: ConfigEnum.readIndexRecord,
      subConfigKey: storageKey,
    );
    int? reached = readProgressService.cachedReadProgress(storageKey) ?? int.tryParse(finalProgress ?? '');
    if (reached != null) {
      await pluginLibrary.updateHistoryReadPage(
        state.plugin.id,
        state.comic.id,
        reached + 1,
      );
    }
  }

  void handleTapThumbnail(int index) {
    if (state.loadingState != LoadingState.success) {
      return;
    }
    startReading(initialIndex: index);
  }

  /// Site tag: jump to the site's list page and search with the tag keyword.
  void handleTapTag(String tag) {
    toRoute(
      Routes.pluginComicList,
      arguments: PluginComicListPageArgument(plugin: state.plugin, keyword: tag),
    );
  }

  /// Custom tag: filter the site's list by this user-defined tag.
  void handleTapCustomTag(String tag) {
    toRoute(
      Routes.pluginComicList,
      arguments: PluginComicListPageArgument(plugin: state.plugin, customTag: tag),
    );
  }

  Future<void> handleRemoveCustomTag(String tag) async {
    await pluginLibrary.removeCustomTag(state.plugin.id, state.comic.id, tag);
  }

  Future<void> handleAddCustomTag() async {
    TextEditingController controller = TextEditingController();
    bool? confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: Text('pluginAddCustomTag'.tr),
        content: TextField(
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => Get.back<bool>(result: true),
          decoration: InputDecoration(
            hintText: 'pluginCustomTagHint'.tr,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Get.back<bool>(result: false), child: Text('cancel'.tr)),
          TextButton(onPressed: () => Get.back<bool>(result: true), child: Text('OK'.tr)),
        ],
      ),
    );
    controller.dispose();
    if (confirmed != true) {
      return;
    }
    await pluginLibrary.addCustomTag(state.plugin.id, state.comic.id, controller.text);
  }

  Future<void> startDownload() async {
    PluginComicDetail? detail = state.detail;
    if (detail == null || state.plugin.id == 'local') {
      return;
    }
    await pluginDownloadService.startDownload(state.plugin, detail.comic, detail);
  }

  void cancelDownload() => pluginDownloadService.cancel(downloadKey);
}
