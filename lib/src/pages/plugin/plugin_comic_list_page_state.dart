import 'package:flutter/material.dart';
import 'package:jhentai/src/plugin/plugin_models.dart';
import 'package:jhentai/src/plugin/site_plugin.dart';
import 'package:jhentai/src/widget/loading_state_indicator.dart';

class PluginComicListPageState {
  final SitePlugin plugin;

  PluginEntry selectedEntry;

  /// null when browsing an entry, set when searching by keyword.
  String? searchKeyword;

  /// Set when arriving from a custom tag: filter comics locally by this tag.
  String? customTag;

  /// True when [searchKeyword] came from tapping a site tag rather than the
  /// search field, used to explain title-only filtering on folder plugins.
  bool tagKeywordSearch = false;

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

/// Arguments passed when opening a plugin comic list page.
/// [plugin] is kept as the bare object when opened from the plugin home card,
/// for backward compatibility.
class PluginComicListPageArgument {
  final SitePlugin plugin;
  final String? keyword;
  final String? customTag;

  const PluginComicListPageArgument({
    required this.plugin,
    this.keyword,
    this.customTag,
  });
}
