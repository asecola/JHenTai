# Site plugins

This directory contains JHenTai's site plugin layer: third-party comic sites are integrated as plugins while the reading experience is fully reused from the host app (`ReadPage` with `ReadMode.local`).

## Layout

- `plugin_models.dart` - plain data models shared by all plugins (`PluginEntry`, `PluginImage`, `PluginComic`, `PluginComicDetail`, `PluginListResult`). No Flutter dependencies so parsers can be tested in a plain Dart VM. An image is either a network url or a local file path (`PluginImage.url` / `.path`), and `PluginComic.coverImage` unifies both for the UI.
- `site_plugin.dart` - the `SitePlugin` interface every site implements: `id`, `name`, `icon?`, `defaultBaseUrl`, `fallbackBaseUrls`, `entries`, `fetchList`, `search`, `fetchDetail`.
- `plugin_registry.dart` - compile-time registry; `PluginRegistry.plugins` is what the UI iterates.
- `plugin_http.dart` - host-owned HTTP layer (`pluginHttp`). Plugins never build their own Dio: it reuses the app's network settings (live timeouts, global proxy override initialized by `EHRequest`), sends a desktop browser UA and an optional Referer, and wraps errors into `PluginSiteException`. A domain-fronting host->IP table is reserved here (commented) but not enabled yet.
- `plugin_setting.dart` - per-plugin persistence (`enabled` flag + custom base url) in the `local_config` table via the standard `JHLifeCircleBeanWithConfigStorage` bean pattern. Registered as `pluginSetting` in `main.dart`'s bean list.
- `plugin_image_headers.dart` - per-plugin request headers for plugin images. WebDAV needs `Authorization` on every image; credentials are deliberately NOT put in the url: dart:io's HttpClient base64-encodes `uri.userInfo` verbatim without percent-decoding it (sdk/lib/_http/http_impl.dart), so any url-encoded character would reach the server still encoded and auth would fail. Plugins register a url prefix + header supplier, and `EHImage` looks them up when it builds its network provider.
- `sites/<id>/` - one directory per site with `client + parser` split:
  - `<id>_parser.dart` is a **pure function** of the response string (HTML for web sites, WebDAV XML for `webdav`; depends only on `package:html` / `package:xml`) and returns models - this is what unit tests cover.
  - `<id>_plugin.dart` implements `SitePlugin`: builds urls, fetches via `pluginHttp` (with automatic fallback to `fallbackBaseUrls` when the primary domain fails), and delegates parsing.

## How to add a new site

1. Create `lib/src/plugin/sites/<id>/<id>_parser.dart` and `<id>_plugin.dart`. The parser should locate content by stable anchors (href patterns, img attributes, link text) instead of container class names, and prefer parsed pagination links over constructing urls.
2. Implement `SitePlugin`: declare `id` (stable, used in settings + read progress keys), `name`, `defaultBaseUrl`, `fallbackBaseUrls`, and one `PluginEntry` per list view.
3. Register it in `PluginRegistry._plugins` (compile-time). The interface is intentionally narrow so a future JS/rule plugin engine can produce `SitePlugin` instances at runtime and call `PluginRegistry.register` - that engine is out of scope for now.
4. Add a pure-Dart unit test under `test/plugin/` with synthetic HTML fixtures following the real anchors, and run it with `dart test` in a standalone package (the parser must not import Flutter).
5. If the site needs new user-facing strings, add them to `lib/src/l18n/en_US.dart` and `lib/src/l18n/zh_CN.dart` (other locales fall back to English).

## Built-in plugins

- `local` (id `local`, default enabled, listed first) reads the host's own scan result: `localGalleryService.allGalleries` over `downloadSetting.extraGalleryScanPath`. Covers and images are local file paths, so `EHImage` renders them in file mode exactly like the download page; reading goes through `ReadMode.local` with progress key `local:<gallery path>` (matching `buildLocalGalleryReadPageInfo`). Pull-to-refresh calls `localGalleryService.refreshLocalGalleries()` before reloading, and an empty list points at the download scan-path setting.
- `webdav` (id `webdav`) maps a WebDAV root to comics: each immediate sub-folder is one comic, its images are the folder's image files in natural order, the cover follows the owner-fixed rule (file name containing `cover`, else first in natural order - see `sites/local/local_cover_picker.dart`). PROPFIND Depth:1 parsing lives in `webdav_parser.dart`, assembly in `webdav_assembler.dart`; sub-folder listings are fetched with bounded concurrency and cached per session. Connection fields live in the `webdav*` extension fields of `pluginSetting`; the **password is stored in clear text** in the `local_config` table - a deliberate phase-2 trade-off, encryption is out of scope.
- `pan115` (id `pan115`) reads a 115 library **through the owner's OpenList gateway** (`https://your-openlist.example.com`, 115 mounted under `/115`); it never talks to the 115 official API. It logs in with `POST /api/auth/login`, lists directories with `POST /api/fs/list` (`per_page=1000`, following pages while `total` says more exist) and resolves reading images through `POST /api/fs/get` -> `data.raw_url`. Mapping mirrors `webdav`: one sub-folder = one comic, images natural-ordered, cover = `content.thumb` when OpenList returns one, otherwise the shared cover rule applied to the folder listing. Connection fields live in the `openlist*` extension fields of `pluginSetting`; like WebDAV, the password is stored in clear text.

## Cover rule

The folder-based plugins (local, webdav, pan115) pick the cover with the same pure function (`pickCoverPath`): prefer the image whose **file name** contains `cover` case-insensitively (`cover.jpg`, `Cover.png`, `xxx_cover.webp`); otherwise the first image in natural order. Several matches -> first in natural order. Directory segments are ignored, so a folder named `covers` does not make every image a cover.

## Settings & domain switching

- Plugins are enabled/disabled on the plugin page (Plugins tab in the left drawer / desktop sidebar). The switch persists to the `local_config` table (key `pluginSetting`, no DB schema change).
- Each plugin's main domain is editable (pencil icon on its card) when `editableBaseUrl` is true; `local` and `webdav` hide that entry and `webdav` instead opens a dedicated connection dialog (`hasSettings` / `editSettings`). Flexible domains rotate; when a request on the primary domain fails, the plugin automatically retries the same url on `fallbackBaseUrls` in order, and parsed relative links are re-based onto whichever domain served the page.
- Network traffic goes through `pluginHttp`, so app-level proxy settings apply to plugins automatically.

## 115 网盘 (OpenList)

`pan115` is the only plugin whose traffic goes through an external gateway rather than the site itself: the owner's OpenList instance exposes the 115 storage under `/115`, and the plugin speaks OpenList's HTTP API (`/api/auth/login`, `/api/fs/list`, `/api/fs/get`) through `pluginHttp`. Direct 115 API access (cookies, risk control) is deliberately not implemented.

- Credentials: **username + password is the primary path**. OpenList hashes the submitted password itself, so the app sends it once and keeps only the resulting token in memory. A user-provided long-lived token is accepted as an optional shortcut (the `openlistToken` field) for setups where login is limited; the persisted password stays as the fallback so the plugin can re-login after a token expires or the password changes. Both secrets live in `local_config` in clear text, exactly like WebDAV.
- 401 handling: the token is cleared and one login + retry happens transparently; a repeated failure surfaces as a wrong-credentials/no-permission message.
- Pagination: `/api/fs/list` runs with `per_page=1000`; when `total` exceeds the returned entries the plugin follows `page` until it is exhausted (bounded at 50 pages), so a library bigger than one page is not silently truncated.
- Covers: `content.thumb` wins when OpenList returns one; otherwise the shared cover rule (`pickCoverPath`) is applied to the folder listing and that file's `raw_url` is fetched. Search filters the fetched folder names because `/api/fs/search` depends on the optional search index and scans the whole storage tree.
## Reading

Plugin comics never touch the read page internals: `fetchDetail` returns the full original image url list, and the plugin detail page builds a `ReadPageInfo(mode: ReadMode.local, images: [...], readProgressRecordStorageKey: '<pluginId>:<comicId>', useSuperResolution: false)` and pushes `Routes.read`. Read progress is stored under the same key by the existing read page.
