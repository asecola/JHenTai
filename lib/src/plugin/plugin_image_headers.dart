/// Per-plugin HTTP headers applied to plugin image urls.
///
/// Why this exists: the WebDAV plugin needs an `Authorization` header on every
/// image request. Putting credentials in the url's userInfo looks tempting, but
/// dart:io's HttpClient base64-encodes `uri.userInfo` verbatim WITHOUT percent-
/// decoding it (sdk/lib/_http/http_impl.dart), so any url-encoded character in
/// the username/password reaches the server still encoded and auth fails. WebDAV
/// images therefore go out with a real request header, supplied here and read by
/// `EHImage` when it builds its network image provider.
///
/// Pure registry: no Flutter, no IO.
class PluginImageHeaders {
  PluginImageHeaders._();

  static final List<_Entry> _entries = [];

  /// Register (or replace) the header rule of [pluginId]. [urlPrefixes] are
  /// matched by `startsWith`, so a server origin covers every image below it.
  static void register(String pluginId, List<String> urlPrefixes, Map<String, String> Function() headers) {
    unregister(pluginId);
    if (urlPrefixes.isEmpty) {
      return;
    }
    _entries.add(_Entry(pluginId, List.of(urlPrefixes), headers));
  }

  static void unregister(String pluginId) {
    _entries.removeWhere((_Entry e) => e.pluginId == pluginId);
  }

  /// Headers for [url], or null when no registered plugin serves it.
  static Map<String, String>? headersFor(String url) {
    for (_Entry entry in _entries) {
      for (String prefix in entry.urlPrefixes) {
        if (prefix.isNotEmpty && url.startsWith(prefix)) {
          return entry.headers();
        }
      }
    }
    return null;
  }
}

class _Entry {
  final String pluginId;
  final List<String> urlPrefixes;
  final Map<String, String> Function() headers;

  const _Entry(this.pluginId, this.urlPrefixes, this.headers);
}
