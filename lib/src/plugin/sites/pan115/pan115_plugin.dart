import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../service/log.dart';
import '../../plugin_exception.dart';
import '../../plugin_http.dart';
import '../../plugin_models.dart';
import '../../plugin_setting.dart';
import '../../site_plugin.dart';
import 'pan115_mapper.dart';
import 'pan115_parser.dart';

/// 115 网盘 site plugin, reached through the owner's OpenList gateway
/// (https://your-openlist.example.com, with 115 mounted under /115).
///
/// The plugin never talks to the 115 official API (which needs cookies and is
/// easily rate-limited/risk-controlled). It only speaks OpenList's HTTP API
/// through [pluginHttp]:
///   - POST /api/auth/login -> token (sent as `Authorization` afterwards),
///   - POST /api/fs/list   -> directory entries (`data.content`),
///   - POST /api/fs/get    -> `data.raw_url` used for reading images.
///
/// Mapping mirrors the WebDAV plugin: every immediate sub-folder of the
/// configured root is one comic, its images are the folder's image files in
/// natural order, and the cover follows the owner-fixed shared rule
/// ([pickCoverPath], reused from the local/WebDAV plugins) whenever OpenList
/// did not already return a usable `thumb`.
class Pan115Plugin extends SitePlugin {
  /// One page pulls essentially a whole directory; a very large library is
  /// still followed page by page instead of dropping entries after page 1.
  static const int pageSize = 1000;

  /// Folder listings fetched at once while expanding covers/page counts.
  static const int folderConcurrency = 4;

  /// Raw-url lookups for one folder's images (detail page).
  static const int rawUrlConcurrency = 8;

  final Map<int, Pan115ListResult> _rootPages = {};
  final Map<String, List<Pan115Obj>> _folderImages = {};
  final Map<String, String> _rawUrls = {};

  /// Resolved direct link -> OpenList file path, used to refresh an expiring
  /// link right before downloading an image.
  final Map<String, String> _urlToPath = {};

  /// Session token; null forces a login. Kept in memory only - the persisted
  /// token field is an optional long-lived override, not a requirement.
  String? _token;

  /// Set after a stored token was rejected, so the retry logs in with
  /// username/password instead of picking the stale token up again.
  bool _preferLogin = false;

  @override
  String get id => 'pan115';

  @override
  String get name => '115 网盘';

  @override
  IconData get iconData => Icons.cloud_queue_outlined;

  /// The server address lives in [editSettings], not the generic base-url
  /// dialog.
  @override
  bool get editableBaseUrl => false;

  @override
  String get defaultBaseUrl => '';

  @override
  bool get hasSettings => true;

  @override
  List<PluginEntry> get entries => const [
    PluginEntry(
      id: 'root',
      label: 'pluginPan115Root',
      path: '/',
      paginated: true,
    ),
  ];

  @override
  String? get settingsSummary {
    String? server = _server;
    return server == null ? 'pluginPan115NotConfigured' : server;
  }

  @override
  String? get emptyListHint => _server == null ? 'pluginPan115EmptyHint' : null;

  String? get _server => pluginSetting.openlistServerOf(id);

  String get _username => pluginSetting.openlistUsernameOf(id) ?? '';

  String get _password => pluginSetting.openlistPasswordOf(id) ?? '';

  String? get _savedToken => pluginSetting.openlistTokenOf(id);

  /// Normalized root path. 115 is mounted under /115 on the owner's OpenList,
  /// so a blank field means /115.
  String get _rootPath {
    String path = (pluginSetting.openlistRootPathOf(id) ?? '').trim();
    if (path.isEmpty) {
      return '/115';
    }
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (!path.startsWith('/')) {
      path = '/' + path;
    }
    return path;
  }

  void _ensureConfigured() {
    if (_server == null) {
      throw PluginSiteException(message: 'pluginPan115NotConfigured'.tr);
    }
  }

  // ---------------------------------------------------------------- auth ---

  /// Username/password is the primary credential path (it is what an owner can
  /// always recover, and OpenList rejects changed passwords by invalidating the
  /// token). An optional long-lived token can be stored to skip login.
  Future<String> _resolveToken() async {
    String? token = _token;
    if (token != null && token.isNotEmpty) {
      return token;
    }
    String? saved = _preferLogin ? null : _savedToken;
    if (saved != null && saved.isNotEmpty) {
      _token = saved;
      return saved;
    }
    return _login();
  }

  Future<String> _login() async {
    if (_username.isEmpty || _password.isEmpty) {
      throw PluginSiteException(message: 'pluginPan115LoginFailed'.tr);
    }
    try {
      PluginHttpResponse response = await pluginHttp.request(
        'POST',
        Pan115Parser.apiUrl(_server!, '/api/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'username': _username, 'password': _password}),
      );
      Pan115Envelope envelope = Pan115Parser.parseEnvelope(response.body);
      String? token = Pan115Parser.loginToken(envelope);
      if (token == null) {
        throw _authError(envelope);
      }
      _token = token;
      log.info('Pan115Plugin logged in as $_username');
      return token;
    } on PluginSiteException catch (e) {
      log.error('Pan115Plugin login failed', e);
      throw _describe(e);
    } on FormatException catch (e) {
      log.error('Pan115Plugin login response parse failed', e);
      throw PluginSiteException(message: 'pluginPan115LoginFailed'.tr);
    }
  }

  /// POST [apiPath] with the current token. A 401 clears the token and
  /// re-logins once, then retries; the second failure surfaces to the user.
  Future<Pan115Envelope> _authenticatedPost(
    String apiPath,
    Map<String, dynamic> payload,
  ) async {
    int reauthAttempts = 0;
    while (true) {
      String token = await _resolveToken();
      try {
        PluginHttpResponse response = await pluginHttp.request(
          'POST',
          Pan115Parser.apiUrl(_server!, apiPath),
          headers: {'Content-Type': 'application/json', 'Authorization': token},
          body: jsonEncode(payload),
        );
        Pan115Envelope envelope = Pan115Parser.parseEnvelope(response.body);
        if (envelope.isSuccess) {
          return envelope;
        }
        if (envelope.code == 401 && reauthAttempts == 0) {
          reauthAttempts++;
          _token = null;
          // A rejected stored token must not be reused for the retry.
          _preferLogin = true;
          continue;
        }
        throw _envelopeError(envelope);
      } on PluginSiteException catch (e) {
        if (e.statusCode == 401 && reauthAttempts == 0) {
          reauthAttempts++;
          _token = null;
          // A rejected stored token must not be reused for the retry.
          _preferLogin = true;
          continue;
        }
        throw _describe(e);
      } on FormatException catch (e) {
        log.error('Pan115Plugin response parse failed: $apiPath', e);
        throw PluginSiteException(
          message: 'pluginParseFailed'.tr,
          retryable: true,
        );
      }
    }
  }

  PluginSiteException _authError(Pan115Envelope envelope) {
    return PluginSiteException(
      message: 'pluginPan115Unauthorized'.tr,
      statusCode: envelope.code == 401 ? 401 : null,
    );
  }

  PluginSiteException _envelopeError(Pan115Envelope envelope) {
    int code = envelope.code;
    if (code == 401 || code == 403) {
      return PluginSiteException(
        message: 'pluginPan115Unauthorized'.tr,
        statusCode: code,
      );
    }
    if (code == 404) {
      return PluginSiteException(
        message: 'pluginPan115NotFound'.tr,
        statusCode: code,
      );
    }
    return PluginSiteException(
      message: 'pluginPan115HttpError'.trParams({'code': '$code'}),
      statusCode: code == -1 ? null : code,
    );
  }

  PluginSiteException _describe(PluginSiteException e) {
    int? status = e.statusCode;
    if (status == 401 || status == 403) {
      return PluginSiteException(
        message: 'pluginPan115Unauthorized'.tr,
        statusCode: status,
      );
    }
    if (status == 404) {
      return PluginSiteException(
        message: 'pluginPan115NotFound'.tr,
        statusCode: status,
      );
    }
    String message = e.message.toLowerCase();
    if (message.contains('not found') ||
        message.contains('not exist') ||
        message.contains('no such file')) {
      return PluginSiteException(
        message: 'pluginPan115NotFound'.tr,
        statusCode: status,
      );
    }
    if (status != null) {
      return PluginSiteException(
        message: 'pluginPan115HttpError'.trParams({'code': '$status'}),
        statusCode: status,
      );
    }
    return e;
  }

  // -------------------------------------------------------------- listing ---

  Future<Pan115ListResult> _listPage(String path, int page) async {
    Pan115Envelope envelope = await _authenticatedPost('/api/fs/list', {
      'path': path,
      'page': page,
      'per_page': pageSize,
      'refresh': false,
    });
    return Pan115Parser.parseList(envelope);
  }

  Future<Pan115ListResult> _rootPage(int page) async {
    Pan115ListResult? cached = _rootPages[page];
    if (cached != null) {
      return cached;
    }
    cached = await _listPage(_rootPath, page);
    _rootPages[page] = cached;
    return cached;
  }

  /// Every entry of [path]; the walker stops on an empty page too, so a
  /// server that keeps reporting the whole tree cannot loop forever.
  Future<List<Pan115Obj>> _listAll(String path) =>
      collectListPages((int page) => _listPage(path, page));

  /// Image objects of one folder, natural-ordered, cached for the session so
  /// the detail page and cover expansion share the listing.
  Future<List<Pan115Obj>> _folderImagesOf(String folderPath) async {
    List<Pan115Obj>? cached = _folderImages[folderPath];
    if (cached != null) {
      return cached;
    }
    List<Pan115Obj> images = imageObjsSorted(await _listAll(folderPath));
    _folderImages[folderPath] = images;
    return images;
  }

  /// 115 CDN direct link of one file, cached unless [refresh] is requested.
  Future<String?> _rawUrl(String path, {bool refresh = false}) async {
    if (!refresh) {
      String? cached = _rawUrls[path];
      if (cached != null) {
        return cached;
      }
    }
    try {
      Pan115Envelope envelope = await _authenticatedPost('/api/fs/get', {
        'path': path,
      });
      String? url = Pan115Parser.parseRawUrl(envelope);
      if (url != null) {
        _rawUrls[path] = url;
        _urlToPath[url] = path;
      }
      return url;
    } catch (e) {
      log.error('Pan115Plugin raw_url failed: $path', e);
      return null;
    }
  }

  /// Page counts and (for folders without a usable `thumb`) cover direct
  /// links of [folders]. One unreadable folder degrades to "no page count /
  /// no cover" instead of blanking the whole library, like WebDAV does.
  Future<_Expansion> _expandFolders(List<Pan115Obj> folders) async {
    if (folders.isEmpty) {
      return _Expansion(const {}, const {});
    }
    Map<String, List<Pan115Obj>> listings = await mapInBatches(
      [
        for (Pan115Obj folder in folders)
          Pan115Parser.childPathOf(_rootPath, folder.name),
      ],
      concurrency: folderConcurrency,
      fetch: (String path) async {
        try {
          return await _folderImagesOf(path);
        } catch (e) {
          log.error('Pan115Plugin folder listing failed: $path', e);
          return const <Pan115Obj>[];
        }
      },
    );

    Map<String, int> imageCounts = {};
    List<_PendingCover> pending = [];
    for (Pan115Obj folder in folders) {
      String path = Pan115Parser.childPathOf(_rootPath, folder.name);
      List<Pan115Obj> images = listings[path] ?? const [];
      imageCounts[path] = images.length;
      // No usable thumb from OpenList: fall back to the shared cover rule and
      // resolve that file's direct link.
      if (!folder.hasThumb) {
        Pan115Obj? cover = pickCoverObj(images);
        if (cover != null) {
          pending.add(
            _PendingCover(
              folderPath: path,
              filePath: Pan115Parser.childPathOf(path, cover.name),
            ),
          );
        }
      }
    }

    Map<_PendingCover, String?> resolved = await mapInBatches(
      pending,
      concurrency: rawUrlConcurrency,
      fetch: (_PendingCover item) => _rawUrl(item.filePath),
    );
    Map<String, String> covers = {};
    for (_PendingCover item in pending) {
      String? url = resolved[item];
      if (url != null) {
        covers[item.folderPath] = url;
      }
    }
    return _Expansion(imageCounts, covers);
  }

  // ----------------------------------------------------------- SitePlugin ---

  @override
  Future<PluginListResult> fetchList(
    PluginEntry entry,
    int page, {
    String? nextUrl,
  }) async {
    _ensureConfigured();
    Pan115ListResult result = await _rootPage(page);
    List<Pan115Obj> folders = [
      for (Pan115Obj obj in result.content)
        if (obj.isDir) obj,
    ];
    _Expansion expansion = await _expandFolders(folders);
    return PluginListResult(
      assembleComics(
        rootPath: _rootPath,
        entries: folders,
        imageCountByPath: expansion.imageCounts,
        coverUrlByPath: expansion.covers,
      ),
      result.hasMore ? '${page + 1}' : null,
    );
  }

  @override
  Future<PluginListResult> search(String keyword, int page) async {
    _ensureConfigured();
    List<Pan115Obj> all = await collectListPages((int page) => _rootPage(page));
    List<Pan115Obj> matched = filterFoldersByName(all, keyword);
    int start = (page - 1) * pageSize;
    if (start >= matched.length) {
      return PluginListResult(const [], null);
    }
    int end = start + pageSize;
    if (end > matched.length) {
      end = matched.length;
    }
    List<Pan115Obj> slice = matched.sublist(start, end);
    _Expansion expansion = await _expandFolders(slice);
    return PluginListResult(
      assembleComics(
        rootPath: _rootPath,
        entries: slice,
        imageCountByPath: expansion.imageCounts,
        coverUrlByPath: expansion.covers,
      ),
      end < matched.length ? '${page + 1}' : null,
    );
  }

  @override
  Future<PluginComicDetail> fetchDetail(PluginComic comic) async {
    _ensureConfigured();
    List<Pan115Obj> images = await _folderImagesOf(comic.detailUrl);
    if (images.isEmpty) {
      throw PluginSiteException(message: 'pluginPan115EmptyFolder'.tr);
    }
    List<String> paths = [
      for (Pan115Obj image in images)
        Pan115Parser.childPathOf(comic.detailUrl, image.name),
    ];
    Map<String, String> rawUrls = await mapInBatches(
      paths,
      concurrency: rawUrlConcurrency,
      fetch: (String path) async => (await _rawUrl(path)) ?? '',
    );
    List<String> urls = [
      for (String path in paths)
        if (rawUrls[path] != null) rawUrls[path]!,
    ];
    if (urls.isEmpty) {
      throw PluginSiteException(message: 'pluginPan115LoadFailed'.tr);
    }
    return PluginComicDetail(comic: comic, imageUrls: urls);
  }

  /// Direct links expire quickly; resolve a fresh one just before download.
  /// No OpenList token is attached to the CDN url.
  @override
  Future<PluginDownloadSource> resolveDownloadSource(PluginImage image) async {
    String? url = image.url;
    if (url == null) {
      return super.resolveDownloadSource(image);
    }
    String? path = _urlToPath[url];
    if (path == null) {
      return PluginDownloadSource.url(url);
    }
    String? fresh = await _rawUrl(path, refresh: true);
    if (fresh == null || fresh.isEmpty) {
      throw PluginSiteException(
        message: 'pluginPan115LoadFailed'.tr,
        retryable: true,
      );
    }
    return PluginDownloadSource.url(fresh);
  }

  @override
  Future<void> onRefresh() async {
    _rootPages.clear();
    _folderImages.clear();
    _rawUrls.clear();
    _urlToPath.clear();
  }

  /// Server/username/password/token/root-path editor on the plugin home card.
  /// Same pattern as the WebDAV dialog; credentials are persisted in clear
  /// text - see lib/src/plugin/README.md.
  @override
  Future<void> editSettings(BuildContext context) async {
    TextEditingController serverController = TextEditingController(
      text: _server ?? '',
    );
    TextEditingController usernameController = TextEditingController(
      text: _username,
    );
    TextEditingController passwordController = TextEditingController(
      text: _password,
    );
    TextEditingController tokenController = TextEditingController(
      text: _savedToken ?? '',
    );
    TextEditingController rootPathController = TextEditingController(
      text: _rootPath,
    );

    bool? confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: Text('pluginPan115Settings'.tr),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: serverController,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: 'pluginPan115Server'.tr,
                  hintText: 'pluginPan115ServerHint'.tr,
                ),
              ),
              TextField(
                controller: usernameController,
                decoration: InputDecoration(
                  labelText: 'pluginPan115Username'.tr,
                ),
              ),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'pluginPan115Password'.tr,
                ),
              ),
              TextField(
                controller: tokenController,
                decoration: InputDecoration(
                  labelText: 'pluginPan115Token'.tr,
                  hintText: 'pluginPan115TokenHint'.tr,
                ),
              ),
              TextField(
                controller: rootPathController,
                decoration: InputDecoration(
                  labelText: 'pluginPan115RootPath'.tr,
                  hintText: 'pluginPan115RootPathHint'.tr,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back<bool>(result: false),
            child: Text('cancel'.tr),
          ),
          TextButton(
            onPressed: () => Get.back<bool>(result: true),
            child: Text('OK'.tr),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }
    await pluginSetting.saveOpenlistConfig(
      id,
      server: serverController.text,
      username: usernameController.text,
      password: passwordController.text,
      token: tokenController.text,
      rootPath: rootPathController.text,
    );
    _token = null;
    _preferLogin = false;
    _rootPages.clear();
    _folderImages.clear();
    _rawUrls.clear();
    _urlToPath.clear();
  }
}

class _Expansion {
  final Map<String, int> imageCounts;
  final Map<String, String> covers;

  const _Expansion(this.imageCounts, this.covers);
}

class _PendingCover {
  /// Folder the cover belongs to (also the comic id).
  final String folderPath;

  /// Cover file whose `raw_url` must be resolved.
  final String filePath;

  const _PendingCover({required this.folderPath, required this.filePath});
}
