import 'package:get/get.dart';

import '../../../service/log.dart';
import '../../plugin_exception.dart';
import '../../plugin_http.dart';
import '../../plugin_models.dart';
import '../../plugin_setting.dart';
import '../../site_plugin.dart';
import 'sshs_parser.dart';

/// Plugin for 绅士会所 (main site www.31977604.xyz, permanent address
/// hentaiclub.net, navigation sshs.pw, image cdn cdn.sshs.rip). No login and
/// no Cloudflare challenge is involved.
///
/// The flexible main domain rotates; when a request on it fails, the same
/// request is retried on [fallbackBaseUrls] in order automatically.
class SshsPlugin extends SitePlugin {
  @override
  String get id => 'sshs';

  @override
  String get name => '绅士会所';

  @override
  String get defaultBaseUrl => 'https://www.31977604.xyz';

  @override
  List<String> get fallbackBaseUrls => ['https://hentaiclub.net'];

  @override
  List<PluginEntry> get entries => [
    PluginEntry(id: 'latest', label: 'pluginEntryLatest', path: '/'),
    PluginEntry(id: 'r15', label: 'R-15', path: '/sort/r15.html'),
    PluginEntry(id: 'r18', label: 'R-18', path: '/sort/r18.html'),
    PluginEntry(id: 'random', label: 'pluginEntryRandom', path: '/rand', paginated: false),
  ];

  /// Base urls to try in order: the user's custom one first (when set), then
  /// the default and the fallbacks.
  List<String> _baseUrls() {
    List<String> baseUrls = [];
    void addUnique(String url) {
      if (!baseUrls.contains(url)) {
        baseUrls.add(url);
      }
    }

    String? custom = pluginSetting.customBaseUrl(id);
    if (custom != null) {
      addUnique(custom);
    }
    addUnique(defaultBaseUrl);
    for (String fallback in fallbackBaseUrls) {
      addUnique(fallback);
    }
    return baseUrls;
  }

  /// Try each configured base url in order. [url] is rewritten onto the base
  /// currently being tried when it belongs to another one, so parsed next
  /// page links keep working after a fallback.
  Future<PluginHttpResponse> _getWithFallback(String url) async {
    PluginSiteException? lastException;
    for (String baseUrl in _baseUrls()) {
      String target = _rebaseIfNeeded(url, baseUrl);
      try {
        return await pluginHttp.getString(target, referer: baseUrl);
      } on PluginSiteException catch (e) {
        log.info('SshsPlugin request failed on $baseUrl, trying next base: $e');
        lastException = e;
      }
    }
    throw lastException ?? PluginSiteException(message: 'networkError'.tr);
  }

  String _rebaseIfNeeded(String url, String baseUrl) {
    Uri uri = Uri.parse(url);
    Uri base = Uri.parse(baseUrl);
    if (uri.host == base.host) {
      return url;
    }
    return uri.replace(scheme: base.scheme, host: base.host).toString();
  }

  @override
  Future<PluginListResult> fetchList(PluginEntry entry, int page, {String? nextUrl}) async {
    if (!entry.paginated && page > 1) {
      return PluginListResult(const [], null);
    }

    String url = nextUrl ?? _listUrl(_baseUrls().first, entry.path, page);
    PluginHttpResponse response = await _getWithFallback(url);

    SshsListParse parse = SshsParser.parseList(response.body, response.finalUrl);
    if (parse.comics.isNotEmpty || entry.paginated) {
      return PluginListResult(parse.comics, parse.nextPageUrl);
    }

    /// Entries like 'random' redirect to a comic page: fall back to parsing
    /// it as a detail page and surface it as a single-comic list.
    SshsDetailParse detail = SshsParser.parseDetail(response.body, response.finalUrl);
    String? detailId = SshsParser.extractDetailId(response.finalUrl);
    if (detail.imageUrls.isEmpty || detailId == null) {
      return PluginListResult(const [], null);
    }
    PluginComic comic = PluginComic(
      id: detailId,
      title: detail.title.isEmpty ? detailId : detail.title,
      coverUrl: detail.imageUrls.first,
      pageCount: detail.imageUrls.length,
      category: SshsParser.categoryFromDetailUrl(response.finalUrl),
      detailUrl: response.finalUrl,
      tags: detail.tags,
    );
    return PluginListResult([comic], null);
  }

  /// Build the list page url for [page]: page 1 uses [path] as-is;
  /// `/` paginates as `/page/<n>/`; `/sort/r15.html` paginates as
  /// `/sort/r15-<n>.html`; directory paths paginate by appending `page/<n>/`.
  /// Note the parsed next page link (see fetchList) always wins over this
  /// construction.
  String _listUrl(String baseUrl, String path, int page) {
    if (page <= 1) {
      return '$baseUrl$path';
    }
    if (path == '/') {
      return '$baseUrl/page/$page/';
    }
    if (path.endsWith('.html')) {
      return '$baseUrl${path.substring(0, path.length - '.html'.length)}-$page.html';
    }
    return '$baseUrl${path}page/$page/';
  }

  @override
  Future<PluginListResult> search(String keyword, int page) async {
    Uri uri = Uri.parse('${_baseUrls().first}/search/').replace(queryParameters: {
      'q': keyword,
      if (page > 1) 'page': page.toString(),
    });
    PluginHttpResponse response = await _getWithFallback(uri.toString());
    SshsListParse parse = SshsParser.parseList(response.body, response.finalUrl);
    return PluginListResult(parse.comics, parse.nextPageUrl);
  }

  @override
  Future<PluginComicDetail> fetchDetail(PluginComic comic) async {
    List<String> imageUrls = [];
    List<String> tags = [];
    String title = comic.title;
    String url = comic.detailUrl;

    /// Detail pages on this site ship all images at once; following parsed
    /// next links is kept as a safety net for layouts that split large
    /// galleries across pages, and only when the link stays on the same
    /// comic (enforced by the parser).
    for (int fetchedPages = 0; fetchedPages < 20 && url.isNotEmpty; fetchedPages++) {
      PluginHttpResponse response = await _getWithFallback(url);
      SshsDetailParse parse = SshsParser.parseDetail(response.body, response.finalUrl);

      for (String imageUrl in parse.imageUrls) {
        if (!imageUrls.contains(imageUrl)) {
          imageUrls.add(imageUrl);
        }
      }
      for (String tag in parse.tags) {
        if (!tags.contains(tag)) {
          tags.add(tag);
        }
      }
      if (parse.title.isNotEmpty) {
        title = parse.title;
      }

      String? nextPageUrl = parse.nextPageUrl;
      if (nextPageUrl == null || nextPageUrl == url) {
        break;
      }
      url = nextPageUrl;
    }

    if (imageUrls.isEmpty) {
      throw PluginSiteException(message: 'pluginParseFailed'.tr, retryable: true);
    }

    PluginComic updated = PluginComic(
      id: comic.id,
      title: title,
      coverUrl: comic.coverUrl ?? imageUrls.first,
      pageCount: imageUrls.length,
      category: comic.category ?? SshsParser.categoryFromDetailUrl(comic.detailUrl),
      detailUrl: comic.detailUrl,
      tags: tags,
    );
    return PluginComicDetail(comic: updated, imageUrls: imageUrls, tags: tags);
  }
}
