import 'package:get/get.dart';

import '../../enum/config_enum.dart';
import '../../model/gallery_image.dart';
import '../../model/read_page_info.dart';
import '../../plugin/plugin_models.dart';
import '../../service/gallery_download/gallery_download_service.dart';
import '../../plugin/site_plugin.dart';
import '../../routes/routes.dart';
import '../../service/local_config_service.dart';
import '../../service/log.dart';
import '../../utils/route_util.dart';
import '../../widget/loading_state_indicator.dart';
import 'plugin_comic_detail_page_state.dart';


class PluginComicDetailPageLogic extends GetxController {
  final String bodyId = 'pluginComicDetailBodyId';

  PluginComicDetailPageArgument get _argument => Get.arguments;

  late final PluginComicDetailPageState state =
      PluginComicDetailPageState(plugin: _argument.plugin, comic: _argument.comic);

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
    toRoute(Routes.read, arguments: readPageInfo);
  }

  void handleTapThumbnail(int index) {
    if (state.loadingState != LoadingState.success) {
      return;
    }
    startReading(initialIndex: index);
  }
}
