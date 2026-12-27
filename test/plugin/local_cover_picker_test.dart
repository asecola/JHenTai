import 'package:test/test.dart';

import 'package:jhentai/src/plugin/sites/local/local_cover_picker.dart';
import 'package:jhentai/src/plugin/sites/local/local_gallery_mapper.dart';
import 'package:jhentai/src/plugin/plugin_models.dart';

void main() {
  group('pickCoverPath', () {
    test('prefers a cover-named image over the natural-first one', () {
      expect(pickCoverPath(['1.jpg', '2.jpg', 'cover.jpg']), 'cover.jpg');
    });

    test('matches case-insensitively and on prefixes/suffixes', () {
      expect(pickCoverPath(['a.jpg', 'Cover.png']), 'Cover.png');
      expect(pickCoverPath(['xxx_cover.webp', 'b.jpg']), 'xxx_cover.webp');
    });

    test('first cover match wins when several match (input in natural order)', () {
      expect(pickCoverPath(['9_Cover.png', '10_cover.jpg', 'cover.gif']), '9_Cover.png');
    });

    test('falls back to the first image and returns null for an empty list', () {
      expect(pickCoverPath(['1.jpg', '2.jpg']), '1.jpg');
      expect(pickCoverPath(const []), isNull);
    });

    test('ignores directory segments: a folder named covers is not a cover image', () {
      expect(isCoverImageName('/gallery/covers/1.jpg'), isFalse);
      expect(isCoverImageName('/gallery/COVER/2.jpg'), isFalse);
      expect(isCoverImageName('C:\\g\\cover.jpg'), isTrue);
      expect(isCoverImageName('C:\\g\\my-cover.png'), isTrue);
    });
  });

  group('mapLocalGalleriesToComics', () {
    test('maps briefs to local-path comics and applies the cover rule', () {
      List<PluginComic> comics = mapLocalGalleriesToComics([
        LocalGalleryBrief(
          title: 'A',
          path: '/sdcard/gallery/A',
          coverPath: 'gallery/A/1.jpg',
          imageCount: 2,
          imagePathsInNaturalOrder: const ['gallery/A/1.jpg', 'gallery/A/cover.jpg'],
        ),
        LocalGalleryBrief(
          title: 'B',
          path: '/sdcard/gallery/B',
          coverPath: 'gallery/B/1.jpg',
          imageCount: 1,
          imagePathsInNaturalOrder: const ['gallery/B/1.jpg'],
        ),
        LocalGalleryBrief(title: 'C', path: '/sdcard/gallery/C', coverPath: null, imageCount: 0),
      ]);

      expect(comics.length, 2);
      expect(comics[0].id, '/sdcard/gallery/A');
      expect(comics[0].coverPath, 'gallery/A/cover.jpg');
      expect(comics[0].coverUrl, isNull);
      expect(comics[0].pageCount, 2);
      expect(comics[1].coverPath, 'gallery/B/1.jpg');
      // Gallery without a readable cover is skipped.
      expect(comics.any((PluginComic c) => c.title == 'C'), isFalse);
    });

    test('filterLocalComicsByTitle filters case-insensitively', () {
      List<PluginComic> comics = [
        PluginComic(id: '1', title: 'Hello World', detailUrl: 'u1'),
        PluginComic(id: '2', title: '其他', detailUrl: 'u2'),
      ];
      expect(filterLocalComicsByTitle(comics, 'hello').length, 1);
      expect(filterLocalComicsByTitle(comics, '  ').length, 2);
    });

    test('localReadProgressKey uses the gallery path', () {
      expect(localReadProgressKey('/sdcard/gallery/A'), 'local:/sdcard/gallery/A');
    });
  });
}
