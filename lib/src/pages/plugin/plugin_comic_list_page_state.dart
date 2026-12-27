import 'package:flutter/material.dart';
import 'package:jhentai/src/plugin/plugin_models.dart';
import 'package:jhentai/src/plugin/site_plugin.dart';
import 'package:jhentai/src/widget/loading_state_indicator.dart';

class PluginComicListPageState {
  final SitePlugin plugin;

  PluginEntry selectedEntry;

  /// null when browsing an entry, set when searching by keyword.
  String? searchKeyword;

  final TextEditingController searchController = TextEditingController();
  final ScrollController scrollController = ScrollController();

  List<PluginComic> comics = [];
  LoadingState loadingState = LoadingState.idle;

  /// Last failure message shown under the empty/error indicator so network
  /// problems (e.g. WebDAV 401/404) are not silent.
  String? errorMsg;

  /// Parsed next page url of the last loaded page, pagination follows it
  /// instead of constructing urls.
  String? nextPageUrl;
  int currentPage = 0;

  PluginComicListPageState({required this.plugin}) : selectedEntry = plugin.entries.first;
}
