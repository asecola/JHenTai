import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../service/log.dart';
import '../../plugin_exception.dart';
import '../../plugin_http.dart';
import '../../plugin_image_headers.dart';
import '../../plugin_models.dart';
import '../../plugin_setting.dart';
import '../../site_plugin.dart';
import 'webdav_assembler.dart';
import 'webdav_parser.dart';

/// WebDAV site plugin: the root directory's immediate sub-folders are
/// comics, a comic's images are the folder's image files in natural order.
///
/// Connection settings (server/username/password/root path) live in [PluginSetting]'s
/// webdav* extension fields; the home card opens [editSettings].
///
/// Image auth goes through request headers registered in
/// `pluginImageHeaders` (see there for why url userInfo does not work for
/// non-ASCII/special-character credentials). EHImage reads the registry,
/// so no read-page change is involved.
class WebDavPlugin extends SitePlugin {
  /// PROPFIND requests for the sub-folders, bounded so a large library does
  /// not open hundreds of connections at once.
  static const int folderConcurrency = 4;

  static const String _propfindBody = '<?xml version="1.0" encoding="utf-8"?>'
      '<D:propfind xmlns:D="DAV:">'
      '<D:prop><D:displayname/><D:resourcetype/><D:getcontenttype/></D:prop>'
      '</D:propfind>';

  /// Folder image listings already fetched; keyed by the folder url. Kept for
  /// the plugin lifetime so detail/scrollbacks don't re-PROPFIND.
  final Map<String, List<WebDavResource>> _imagesCache = {};

  @override
  String get id => 'webdav';

  @override
  String get name => 'WebDAV';

  @override
  IconData get iconData => Icons.cloud_outlined;

  /// The server address is edited through [editSettings], not the generic
  /// base-url dialog.
  @override
  bool get editableBaseUrl => false;

  @override
  String get defaultBaseUrl => '';

  @override
  bool get hasSettings => true;

  @override
  List<PluginEntry> get entries =>
      const [PluginEntry(id: 'root', label: 'pluginWebdavRoot', path: '/', paginated: false)];

  @override
  String? get settingsSummary {
    String? server = pluginSetting.webdavServerOf(id);
    return server == null ? 'pluginWebdavNotConfigured' : server;
  }

  @override
  String? get emptyListHint =>
      pluginSetting.webdavServerOf(id) == null ? 'pluginWebdavServerEmptyHint' : null;

  String? get _server => pluginSetting.webdavServerOf(id);

  /// Images are served by this server; headers are resolved lazily so
  /// editing the password takes effect immediately. The registered prefix is
  /// the normalized origin (scheme://host[:port]), covering every path of
  /// the configured root without being tied to one specific root path.
  void _registerImageHeaders() {
    String? server = _server;
    if (server == null) {
      PluginImageHeaders.unregister(id);
      return;
    }
    Uri origin = Uri.parse(WebDavParser.propfindUrl(server, ''));
    String prefix = origin.hasPort
        ? '${origin.scheme}://${origin.host}:${origin.port}'
        : '${origin.scheme}://${origin.host}';
    PluginImageHeaders.register(
      id,
      [prefix],
      () => (_username.isEmpty && _password.isEmpty)
          ? const <String, String>{}
          : {'Authorization': WebDavParser.basicAuthHeader(_username, _password)},
    );
  }

  String get _username => pluginSetting.webdavUsernameOf(id) ?? '';

  String get _password => pluginSetting.webdavPasswordOf(id) ?? '';

  String get _rootPath => pluginSetting.webdavRootPathOf(id) ?? '';

  void _ensureConfigured() {
    if (_server == null) {
      throw PluginSiteException(message: 'pluginWebdavServerNotConfigured'.tr);
    }
  }

  Future<WebDavPropfindParse> _propfind(String url) async {
    try {
      PluginHttpResponse response = await pluginHttp.request(
        'PROPFIND',
        url,
        headers: {
          'Depth': '1',
          'Content-Type': 'application/xml; charset=utf-8',
          // Anonymous servers must not receive a spurious Basic header.
          if (_username.isNotEmpty || _password.isNotEmpty)
            'Authorization': WebDavParser.basicAuthHeader(_username, _password),
        },
        body: _propfindBody,
      );
      return WebDavParser.parseMultistatus(response.body);
    } on PluginSiteException catch (e) {
      log.error('WebDavPlugin PROPFIND failed: $url (${e.statusCode})', e);
      throw _describe(e);
    }
  }

  /// Images of one folder, natural-ordered, cached. The PROPFIND itself
  /// carries an Authorization header; image urls stay credential-free and get
  /// their credentials from `pluginImageHeaders` (see that file for why url
  /// userInfo cannot be used here).
  Future<List<WebDavResource>> _folderImages(String folderUrl) async {
    List<WebDavResource>? cached = _imagesCache[folderUrl];
    if (cached != null) {
      return cached;
    }
    WebDavPropfindParse parse = await _propfind(folderUrl);
    List<WebDavResource> images = WebDavParser.imageFiles(parse);
    _imagesCache[folderUrl] = images;
    return images;
  }

  String _collectionUrl(String requestUrl, WebDavResource collection) =>
      WebDavParser.resolveHref(requestUrl, collection.href);

  Future<PluginListResult> _rootListing() async {
    _ensureConfigured();
    String requestUrl = WebDavParser.propfindUrl(_server!, _rootPath);
    WebDavPropfindParse parse = await _propfind(requestUrl);
    List<WebDavResource> collections = WebDavParser.childCollections(parse, requestUrl);
    // Register image headers before any image url exists, so the cover grid
    // can load them right away.
    _registerImageHeaders();

    Map<String, List<WebDavResource>> imagesByHref = await fetchImagesForCollections(
      collections,
      // The assembler passes a collection resource; translate it into its
      // resolved folder url before PROPFINDing. One unreadable folder must
      // not blank the whole library: it simply shows without a cover/page
      // count and the failure is logged.
      fetchImages: (WebDavResource collection) async {
        try {
          return await _folderImages(_collectionUrl(requestUrl, collection));
        } catch (e) {
          log.error('WebDavPlugin folder PROPFIND failed: ${collection.href}', e);
          return const <WebDavResource>[];
        }
      },
      concurrency: folderConcurrency,
    );

    return PluginListResult(
      assembleComics(
        collections: collections,
        imagesByHref: imagesByHref,
        detailUrlOf: (WebDavResource collection) => _collectionUrl(requestUrl, collection),
      ),
      null,
    );
  }

  @override
  Future<PluginListResult> fetchList(PluginEntry entry, int page, {String? nextUrl}) async {
    if (page > 1) {
      return PluginListResult(const [], null);
    }
    return _rootListing();
  }

  @override
  Future<PluginListResult> search(String keyword, int page) async {
    if (page > 1) {
      return PluginListResult(const [], null);
    }
    PluginListResult listing = await _rootListing();
    String trimmed = keyword.trim().toLowerCase();
    if (trimmed.isEmpty) {
      return listing;
    }
    return PluginListResult(
      listing.comics.where((PluginComic comic) => comic.title.toLowerCase().contains(trimmed)).toList(),
      null,
    );
  }

  @override
  Future<PluginComicDetail> fetchDetail(PluginComic comic) async {
    _ensureConfigured();
    _registerImageHeaders();
    if (!_imagesCache.containsKey(comic.detailUrl)) {
      await _folderImages(comic.detailUrl);
    }
    List<WebDavResource> images = _imagesCache[comic.detailUrl] ?? const [];
    return PluginComicDetail(
      comic: comic,
      imageUrls: const [],
      images: [
        for (String url in assembleImageUrls(images, comic.detailUrl)) PluginImage.url(url),
      ],
    );
  }

  @override
  Future<void> onRefresh() async {
    _imagesCache.clear();
  }

  /// Server/username/password/root-path editor on the plugin home card, extending
  /// the existing base-url dialog pattern. The password is persisted in clear
  /// text - see lib/src/plugin/README.md.
  @override
  Future<void> editSettings(BuildContext context) async {
    TextEditingController serverController = TextEditingController(text: _server ?? '');
    TextEditingController usernameController = TextEditingController(text: _username);
    TextEditingController passwordController = TextEditingController(text: _password);
    TextEditingController rootPathController = TextEditingController(text: _rootPath);

    bool? confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: Text('pluginWebdavSettings'.tr),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: serverController,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(labelText: 'pluginWebdavServer'.tr, hintText: 'pluginWebdavServerHint'.tr),
              ),
              TextField(
                controller: usernameController,
                decoration: InputDecoration(labelText: 'pluginWebdavUsername'.tr),
              ),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: InputDecoration(labelText: 'pluginWebdavPassword'.tr),
              ),
              TextField(
                controller: rootPathController,
                decoration: InputDecoration(labelText: 'pluginWebdavRootPath'.tr, hintText: 'pluginWebdavRootPathHint'.tr),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Get.back<bool>(result: false), child: Text('cancel'.tr)),
          TextButton(onPressed: () => Get.back<bool>(result: true), child: Text('OK'.tr)),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }
    await pluginSetting.saveWebdavConfig(
      id,
      server: serverController.text,
      username: usernameController.text,
      password: passwordController.text,
      rootPath: rootPathController.text,
    );
    _imagesCache.clear();
    _registerImageHeaders();
  }

  PluginSiteException _describe(PluginSiteException e) {
    int? status = e.statusCode;
    if (status == 401 || status == 403) {
      return PluginSiteException(message: 'pluginWebdavUnauthorized'.tr, retryable: false, statusCode: status);
    }
    if (status == 404) {
      return PluginSiteException(message: 'pluginWebdavNotFound'.tr, retryable: false, statusCode: status);
    }
    if (status != null) {
      return PluginSiteException(message: 'pluginWebdavHttpError'.trParams({'code': '$status'}), retryable: false, statusCode: status);
    }
    return e;
  }
}
