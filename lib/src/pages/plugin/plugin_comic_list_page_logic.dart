import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

import '../../plugin/plugin_library_service.dart';
import '../../plugin/plugin_models.dart';
import '../../plugin/site_plugin.dart';
import '../../service/log.dart';
import '../../widget/loading_state_indicator.dart';
import '../../routes/routes.dart';
import '../../utils/route_util.dart';
import 'plugin_comic_detail_page_state.dart';
import 'plugin_comic_list_page_state.dart';

class PluginComicListPageLogic extends GetxController {
  final String bodyId = 'pluginComicListBodyId';
  final String entryId = 'pluginComicListEntryId';
  final String loadingStateId = 'pluginComicListLoadingStateId';

  late final PluginComicListPageState state = _buildState();

  PluginComicListPageState _buildState() {
    Object? args = Get.arguments;
    if (args is PluginComicListPageArgument) {
      PluginComicListPageState result = PluginComicListPageState(plugin: args.plugin);
      if (args.customTag != null) {
        result.customTag = args.customTag;
      } else if (args.keyword != null) {
        result.searchKeyword = args.keyword;
        result.searchController.text = args.keyword!;
        result.tagKeywordSearch = true;
      }
      return result;
    }
    return PluginComicListPageState(plugin: args as SitePlugin);
  }

  @override
  void onInit() {
    super.onInit();
    loadFirstPage();
  }

  @override
  void onClose() {
    state.searchController.dispose();
    state.scrollController.dispose();
    super.onClose();
  }

  /// Load more when the scroll position comes close to the bottom.
  bool onScrollNotification(ScrollNotification notification) {
    if (notification.metrics.pixels > notification.metrics.maxScrollExtent - 600) {
      loadMore();
    }
    return false;
  }

  Future<void> handlePullDown() async {
    try {
      await state.plugin.onRefresh();
    } catch (e) {
      log.error('PluginComicListPage onRefresh failed', e);
      state.errorMsg = e.toString();
      update([loadingStateId]);
      return;
    }
    await loadFirstPage();
  }

  Future<void> handleSelectEntry(PluginEntry entry) async {
    state.searchController.clear();
    state.searchKeyword = null;
    state.customTag = null;
    state.tagKeywordSearch = false;
    state.selectedEntry = entry;
    update([entryId]);
    await loadFirstPage();
  }

  Future<void> handleSearch(String keyword) async {
    String trimmed = keyword.trim();
    if (trimmed.isEmpty) {
      return;
    }
    state.customTag = null;
    state.searchKeyword = trimmed;
    state.tagKeywordSearch = false;
    update([entryId]);
    await loadFirstPage();
  }

  Future<void> handleClearSearch() async {
    state.searchController.clear();
    state.searchKeyword = null;
    state.customTag = null;
    state.tagKeywordSearch = false;
    update([entryId]);
    await loadFirstPage();
  }

  Future<void> handleClearCustomTag() async {
    state.customTag = null;
    update([entryId]);
    await loadFirstPage();
  }

  void handleTapComic(int index) {
    PluginComic comic = state.comics[index];
    toRoute(
      Routes.pluginComicDetail,
      arguments: PluginComicDetailPageArgument(plugin: state.plugin, comic: comic),
    );
  }

  Future<void> loadFirstPage() async {
    state.comics = [];
    state.nextPageUrl = null;
    state.currentPage = 1;
    state.errorMsg = null;
    state.loadingState = LoadingState.loading;
    update([bodyId, loadingStateId]);

    await _loadPage(() => state.searchKeyword == null
        ? state.plugin.fetchList(state.selectedEntry, 1)
        : state.plugin.search(state.searchKeyword!, 1));
  }

  Future<void> loadMore() async {
    if (state.loadingState == LoadingState.loading || state.nextPageUrl == null) {
      return;
    }
    state.loadingState = LoadingState.loading;
    update([loadingStateId]);

    int nextPage = state.currentPage + 1;
    String? nextUrl = state.nextPageUrl;
    await _loadPage(() => state.searchKeyword == null
        ? state.plugin.fetchList(state.selectedEntry, nextPage, nextUrl: nextUrl)
        : state.plugin.search(state.searchKeyword!, nextPage));
    state.currentPage = nextPage;
  }

  Future<void> _loadPage(Future<PluginListResult> Function() fetch) async {
    try {
      PluginListResult result = await fetch();
      List<PluginComic> comics = result.comics;
      if (state.customTag != null) {
        String tag = state.customTag!;
        comics = comics
            .where((PluginComic comic) =>
                pluginLibrary.hasCustomTag(state.plugin.id, comic.id, tag))
            .toList();
      }
      state.comics.addAll(comics);
      state.nextPageUrl = result.nextPageUrl;
      state.loadingState = state.comics.isEmpty ? LoadingState.noData : LoadingState.success;
    } catch (e) {
      log.error('PluginComicListPage load failed', e);
      state.errorMsg = e.toString();
      state.loadingState = LoadingState.error;
    }
    update([bodyId, loadingStateId]);
  }
}
