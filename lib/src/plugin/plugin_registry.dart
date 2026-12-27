import 'site_plugin.dart';
import 'sites/local/local_plugin.dart';
import 'sites/pan115/pan115_plugin.dart';
import 'sites/sshs/sshs_plugin.dart';
import 'sites/webdav/webdav_plugin.dart';

/// Compile-time registry of all site plugins.
///
/// Add a new site by implementing [SitePlugin] under `sites/<id>/` and
/// appending it to [_plugins]. The interface is deliberately narrow so a
/// future JS/rule plugin engine can produce SitePlugin instances at runtime
/// and call [register]; that engine is out of scope for this phase.
///
/// The local plugin comes first: it is built-in, always available and is
/// the default selection on the plugin home page.
class PluginRegistry {
  PluginRegistry._();

  static final List<SitePlugin> _plugins = [
    LocalPlugin(),
    SshsPlugin(),
    WebDavPlugin(),
    Pan115Plugin(),
  ];

  static final Map<String, SitePlugin> _pluginsById = {
    for (SitePlugin plugin in _plugins) plugin.id: plugin,
  };

  static List<SitePlugin> get plugins => List.unmodifiable(_plugins);

  static SitePlugin? byId(String id) => _pluginsById[id];

  /// Reserved for future dynamic (JS/rule) plugin engines; compile-time
  /// plugins are declared in [_plugins] instead.
  static void register(SitePlugin plugin) {
    _plugins.add(plugin);
    _pluginsById[plugin.id] = plugin;
  }
}
