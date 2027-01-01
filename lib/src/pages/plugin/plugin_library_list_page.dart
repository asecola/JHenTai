import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../config/ui_config.dart';
import '../../model/gallery_image.dart';
import '../../plugin/plugin_library_data.dart';
import '../../plugin/plugin_library_service.dart';
import '../../service/gallery_download/gallery_download_service.dart';
import '../../widget/eh_image.dart';
import '../layout/mobile_v2/notification/tap_menu_button_notification.dart';
import 'plugin_library_list_page_logic.dart';
import 'plugin_library_list_page_state.dart';

/// Favorites and watch history of all site plugins, with custom-tag filtering.
class PluginLibraryListPage extends StatelessWidget {
  final bool showMenuButton;
  final PluginLibraryListMode mode;

  /// Tag separates the favorites and history controllers so both pages can
  /// coexist in the route stack with their own filter state.
  late final String logicTag = 'pluginLibraryList:${mode.name}';

  PluginLibraryListPage({Key? key, required this.mode, this.showMenuButton = false}) : super(key: key);

  PluginLibraryListPageLogic get logic =>
      Get.put<PluginLibraryListPageLogic>(PluginLibraryListPageLogic(mode: mode), tag: logicTag);

  @override
  Widget build(BuildContext context) {
    return GetBuilder<PluginLibraryListPageLogic>(
      tag: logicTag,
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
          title: Text((logic.isHistory ? 'pluginHistory' : 'pluginFavorites').tr),
          centerTitle: true,
          actions: [
            if (logic.isHistory)
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                tooltip: 'pluginClearHistory'.tr,
                onPressed: logic.handleClearHistory,
              ),
          ],
        ),
        body: GetBuilder<PluginLibraryService>(
          builder: (_) => SafeArea(
            child: Column(
              children: [
                _buildTagFilter(context),
                Expanded(
                  child: logic.items.isEmpty
                      ? Center(
                          child: Text(
                            (logic.isHistory ? 'pluginNoHistory' : 'pluginNoFavorites').tr,
                            style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.outline),
                          ),
                        )
                      : _buildGrid(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTagFilter(BuildContext context) {
    List<String> tags = logic.availableTags;
    if (tags.isEmpty) {
      return const SizedBox.shrink();
    }
    return GetBuilder<PluginLibraryListPageLogic>(
      tag: logicTag,
      id: logic.filterId,
      global: false,
      init: logic,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (String tag in tags)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(tag),
                    selected: logic.state.selectedTag == tag,
                    onSelected: (_) => logic.handleToggleTag(tag),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGrid(BuildContext context) {
    List<PluginComicSnapshot> items = logic.items;
    return LayoutBuilder(
      builder: (context, constraints) {
        int crossAxisCount = (constraints.maxWidth / 180).floor().clamp(2, 6);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 0.52,
          ),
          itemCount: items.length,
          itemBuilder: (_, index) => _buildCard(context, items[index]),
        );
      },
    );
  }

  Widget _buildCard(BuildContext context, PluginComicSnapshot item) {
    ThemeData theme = Theme.of(context);
    String? siteName = logic.pluginOf(item.pluginId)?.name;
    String subTitle = siteName ?? item.pluginId;
    int? readPage = logic.isHistory && item is PluginHistoryEntry ? item.readPage : null;
    if (readPage != null) {
      subTitle += ' · ' + 'pluginHistoryPage'.trParams({'page': '$readPage'});
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => logic.handleTapItem(item),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: _buildCover(context, item),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, height: 1.3),
                ),
              ),
              Text(
                subTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, height: 1.3, color: theme.colorScheme.outline),
              ),
            ],
          ),
        ),
        Positioned(
          right: 0,
          top: 0,
          child: IconButton(
            icon: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.close, size: 14, color: Colors.white),
            ),
            tooltip: (logic.isHistory ? 'pluginRemoveHistory' : 'pluginRemoveFavorite').tr,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () => logic.handleRemoveItem(item),
          ),
        ),
      ],
    );
  }

  Widget _buildCover(BuildContext context, PluginComicSnapshot item) {
    String? coverPath = item.coverPath;
    if (coverPath != null) {
      return EHImage(
        galleryImage: GalleryImage(url: '', path: coverPath, downloadStatus: DownloadStatus.downloaded),
        fit: BoxFit.cover,
        forceFadeIn: false,
      );
    }
    if (item.coverUrl != null) {
      return EHImage(
        galleryImage: GalleryImage(url: item.coverUrl!),
        fit: BoxFit.cover,
        forceFadeIn: false,
      );
    }
    return Icon(Icons.image_outlined, size: 40, color: Theme.of(context).colorScheme.outline);
  }
}
