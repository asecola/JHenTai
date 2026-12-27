import 'package:test/test.dart';

import 'package:jhentai/src/plugin/sites/sshs/sshs_parser.dart';

import 'sshs_parser_fixtures.dart';

void main() {
  group('SshsParser.parseList', () {
    test('extracts comics with id, title, cover, page count and category', () {
      SshsListParse parse = SshsParser.parseList(SshsParserFixtures.listPage, SshsParserFixtures.baseUrl);

      expect(parse.comics.length, 2);

      PluginComic first = parse.comics[0];
      expect(first.id, '72925');
      expect(first.title, '雪晴Astra 原神 莫娜女仆');
      expect(first.coverUrl, 'https://cdn.sshs.rip/0f/de/0fbea5c04d24978f23ba4cfbe00b1cde.webp');
      expect(first.pageCount, 100);
      expect(first.category, 'R-15');
      expect(first.detailUrl, 'https://www.hentaiclub.net/r15/72925.html');

      PluginComic second = parse.comics[1];
      expect(second.id, '72924');
      expect(second.title, '樱落酱w 碧蓝航线');
      expect(second.coverUrl, 'https://cdn.sshs.rip/thumbnail/thumb_d1225356609bdd3ab18705868a527577.webp');
      expect(second.pageCount, 24);
      /// No item-sort span: category falls back to the href segment.
      expect(second.category, 'R-18');
    });

    test('next page url is parsed from the rel=next link', () {
      SshsListParse parse = SshsParser.parseList(SshsParserFixtures.listPage, SshsParserFixtures.baseUrl);
      expect(parse.nextPageUrl, 'https://www.hentaiclub.net/page/2/');
      expect(parse.hasNext, isTrue);
    });

    test('duplicate anchors of one comic are merged into a single comic', () {
      SshsListParse parse = SshsParser.parseList(SshsParserFixtures.searchPage, SshsParserFixtures.baseUrl);
      expect(parse.comics.length, 1);
      expect(parse.comics.first.id, '111');
      expect(parse.comics.first.title, '莫娜同人');
      expect(parse.comics.first.category, 'R-15');
      expect(parse.comics.first.pageCount, 50);
      expect(parse.nextPageUrl, isNull);
    });

    test('a page without comic anchors yields an empty result', () {
      SshsListParse parse = SshsParser.parseList(SshsParserFixtures.emptyPage, SshsParserFixtures.baseUrl);
      expect(parse.comics, isEmpty);
      expect(parse.nextPageUrl, isNull);
      expect(parse.hasNext, isFalse);
    });
  });

  group('SshsParser.parseDetail', () {
    test('extracts title, deduplicated original images and tags', () {
      SshsDetailParse parse = SshsParser.parseDetail(SshsParserFixtures.detailPage, 'https://www.hentaiclub.net/r15/72925.html');

      expect(parse.title, '雪晴Astra 原神 莫娜女仆');
      expect(parse.imageUrls, [
        'https://cdn.sshs.rip/0f/de/0fbea5c04d24978f23ba4cfbe00b1cde.webp',
        'https://cdn.sshs.rip/29/b1/292324cd7ad98a854e15b3c8ea1c29b1.webp',
      ]);
      expect(parse.tags, ['雪晴Astra', '原神']);
      expect(parse.nextPageUrl, isNull);
    });
  });

  group('SshsParser helpers', () {
    test('extractDetailId works for paths and absolute urls', () {
      expect(SshsParser.extractDetailId('/r15/72925.html'), '72925');
      expect(SshsParser.extractDetailId('https://x.com/r18/42.html?q=1'), '42');
      expect(SshsParser.extractDetailId('/sort/r15.html'), isNull);
      expect(SshsParser.extractDetailId('/r15rand'), isNull);
    });

    test('categoryFromDetailUrl maps segments to rating labels', () {
      expect(SshsParser.categoryFromDetailUrl('/r15/1.html'), 'R-15');
      expect(SshsParser.categoryFromDetailUrl('https://x.com/r18/1.html'), 'R-18');
      expect(SshsParser.categoryFromDetailUrl('/'), isNull);
    });

    test('a detail next-comic link is not treated as image pagination', () {
      String html = SshsParserFixtures.detailPage.replaceFirst(
        '</main>',
        '<nav><a href="/r15/999.html" rel="next" aria-label="下一篇">»</a></nav></main>',
      );
      SshsDetailParse parse = SshsParser.parseDetail(html, 'https://www.hentaiclub.net/r15/72925.html');
      expect(parse.nextPageUrl, isNull);
    });
  });
}
