/// Pure assembly of WebDAV directory listings into plugin models. No
/// Flutter, no network: the [WebDavPlugin] client feeds it PROPFIND parse
/// results and unit tests feed synthetic ones.
import 'package:jhentai/src/plugin/plugin_models.dart';
import 'package:jhentai/src/plugin/sites/local/local_cover_picker.dart';

import 'webdav_parser.dart';

/// One comic = one child collection of the WebDAV root: title = folder
/// name, cover = the folder's cover image (owner-fixed cover-name rule, see
/// [pickCoverPath]) falling back to its first image in natural order.
///
/// [imagesByHref] maps a collection href to its image resources in natural
/// order (fetched by the caller); [detailUrlOf] turns a collection into its
/// folder url, against which image hrefs are resolved.
List<PluginComic> assembleComics({
  required List<WebDavResource> collections,
  required Map<String, List<WebDavResource>> imagesByHref,
  required String Function(WebDavResource collection) detailUrlOf,
}) {
  List<PluginComic> comics = [];
  for (WebDavResource collection in collections) {
    String name = WebDavParser.displayNameOf(collection);
    String folderUrl = detailUrlOf(collection);

    List<WebDavResource> images = imagesByHref[collection.href] ?? const [];
    // Cover rule applies to the decoded file name (see [isCoverImageName]),
    // while the resolved url keeps the server's raw (percent-encoded) href so
    // spaces/CJK names survive.
    String? coverHref;
    for (WebDavResource image in images) {
      if (isCoverImageName(WebDavParser.fileNameOf(image))) {
        coverHref = image.href;
        break;
      }
    }
    coverHref ??= images.isEmpty ? null : images.first.href;

    comics.add(PluginComic(
      id: collection.href,
      title: name,
      coverUrl: coverHref == null ? null : WebDavParser.resolveHref(folderUrl, coverHref),
      pageCount: images.isEmpty ? null : images.length,
      detailUrl: folderUrl,
    ));
  }
  return comics;
}

/// Search filter over folder names, case-insensitive substring.
List<WebDavResource> filterCollectionsByName(List<WebDavResource> collections, String keyword) {
  String trimmed = keyword.trim().toLowerCase();
  if (trimmed.isEmpty) {
    return collections;
  }
  return collections
      .where((WebDavResource c) => WebDavParser.displayNameOf(c).toLowerCase().contains(trimmed))
      .toList();
}

/// Image urls of one folder for the detail page, in natural order.
/// Credentials travel as request headers registered in `pluginImageHeaders`,
/// never inside the url, so non-ASCII/special-character secrets survive. The
/// server's raw hrefs are used so percent-encoded names round-trip.
List<String> assembleImageUrls(List<WebDavResource> images, String folderUrl) {
  return [for (WebDavResource image in images) WebDavParser.resolveHref(folderUrl, image.href)];
}

/// Bounded-concurrency map used when fetching every sub-folder's image
/// listing. Pure orchestration, no Flutter: at most [concurrency] fetches are
/// in flight and results land under each collection's href.
Future<Map<String, List<WebDavResource>>> fetchImagesForCollections(
  List<WebDavResource> collections, {
  required Future<List<WebDavResource>> Function(WebDavResource collection) fetchImages,
  int concurrency = 4,
}) async {
  Map<String, List<WebDavResource>> result = {};
  List<WebDavResource> queue = List.of(collections);
  while (queue.isNotEmpty) {
    List<WebDavResource> batch = queue.take(concurrency).toList();
    queue.removeRange(0, batch.length);
    List<List<WebDavResource>> lists = await Future.wait([for (WebDavResource c in batch) fetchImages(c)]);
    for (int i = 0; i < batch.length; i++) {
      result[batch[i].href] = lists[i];
    }
  }
  return result;
}
