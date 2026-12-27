import 'package:test/test.dart';

import 'package:jhentai/src/plugin/sites/webdav/webdav_assembler.dart';
import 'package:jhentai/src/plugin/sites/webdav/webdav_parser.dart';
import 'package:jhentai/src/plugin/plugin_models.dart';

import 'webdav_fixtures.dart';

void main() {
  group('assembleComics', () {
    test('maps child collections to comics and picks the cover image', () {
      WebDavPropfindParse rootParse = WebDavParser.parseMultistatus(webdavRootListing);
      List<WebDavResource> collections = WebDavParser.childCollections(rootParse, '/dav/comics/');
      const String rootUrl = 'https://h/dav/comics/';

      WebDavPropfindParse folder = WebDavParser.parseMultistatus(webdavFolderListing);
      List<WebDavResource> images = WebDavParser.imageFiles(folder);

      List<PluginComic> comics = assembleComics(
        collections: collections,
        imagesByHref: {
          '/dav/comics/A%20Comic/': images,
          '/dav/comics/%E4%B8%AD%E6%96%87%E5%90%8D/': const [],
        },
        detailUrlOf: (WebDavResource c) => WebDavParser.resolveHref(rootUrl, c.href),
      );

      expect(comics.length, 2);
      expect(comics[0].title, 'A Comic');
      // Cover rule beats natural-first: 1.jpg sorts first but cover.jpg wins.
      expect(comics[0].coverUrl, 'https://h/dav/comics/A%20Comic/cover.jpg');
      expect(comics[0].pageCount, 3);
      // Folder without a fetched listing still appears, just without cover/count.
      expect(comics[1].title, '中文名');
      expect(comics[1].coverUrl, isNull);
      expect(comics[1].detailUrl, 'https://h/dav/comics/%E4%B8%AD%E6%96%87%E5%90%8D/');
    });

    test('several cover-named files resolve to the first in natural order', () {
      WebDavPropfindParse parse = WebDavParser.parseMultistatus(webdavMultiCoverListing);
      List<WebDavResource> collections = [parse.resources.first];
      List<WebDavResource> images = WebDavParser.imageFiles(parse);

      List<PluginComic> comics = assembleComics(
        collections: collections,
        imagesByHref: {'/dav/C/': images},
        detailUrlOf: (WebDavResource c) => 'https://h/dav/C/',
      );

      expect(comics.single.coverUrl, 'https://h/dav/C/Cover.png');
    });
  });

  group('assembleImageUrls', () {
    test('returns natural-ordered urls without embedding credentials', () {
      WebDavPropfindParse parse = WebDavParser.parseMultistatus(webdavFolderListing);
      List<WebDavResource> images = WebDavParser.imageFiles(parse);

      List<String> urls = assembleImageUrls(images, 'https://h/dav/comics/A%20Comic/');
      expect(urls.length, 3);
      expect(urls,
          [
            'https://h/dav/comics/A%20Comic/1.jpg',
            'https://h/dav/comics/A%20Comic/2.webp',
            'https://h/dav/comics/A%20Comic/cover.jpg',
          ]);
      for (String url in urls) {
        expect(Uri.parse(url).userInfo, isEmpty);
      }
    });
  });

  group('filterCollectionsByName', () {
    test('filters by decoded display name, case-insensitively', () {
      WebDavPropfindParse parse = WebDavParser.parseMultistatus(webdavRootListing);
      List<WebDavResource> collections = WebDavParser.childCollections(parse, '/dav/comics/');
      expect(filterCollectionsByName(collections, 'a comic').length, 1);
      expect(filterCollectionsByName(collections, '中文').single.displayName, isNull);
      expect(filterCollectionsByName(collections, '  ').length, 2);
    });
  });

  group('fetchImagesForCollections', () {
    test('runs bounded batches and keys results by href', () async {
      List<WebDavResource> collections = [
        const WebDavResource(href: 'a'),
        const WebDavResource(href: 'b'),
        const WebDavResource(href: 'c'),
        const WebDavResource(href: 'd'),
        const WebDavResource(href: 'e'),
      ];
      int running = 0;
      int maxRunning = 0;
      Map<String, List<WebDavResource>> result = await fetchImagesForCollections(
        collections,
        concurrency: 2,
        fetchImages: (WebDavResource c) async {
          running++;
          maxRunning = maxRunning < running ? running : maxRunning;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          running--;
          return [WebDavResource(href: c.href + '-image')];
        },
      );
      expect(result.keys.toSet(), {'a', 'b', 'c', 'd', 'e'});
      expect(result['c']!.single.href, 'c-image');
      expect(maxRunning, lessThanOrEqualTo(2));
    });
  });
}
