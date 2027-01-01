import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../config/ui_config.dart';
import '../../model/gallery_image.dart';
import '../../plugin/plugin_models.dart';
import '../../service/gallery_download/gallery_download_service.dart';
import '../../widget/eh_image.dart';
import '../../widget/eh_wheel_speed_controller.dart';
import '../../utils/uuid_util.dart';
import '../../widget/loading_state_indicator.dart';
import '../layout/mobile_v2/notification/tap_menu_button_notification.dart';
import 'plugin_comic_list_page_logic.dart';
import 'plugin_comic_list_page_state.dart';

/// Comic list of one site plugin: entry chips, search field and a cover
/// grid, visually following the app's gallery list pages.
class PluginComicListPage extends StatelessWidget {
  /// Unique per page instance: the same plugin list page may be stacked more
  /// than once (e.g. via deep links), each with its own arguments.
  final String tag = newUUID();
  final bool showMenuButton;

  PluginComicListPage({Key? key, this.showMenuButton = false}) : super(key: key);

  late final PluginComicListPageLogic logic = Get.put(PluginComicListPageLogic(), tag: tag);

  PluginComicListPageState get state => logic.state;

  bool get searching => state.searchKeyword != null;

  @override
  Widget build(BuildContext context) {
    return GetBuilder<PluginComicListPageLogic>(
      id: logic.bodyId,
      global: false,
      init: logic,
      builder: (_) => Scaffold(
        backgroundColor: UIConfig.backGroundColor(context),
        appBar: AppBar(
          leading: showMenuButton
              ? IconButton(
                  icon: const Icon(Icons.menu, size: 20),
                  onPressed: () => TapMenuButtonNotification().dispatch(context),
                )
              : null,
          title: Text(state.plugin.name),
          centerTitle: true,
        ),
        body: SafeArea(
          child: NotificationListener<ScrollNotification>(
            onNotification: logic.onScrollNotification,
            child: EHWheelSpeedController(
              controller: state.scrollController,
              child: CustomScrollView(
                controller: state.scrollController,
                physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                scrollBehavior: UIConfig.scrollBehaviourWithScrollBarWithMouse,
                slivers: [
                  CupertinoSliverRefreshControl(
                    refreshTriggerPullDistance: UIConfig.refreshTriggerPullDistance,
                    onRefresh: logic.handlePullDown,
                  ),
                  SliverToBoxAdapter(child: _buildEntryBar(context)),
                  _buildGrid(context),
                  _buildLoadMoreIndicator(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEntryBar(BuildContext context) {
    return GetBuilder<PluginComicListPageLogic>(
      id: logic.entryId,
      global: false,
      init: logic,
      builder: (_) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextField(
                controller: state.searchController,
                textInputAction: TextInputAction.search,
                onSubmitted: logic.handleSearch,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: searching
                      ? IconButton(
                          icon: const Icon(Icons.cancel, size: 18),
                          onPressed: logic.handleClearSearch,
                        )
                      : null,
                  hintText: '${'pluginSearchHint'.tr} - ${state.plugin.name}',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
            if (state.customTag != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InputChip(
                    label: Text('${'pluginTagFilter'.tr}: ${state.customTag}'),
                    onDeleted: logic.handleClearCustomTag,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (PluginEntry entry in state.plugin.entries) _buildEntryChip(entry),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildEntryChip(PluginEntry entry) {
    return ChoiceChip(
      label: Text(entry.label.tr),
      selected: !searching && entry.id == state.selectedEntry.id,
      onSelected: (_) => logic.handleSelectEntry(entry),
    );
  }

  Widget _buildGrid(BuildContext context) {
    if (state.comics.isEmpty && state.loadingState != LoadingState.idle) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: GetBuilder<PluginComicListPageLogic>(
            id: logic.loadingStateId,
            global: false,
            init: logic,
            builder: (_) {
              Widget indicator = LoadingStateIndicator(
                loadingState: state.loadingState,
                errorTapCallback: logic.loadFirstPage,
                noDataTapCallback: logic.loadFirstPage,
              );
              String? hint = state.plugin.emptyListHint?.tr;
              if (state.errorMsg == null && state.tagKeywordSearch && state.plugin.id != 'sshs') {
                hint = 'pluginTagSearchLocalHint'.tr;
              }
              if (state.errorMsg == null && state.customTag != null) {
                hint = '${'pluginTagFilter'.tr}: ${state.customTag}';
              }
              if (state.errorMsg == null && hint == null) {
                return indicator;
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  indicator,
                  if (state.errorMsg != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        state.errorMsg!,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, height: 1.3, color: Theme.of(context).colorScheme.outline),
                      ),
                    ),
                  if (state.errorMsg == null && hint != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        hint,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, height: 1.3, color: Theme.of(context).colorScheme.outline),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          int crossAxisCount = (constraints.crossAxisExtent / 180).floor().clamp(2, 6);
          return SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 0.52,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => _buildComicCard(context, index),
              childCount: state.comics.length,
            ),
          );
        },
      ),
    );
  }

  Widget _buildComicCard(BuildContext context, int index) {
    PluginComic comic = state.comics[index];
    ThemeData theme = Theme.of(context);

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => logic.handleTapComic(index),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                color: theme.colorScheme.surfaceContainerHighest,
                child: _buildCover(context, comic),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              comic.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, height: 1.3),
            ),
          ),
          Row(
            children: [
              if (comic.category != null)
                Text(
                  comic.category!,
                  style: TextStyle(fontSize: 12, height: 1.3, color: theme.colorScheme.primary),
                ),
              const Spacer(),
              if (comic.pageCount != null)
                Text(
                  '${comic.pageCount}P',
                  style: TextStyle(fontSize: 12, height: 1.3, color: theme.colorScheme.outline),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Cover of a plugin comic in either transport: local file path (local
  /// plugin) or network url (web plugins). Both are rendered by EHImage.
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

  Widget _buildLoadMoreIndicator() {
    return SliverPadding(
      padding: const EdgeInsets.only(top: 12, bottom: 24),
      sliver: SliverToBoxAdapter(
        child: GetBuilder<PluginComicListPageLogic>(
          id: logic.loadingStateId,
          global: false,
          init: logic,
          builder: (_) => LoadingStateIndicator(
            loadingState: state.comics.isEmpty ? state.loadingState : LoadingState.success,
            errorTapCallback: logic.loadMore,
            height: 40,
          ),
        ),
      ),
    );
  }
}
