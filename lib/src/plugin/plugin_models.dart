/// Data models shared by every site plugin. They carry plain data only, so
/// site parsers can run (and be tested) in a plain Dart VM without Flutter.

/// An entry (tab) a plugin exposes on its list page, e.g. 'Latest' or 'R-15'.
class PluginEntry {
  final String id;

  /// i18n key resolved by the UI with `.tr`. When the key is not registered,
  /// GetX falls back to the raw text, so plugins may also use literal labels.
  final String label;

  /// Path under the site base url where page 1 of this entry lives, e.g. `/`,
  /// `/sort/r15.html` or `/rand`.
  final String path;

  /// Whether the entry supports paging. Entries which redirect to a random
  /// comic have no further pages.
  final bool paginated;

  const PluginEntry({
    required this.id,
    required this.label,
    required this.path,
    this.paginated = true,
  });
}

/// One image of a plugin comic: either a network url ([url], e.g. the sshs
/// plugin) or a local file path ([path], e.g. the local/webdav plugins).
/// Exactly one of the two should be non-null for a usable image.
class PluginImage {
  final String? url;
  final String? path;

  const PluginImage({this.url, this.path});

  const PluginImage.url(String this.url) : path = null;

  const PluginImage.path(String this.path) : url = null;
}

class PluginComic {
  /// Site-local unique id, used for read progress storage keys together with
  /// the plugin id.
  final String id;

  final String title;
  final String? coverUrl;

  /// Local file cover, used by plugins whose covers are files rather than
  /// urls (the local plugin). Takes precedence over [coverUrl] when set.
  final String? coverPath;
  final int? pageCount;

  /// Rating/category label shown on cards, e.g. 'R-15'.
  final String? category;

  /// Absolute url of the comic's detail page.
  final String detailUrl;
  final List<String> tags;

  const PluginComic({
    required this.id,
    required this.title,
    this.coverUrl,
    this.coverPath,
    this.pageCount,
    this.category,
    required this.detailUrl,
    this.tags = const [],
  });

  /// Cover in the unified [PluginImage] shape, local path taking precedence
  /// over network url. Null when neither is set.
  PluginImage? get coverImage {
    if (coverPath != null) {
      return PluginImage.path(coverPath!);
    }
    if (coverUrl != null) {
      return PluginImage.url(coverUrl!);
    }
    return null;
  }
}

class PluginComicDetail {
  final PluginComic comic;
  final List<String> imageUrls;
  final List<String> tags;

  /// Image list of plugins that do not use the plain [imageUrls] form:
  /// local file paths (local plugin) and WebDAV urls whose credentials come
  /// from request headers registered in `pluginImageHeaders`. Null for
  /// url-based plugins. When set it takes precedence over [imageUrls].
  final List<PluginImage>? images;

  const PluginComicDetail({
    required this.comic,
    required this.imageUrls,
    this.tags = const [],
    this.images,
  });

  /// Unified image access for pages: url-based plugins come back as
  /// [PluginImage.url] entries, so callers only handle one shape.
  List<PluginImage> get pluginImages {
    if (images != null) {
      return images!;
    }
    return [for (String url in imageUrls) PluginImage.url(url)];
  }
}

/// A concrete source for downloading one image: either a local file path or
/// a network url with the headers required to fetch it. Plugins override
/// [SitePlugin.resolveDownloadSource] to refresh expiring direct links or
/// attach credentials without ever putting them in the url.
class PluginDownloadSource {
  final String? url;
  final String? path;
  final Map<String, String> headers;

  const PluginDownloadSource.url(String this.url, {this.headers = const {}})
      : path = null;

  const PluginDownloadSource.path(String this.path)
      : url = null,
        headers = const {};
}

class PluginListResult {
  final List<PluginComic> comics;

  /// Next list page url parsed from the current page. Pagination by parsed
  /// link is preferred over constructing urls, null when there is no more.
  final String? nextPageUrl;

  const PluginListResult(this.comics, this.nextPageUrl);

  bool get hasNext => nextPageUrl != null;
}
