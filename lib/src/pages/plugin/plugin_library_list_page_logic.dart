import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../plugin/plugin_library_data.dart';
import '../../plugin/plugin_library_service.dart';
import '../../plugin/plugin_registry.dart';
import '../../plugin/site_plugin.dart';
import '../../routes/routes.dart';
import '../../utils/route_util.dart';
import 'plugin_comic_detail_page_state.dart';
import 'plugin_library_list_page_state.dart';

class PluginLibraryListPageLogic extends GetxController {
  final String bodyId = 'pluginLibraryListBodyId';
  final String filterId = 'pluginLibraryListFilterId';

  late final PluginLibraryListPageState state;

  PluginLibraryListPageLogic({required PluginLibraryListMode mode}) {
    state = PluginLibraryListPageState(mode: mode);
  }

  bool get isHistory => state.mode == PluginLibraryListMode.history;

  List<PluginComicSnapshot> get items {
    List<PluginComicSnapshot> source = isHistory ? pluginLibrary.history : pluginLibrary.favorites;
    String? tag = state.selectedTag;
    if (tag == null) {
      return source;
    }
    return source
        .where((item) => pluginLibrary.hasCustomTag(item.pluginId, item.comicId, tag))
        .toList();
  }

  /// Custom tags that actually occur in this list.
  List<String> get availableTags {
    Set<String> tags = {};
    List<PluginComicSnapshot> source = isHistory ? pluginLibrary.history : pluginLibrary.favorites;
    for (PluginComicSnapshot item in source) {
      tags.addAll(pluginLibrary.customTagsOf(item.pluginId, item.comicId));
    }
    List<String> result = tags.toList()..sort();
    return result;
  }

  SitePlugin? pluginOf(String pluginId) => PluginRegistry.byId(pluginId);

  void handleToggleTag(String tag) {
    state.selectedTag = state.selectedTag == tag ? null : tag;
    update([filterId, bodyId]);
  }

  void handleTapItem(PluginComicSnapshot item) {
    SitePlugin? plugin = pluginOf(item.pluginId);
    if (plugin == null) {
      return;
    }
    toRoute(
      Routes.pluginComicDetail,
      arguments: PluginComicDetailPageArgument(plugin: plugin, comic: item.toComic()),
    );
  }

  Future<void> handleRemoveItem(PluginComicSnapshot item) async {
    if (isHistory) {
      await pluginLibrary.removeHistory(item.pluginId, item.comicId);
    } else {
      await pluginLibrary.removeFavorite(item.pluginId, item.comicId);
    }
  }

  Future<void> handleClearHistory() async {
    bool? confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: Text('pluginClearHistory'.tr),
        actions: [
          TextButton(onPressed: () => Get.back<bool>(result: false), child: Text('cancel'.tr)),
          TextButton(onPressed: () => Get.back<bool>(result: true), child: Text('OK'.tr)),
        ],
      ),
    );
    if (confirmed == true) {
      await pluginLibrary.clearHistory();
      state.selectedTag = null;
      update([filterId, bodyId]);
    }
  }
}
