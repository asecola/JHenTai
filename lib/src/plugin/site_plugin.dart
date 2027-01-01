import 'package:flutter/material.dart';

import 'plugin_image_headers.dart';
import 'plugin_models.dart';

/// Contract implemented by every site plugin.
///
/// Plugins only parse: all HTTP traffic goes through `PluginHttp`, which
/// applies the host's proxy/timeout settings and browser UA. Reading reuses
/// the host ReadPage via `ReadMode.local` with prefilled images, so plugins
/// never touch read page internals.
///
/// Extension point for the future: dynamic plugins (JS/rule based) will
/// implement this same interface through an embedded engine and register
/// themselves in `PluginRegistry` at runtime. No JS engine ships in this
/// phase - registration is compile-time only.
abstract class SitePlugin {
  /// Unique, stable id, used in settings persistence and read progress keys.
  String get id;

  /// Display name shown in UI.
  String get name;

  /// Optional icon asset path, reserved for future use.
  String? get icon => null;

  /// Icon shown on the plugin home card. Web/local plugins are not web
  /// sites, so a material icon describes them better than the default
  /// extension icon.
  IconData get iconData => Icons.extension;

  /// Primary site base url, overridable per plugin in settings.
  String get defaultBaseUrl;

  /// Base urls tried in order when the primary one fails, e.g. when a
  /// flexible numeric domain rotates.
  List<String> get fallbackBaseUrls => const [];

  /// Whether the base url is a real, editable web url. Non-web plugins
  /// (local files) hide the url line and the edit entry on the home card.
  bool get editableBaseUrl => true;

  /// Entries shown as tabs on the plugin list page.
  List<PluginEntry> get entries;

  /// Fetch one page of [entry], following [nextUrl] when provided.
  Future<PluginListResult> fetchList(PluginEntry entry, int page, {String? nextUrl});

  /// Search comics by [keyword].
  Future<PluginListResult> search(String keyword, int page);

  /// Fetch the detail (full image list) of [comic].
  Future<PluginComicDetail> fetchDetail(PluginComic comic);

  /// Storage key under which the host read page records progress for
  /// [comic]. Defaults to '<pluginId>:<comicId>'; plugins whose comic
  /// identity differs (the local plugin is keyed by gallery path, matching
  /// [buildLocalGalleryReadPageInfo]) override it.
  String readProgressKey(PluginComic comic) => '$id:${comic.id}';

  /// Hook fired when the list page pull-to-refresh triggers, before the
  /// list itself is reloaded. Web plugins don't need it; the local plugin
  /// re-scans its directories and the WebDAV plugin drops its folder
  /// cache. Throwing aborts the reload so the error can be shown on the
  /// page instead of a silently stale list.
  Future<void> onRefresh() async {}

  /// One-line settings summary shown under the plugin name on the home card,
  /// e.g. the current base url or the configured WebDAV server.
  String? get settingsSummary => null;

  /// Hint shown on the list page when an entry has no data, e.g. guiding the
  /// user to configure scan paths. Null falls back to the generic no-data
  /// text.
  String? get emptyListHint => null;

  /// Whether this plugin has extra settings editable from the home card
  /// (a dedicated edit entry beyond the base url one).
  bool get hasSettings => false;

  /// Open the plugin's settings editor (e.g. the WebDAV server dialog).
  Future<void> editSettings(BuildContext context) async {}

  /// Resolve the actual source to download [image] from. The default uses the
  /// per-plugin header registry (WebDAV's Authorization) for network images;
  /// plugins with expiring direct links (115) override this to refresh them.
  Future<PluginDownloadSource> resolveDownloadSource(PluginImage image) async {
    if (image.path != null) {
      return PluginDownloadSource.path(image.path!);
    }
    String url = image.url!;
    return PluginDownloadSource.url(
      url,
      headers: PluginImageHeaders.headersFor(url) ?? const {},
    );
  }
}
