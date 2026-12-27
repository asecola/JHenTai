import 'package:jhentai/src/plugin/plugin_models.dart';
import 'package:jhentai/src/plugin/site_plugin.dart';
import 'package:jhentai/src/widget/loading_state_indicator.dart';

class PluginComicDetailPageState {
  final SitePlugin plugin;
  final PluginComic comic;

  LoadingState loadingState = LoadingState.loading;
  String? errorMsg;

  PluginComicDetail? detail;

  PluginComicDetailPageState({required this.plugin, required this.comic});
}

/// Arguments passed when opening a plugin comic detail page.
class PluginComicDetailPageArgument {
  final SitePlugin plugin;
  final PluginComic comic;

  const PluginComicDetailPageArgument({required this.plugin, required this.comic});
}
