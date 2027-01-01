import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../config/ui_config.dart';
import '../../model/gallery_image.dart';
import '../../plugin/plugin_download_service.dart';
import '../../plugin/plugin_library_service.dart';
import '../../plugin/plugin_models.dart';
import '../../service/gallery_download/gallery_download_service.dart';
import '../../utils/uuid_util.dart';
import '../../widget/eh_image.dart';
import '../../widget/loading_state_indicator.dart';
import 'plugin_comic_detail_page_logic.dart';
import 'plugin_comic_detail_page_state.dart';

/// Detail page of a plugin comic: cover, meta info, clickable tags, custom
/// tags, favorite/download/read actions and a thumbnail grid.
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
    List<String> tags = detail?.tags.isNotEmpty == true ? detail!.tags : comic.tags;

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
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [for (String tag in tags) _buildSiteTag(context, tag)],
                  ),
                ],
                const SizedBox(height: 8),
                _buildCustomTags(context),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => logic.startReading(),
                      icon: const Icon(Icons.play_arrow, size: 20),
                      label: Text('pluginStartReading'.tr),
                    ),
                    GetBuilder<PluginLibraryService>(
                      builder: (_) {
                        bool favorited = pluginLibrary.isFavorite(state.plugin.id, state.comic.id);
                        return FilledButton.tonalIcon(
                          onPressed: logic.toggleFavorite,
                          icon: Icon(favorited ? Icons.favorite : Icons.favorite_border, size: 20),
                          label: Text((favorited ? 'pluginUnfavorite' : 'pluginFavorite').tr),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildDownloadBar(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSiteTag(BuildContext context, String tag) {
    ThemeData theme = Theme.of(context);
    return Material(
      color: UIConfig.ehTagBackGroundColor(context),
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () => logic.handleTapTag(tag),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: Text(
            tag,
            style: TextStyle(fontSize: 12, height: 1.3, color: theme.colorScheme.primary),
          ),
        ),
      ),
    );
  }

  Widget _buildCustomTags(BuildContext context) {
    ThemeData theme = Theme.of(context);
    return GetBuilder<PluginLibraryService>(
      builder: (_) {
        List<String> customTags = pluginLibrary.customTagsOf(state.plugin.id, state.comic.id);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'pluginCustomTags'.tr,
                  style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
                ),
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: logic.handleAddCustomTag,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add, size: 14, color: theme.colorScheme.primary),
                        Text(
                          'pluginAddCustomTag'.tr,
                          style: TextStyle(fontSize: 12, color: theme.colorScheme.primary),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (customTags.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (String tag in customTags)
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.5)),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            onTap: () => logic.handleTapCustomTag(tag),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              child: Text(tag, style: const TextStyle(fontSize: 12, height: 1.3)),
                            ),
                          ),
                          InkWell(
                            onTap: () => logic.handleRemoveCustomTag(tag),
                            child: Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: Icon(Icons.close, size: 14, color: theme.colorScheme.outline),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildDownloadBar(BuildContext context) {
    ThemeData theme = Theme.of(context);
    return GetBuilder<PluginDownloadService>(
      id: logic.downloadKey,
      builder: (_) {
        if (state.plugin.id == 'local') {
          return OutlinedButton.icon(
            onPressed: null,
            icon: const Icon(Icons.check, size: 18),
            label: Text('pluginAlreadyLocal'.tr),
          );
        }
        PluginDownloadProgress? progress = logic.downloadProgress;
        if (progress == null) {
          return OutlinedButton.icon(
            onPressed: logic.startDownload,
            icon: const Icon(Icons.download, size: 18),
            label: Text('pluginDownload'.tr),
          );
        }
        if (progress.status == PluginDownloadStatus.downloading) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LinearProgressIndicator(value: progress.progress, minHeight: 3),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(
                    'pluginDownloading'.trParams({
                      'done': '${progress.completed}',
                      'total': '${progress.total}',
                    }),
                    style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: 'pluginCancel'.tr,
                    onPressed: logic.cancelDownload,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ],
          );
        }
        if (progress.status == PluginDownloadStatus.completed) {
          return Row(
            children: [
              Icon(Icons.check_circle_outline, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 4),
              Text('pluginDownloaded'.tr, style: TextStyle(fontSize: 12, color: theme.colorScheme.primary)),
              const SizedBox(width: 8),
              TextButton(
                onPressed: logic.startDownload,
                child: Text('pluginReDownload'.tr),
              ),
            ],
          );
        }
        return Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              progress.error ?? 'pluginDownloadFailed'.tr,
              style: TextStyle(fontSize: 12, color: theme.colorScheme.error),
            ),
            TextButton(onPressed: logic.startDownload, child: Text('pluginDownload'.tr)),
          ],
        );
      },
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
