import 'package:jhentai/src/plugin/plugin_models.dart';
import 'package:jhentai/src/plugin/sites/local/local_cover_picker.dart';

/// Pure mapping from the host's local gallery scan data (see
/// [LocalGalleryService]) to plugin models. No Flutter or service
/// dependencies, so it can be unit-tested in a plain Dart VM.

/// Root path marker under which galleries of every scan directory are
/// grouped by their parent directory (the scan root). Mirrors
/// [LocalGalleryService.rootPath].
const String pluginLocalRootPath = '';

/// One scanned local gallery flattened for mapping, so tests don't need
/// LocalGallery/GalleryImage construction.
class LocalGalleryBrief {
  final String title;
  final String path;

  /// Cover image path as [LocalGalleryService] stores it - relative to the
  /// visible dir, resolvable by EHImage. Null when the gallery directory is
  /// not readable any more.
  final String? coverPath;
  final int imageCount;

  /// Image paths of the gallery in natural order, in the same relative
  /// shape the service stores in GalleryImage.path (so a picked cover is
  /// directly usable by EHImage). Optional: when set, the cover follows the
  /// owner-fixed cover rule (see [pickCoverPath]) instead of the service's
  /// first-image cover.
  final List<String> imagePathsInNaturalOrder;

  const LocalGalleryBrief({
    required this.title,
    required this.path,
    required this.coverPath,
    required this.imageCount,
    this.imagePathsInNaturalOrder = const [],
  });
}

/// Cover of one local gallery: the cover-name rule over the folder's image
/// paths when known ([pickCoverPath]), otherwise the service-provided cover.
String? resolveLocalCoverPath(String? serviceCover, List<String> imagePathsInNaturalOrder) {
  if (imagePathsInNaturalOrder.isNotEmpty) {
    return pickCoverPath(imagePathsInNaturalOrder);
  }
  return serviceCover;
}

/// Turn the service's flat gallery list into plugin comics.
///
/// Galleries without a readable cover are skipped silently - the service
/// drops them on the next refresh anyway.
List<PluginComic> mapLocalGalleriesToComics(List<LocalGalleryBrief> galleries) {
  List<PluginComic> comics = [];
  for (LocalGalleryBrief gallery in galleries) {
    String? coverPath = resolveLocalCoverPath(gallery.coverPath, gallery.imagePathsInNaturalOrder);
    if (coverPath == null) {
      continue;
    }
    comics.add(PluginComic(
      id: gallery.path,
      title: gallery.title,
      coverPath: coverPath,
      pageCount: gallery.imageCount > 0 ? gallery.imageCount : null,
      detailUrl: gallery.path,
    ));
  }
  return comics;
}

/// Filter comics by [keyword] against the title, case-insensitive. An empty
/// keyword keeps everything.
List<PluginComic> filterLocalComicsByTitle(List<PluginComic> comics, String keyword) {
  String trimmed = keyword.trim().toLowerCase();
  if (trimmed.isEmpty) {
    return comics;
  }
  return comics.where((PluginComic comic) => comic.title.toLowerCase().contains(trimmed)).toList();
}

/// Read progress storage key for the local plugin, consistent with the
/// '<pluginId>:<id>' shape of the other plugins while staying stable across
/// refreshes (the gallery directory path is the identity).
String localReadProgressKey(String galleryPath) => 'local:' + galleryPath;
