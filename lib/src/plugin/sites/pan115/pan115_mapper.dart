import 'package:jhentai/src/plugin/plugin_models.dart';
import 'package:jhentai/src/plugin/sites/local/local_cover_picker.dart';
import 'package:jhentai/src/utils/file_util.dart';

import 'pan115_parser.dart';

/// Pure mapping of OpenList directory entries to plugin models for the 115
/// plugin. Mirrors the WebDAV plugin: every immediate sub-folder of the root
/// is one comic, its images are the folder's image files in natural order and
/// the cover follows the owner-fixed rule shared with local/WebDAV
/// ([pickCoverPath] / [isCoverImageName] in local_cover_picker.dart) instead
/// of keeping a second copy of it.

/// Whether [obj] counts as an image, using [FileUtil.isImageExtension] so a
/// 115 folder behaves exactly like a local/WebDAV folder.
bool isImageObj(Pan115Obj obj) =>
    !obj.isDir && FileUtil.isImageExtension(obj.name);

/// Image objects of [objs] in natural order (by file name).
List<Pan115Obj> imageObjsSorted(List<Pan115Obj> objs) {
  List<Pan115Obj> images = [
    for (Pan115Obj obj in objs)
      if (isImageObj(obj)) obj,
  ];
  images.sort(
    (Pan115Obj a, Pan115Obj b) => FileUtil.naturalCompare(a.name, b.name),
  );
  return images;
}

/// Cover file among [imagesInNaturalOrder]: the owner-fixed rule applied
/// through the shared pure function, so this plugin never copies the rule.
Pan115Obj? pickCoverObj(List<Pan115Obj> imagesInNaturalOrder) {
  List<String> names = [for (Pan115Obj obj in imagesInNaturalOrder) obj.name];
  String? picked = pickCoverPath(names);
  if (picked == null) {
    return null;
  }
  for (Pan115Obj obj in imagesInNaturalOrder) {
    if (obj.name == picked) {
      return obj;
    }
  }
  return null;
}

/// One comic per immediate sub-folder of [rootPath]: id/detailUrl = folder
/// path (stable identity, also used for the read-progress key), title = folder
/// name. [imageCountByPath] and [coverUrlByPath] are filled in by the client
/// for folders whose `thumb` is empty (it listed them to find the cover).
List<PluginComic> assembleComics({
  required String rootPath,
  required List<Pan115Obj> entries,
  Map<String, int> imageCountByPath = const {},
  Map<String, String> coverUrlByPath = const {},
}) {
  List<PluginComic> comics = [];
  for (Pan115Obj entry in entries) {
    if (!entry.isDir) {
      continue;
    }
    String path = Pan115Parser.childPathOf(rootPath, entry.name);
    comics.add(
      PluginComic(
        id: path,
        title: entry.name,
        coverUrl: entry.hasThumb ? entry.thumb : coverUrlByPath[path],
        pageCount: imageCountByPath[path],
        detailUrl: path,
      ),
    );
  }
  return comics;
}

/// Folder-name filter used by search, case-insensitive substring. Search runs
/// on the already-fetched root listing: OpenList's `/api/fs/search` needs the
/// search-index middleware and scans the whole storage tree, while this
/// plugin only ever maps the folders directly under the configured root.
List<Pan115Obj> filterFoldersByName(List<Pan115Obj> entries, String keyword) {
  String trimmed = keyword.trim().toLowerCase();
  if (trimmed.isEmpty) {
    return entries;
  }
  return [
    for (Pan115Obj entry in entries)
      if (entry.isDir && entry.name.toLowerCase().contains(trimmed)) entry,
  ];
}

/// Bounded-concurrency map used when listing/expanding several folders (the
/// same shape as the WebDAV assembler's helper, kept here so the 115 plugin
/// has its own pure orchestration). At most [concurrency] futures run at
/// once; results land under their key.
Future<Map<K, V>> mapInBatches<K, V>(
  List<K> keys, {
  required Future<V> Function(K key) fetch,
  int concurrency = 4,
}) async {
  Map<K, V> result = {};
  List<K> queue = List.of(keys);
  while (queue.isNotEmpty) {
    List<K> batch = queue.take(concurrency).toList();
    queue.removeRange(0, batch.length);
    List<V> values = await Future.wait([for (K key in batch) fetch(key)]);
    for (int i = 0; i < batch.length; i++) {
      result[batch[i]] = values[i];
    }
  }
  return result;
}

/// Walk every page of a directory listing, starting at page 1.
///
/// Stops when [total] entries have been collected, when a page comes back
/// empty (a short last page must not trigger an endless walk when a server
/// keeps reporting the full tree), or after [maxPages] requests.
Future<List<Pan115Obj>> collectListPages(
  Future<Pan115ListResult> Function(int page) fetchPage, {
  int maxPages = 50,
}) async {
  List<Pan115Obj> all = [];
  for (int page = 1; page <= maxPages; page++) {
    Pan115ListResult result = await fetchPage(page);
    all.addAll(result.content);
    if (result.content.isEmpty ||
        all.length >= result.total ||
        !result.hasMore) {
      break;
    }
  }
  return all;
}
