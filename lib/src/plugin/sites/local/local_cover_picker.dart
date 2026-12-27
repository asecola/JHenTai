/// Pure cover-selection helpers shared by the local and WebDAV plugins
/// (rule fixed by the owner 2026-12-27): prefer images whose *file name*
/// contains 'cover' (case-insensitive, e.g. cover.jpg, Cover.png,
/// xxx_cover.webp), falling back to the first image in natural order. When
/// several images match, the first match in natural order wins.
///
/// Pure Dart: no Flutter, no dart:io, unit-testable in a plain VM.
library;

/// The single place deciding a cover among image paths/names, given in
/// natural order. Returns null for an empty list.
String? pickCoverPath(List<String> imagePathsInNaturalOrder) {
  for (String path in imagePathsInNaturalOrder) {
    if (isCoverImageName(path)) {
      return path;
    }
  }
  return imagePathsInNaturalOrder.isEmpty ? null : imagePathsInNaturalOrder.first;
}

/// Whether a file name (or path) counts as a cover image: its base name
/// contains 'cover' case-insensitively, e.g. cover.jpg, Cover.png,
/// xxx_cover.webp. Directory segments are ignored, so a folder named
/// 'covers' does not turn every image inside it into a cover.
bool isCoverImageName(String path) {
  String normalized = path.replaceAll('\\', '/');
  int slash = normalized.lastIndexOf('/');
  String name = slash < 0 ? normalized : normalized.substring(slash + 1);
  return name.toLowerCase().contains('cover');
}
