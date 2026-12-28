import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../config/ui_config.dart';
import '../../model/gallery_image.dart';
import '../../plugin/plugin_models.dart';
import '../../service/gallery_download/gallery_download_service.dart';
import '../../utils/uuid_util.dart';
import '../../widget/eh_image.dart';
import '../../widget/loading_state_indicator.dart';
import 'plugin_comic_detail_page_logic.dart';
import 'plugin_comic_detail_page_state.dart';

/// Detail page of a plugin comic: cover, meta info, tags and a thumbnail
/// grid; tapping any image or the read button opens the host read page.
class PluginComicDetailPage extends StatelessWidget {
  /// Unique per page instance: several detail pages may sit in the route
  /// stack at the same time, each with its own comic.
  final String tag = newUUID();

  PluginComicDetailPage({Key? key}) : super(key: key);

  late final PluginComicDetailPageLogic logic = Get.put(PluginComicDetailPageLogic(), tag: tag);

  PluginComicDetailPageState get state => logic.state;

  @override
  Widget build(BuildContext context) {
    return GetBuilder<PluginComicDetailPageLogic>(
      id: logic.bodyId,
      global: false,
      init: logic,
      builder: (_) => Scaffold(
        backgroundColor: UIConfig.backGroundColor(context),
        appBar: AppBar(
          title: Text(state.comic.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          centerTitle: true,
        ),
        body: SafeArea(
          child: state.loadingState == LoadingState.loading || state.loadingState == LoadingState.error
              ? Center(
                  child: state.loadingState == LoadingState.error && state.errorMsg != null
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            LoadingStateIndicator(
                              loadingState: state.loadingState,
                              errorTapCallback: logic.fetchDetail,
                            ),
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                state.errorMsg!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.3,
                                  color: Theme.of(context).colorScheme.outline,
                                ),
                              ),
                            ),
                          ],
                        )
                      : LoadingStateIndicator(
                          loadingState: state.loadingState,
                          errorTapCallback: logic.fetchDetail,
                        ),
                )
              : CustomScrollView(
                    physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                    scrollBehavior: UIConfig.scrollBehaviourWithScrollBarWithMouse,
                    slivers: [
                      SliverToBoxAdapter(child: _buildHeader(context)),
                      _buildThumbnailGrid(context),
                      const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
                    ],
                  ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    ThemeData theme = Theme.of(context);
    PluginComicDetail? detail = state.detail;
    PluginComic comic = detail?.comic ?? state.comic;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(UIConfig.detailsPageCoverBorderRadius),
            child: SizedBox(
              width: UIConfig.detailsPageCoverWidth,
              height: UIConfig.detailsPageCoverWidth / 0.75,
              child: Container(
                color: theme.colorScheme.surfaceContainerHighest,
                child: _buildCover(context, comic),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  comic.title,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.3),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (comic.category != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          comic.category!,
                          style: TextStyle(fontSize: 12, height: 1.3, color: theme.colorScheme.onSecondaryContainer),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (comic.pageCount != null)
                      Text(
                        '${comic.pageCount}P',
                        style: TextStyle(fontSize: 12, height: 1.3, color: theme.colorScheme.outline),
                      ),
                  ],
                ),
                if (detail != null && detail.tags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (String tag in detail.tags)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: UIConfig.ehTagBackGroundColor(context),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(tag, style: const TextStyle(fontSize: 12, height: 1.3)),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => logic.startReading(),
                  icon: const Icon(Icons.play_arrow, size: 20),
                  label: Text('pluginStartReading'.tr),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Cover of a plugin comic in either transport, same as the list page.
  Widget _buildCover(BuildContext context, PluginComic comic) {
    PluginImage? image = comic.coverImage;
    if (image == null) {
      return Icon(Icons.image_outlined, size: 40, color: Theme.of(context).colorScheme.outline);
    }
    if (image.path != null) {
      return EHImage(
        galleryImage: GalleryImage(url: '', path: image.path!, downloadStatus: DownloadStatus.downloaded),
        fit: BoxFit.cover,
        forceFadeIn: false,
      );
    }
    return EHImage(
      galleryImage: GalleryImage(url: image.url!),
      fit: BoxFit.cover,
      forceFadeIn: false,
    );
  }

  Widget _buildThumbnailGrid(BuildContext context) {
    PluginComicDetail? detail = state.detail;
    List<PluginImage> images = detail?.pluginImages ?? const [];

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          int crossAxisCount = (constraints.crossAxisExtent / 150).floor().clamp(2, 8);
          return SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 0.75,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => _buildThumbnail(context, index, images[index]),
              childCount: images.length,
            ),
          );
        },
      ),
    );
  }

  Widget _buildThumbnail(BuildContext context, int index, PluginImage image) {
    ThemeData theme = Theme.of(context);

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => logic.handleTapThumbnail(index),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              color: theme.colorScheme.surfaceContainerHighest,
              child: EHImage(
                galleryImage: image.path != null
                    ? GalleryImage(url: '', path: image.path!, downloadStatus: DownloadStatus.downloaded)
                    : GalleryImage(url: image.url!),
                fit: BoxFit.cover,
                forceFadeIn: false,
              ),
            ),
          ),
          Positioned(
            right: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '${index + 1}',
                style: const TextStyle(fontSize: 11, height: 1.3, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
