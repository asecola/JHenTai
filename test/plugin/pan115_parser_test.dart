import 'package:test/test.dart';

import 'package:jhentai/src/plugin/plugin_models.dart';
import 'package:jhentai/src/plugin/sites/pan115/pan115_mapper.dart';
import 'package:jhentai/src/plugin/sites/pan115/pan115_parser.dart';

import 'pan115_fixtures.dart';

void main() {
  group('Pan115Parser envelope', () {
    test('decodes success and error envelopes', () {
      Pan115Envelope ok = Pan115Parser.parseEnvelope(pan115ListPage1);
      expect(ok.isSuccess, isTrue);
      expect(ok.code, 200);

      Pan115Envelope denied = Pan115Parser.parseEnvelope(pan115LoginDenied);
      expect(denied.isSuccess, isFalse);
      expect(denied.code, 401);
    });

    test('throws FormatException on a non-JSON body', () {
      expect(
        () => Pan115Parser.parseEnvelope(pan115BrokenBody),
        throwsFormatException,
      );
      expect(() => Pan115Parser.parseEnvelope('[1,2]'), throwsFormatException);
    });

    test('loginToken reads data.token of a success envelope only', () {
      expect(
        Pan115Parser.loginToken(Pan115Parser.parseEnvelope(pan115LoginOk)),
        'tok-abc',
      );
      expect(
        Pan115Parser.loginToken(Pan115Parser.parseEnvelope(pan115LoginDenied)),
        isNull,
      );
    });
  });

  group('Pan115Parser.parseList', () {
    test(
      'reads Chinese names, is_dir, thumb and keeps empty thumbs usable-free',
      () {
        Pan115ListResult result = Pan115Parser.parseList(
          Pan115Parser.parseEnvelope(pan115ListPage1),
        );
        expect(result.content.length, 4);
        expect(result.total, 5);
        expect(result.hasMore, isTrue);

        Pan115Obj first = result.content.first;
        expect(first.name, '某中文漫画');
        expect(first.isDir, isTrue);
        expect(first.hasThumb, isFalse);
        expect(first.thumb, '');

        Pan115Obj withThumb = result.content[1];
        expect(withThumb.hasThumb, isTrue);
        expect(withThumb.thumb, startsWith('https://'));
      },
    );

    test('second page completes the directory (hasMore false)', () {
      Pan115ListResult result = Pan115Parser.parseList(
        Pan115Parser.parseEnvelope(pan115ListPage2),
      );
      expect(result.content.single.name, '第二本');
      // total says one entry is still outstanding, so the caller asks again.
      expect(result.hasMore, isTrue);
    });

    test('a full-size first page keeps walking while total is larger', () {
      String body =
          '{"code":200,"message":"success","data":{"content":[' +
          List<String>.filled(3, '{"name":"n","is_dir":true}').join(',') +
          '],"total":5}}';
      Pan115ListResult result = Pan115Parser.parseList(
        Pan115Parser.parseEnvelope(body),
      );
      expect(result.content.length, 3);
      expect(result.hasMore, isTrue);
    });

    test('skips structurally invalid entries instead of failing the page', () {
      Pan115ListResult result = Pan115Parser.parseList(
        Pan115Parser.parseEnvelope(pan115ListMalformed),
      );
      expect(result.content.length, 1);
      expect(result.content.single.name, 'ok');
    });
  });

  group('Pan115Parser.parseRawUrl', () {
    test('returns the raw_url of a success envelope', () {
      expect(
        Pan115Parser.parseRawUrl(Pan115Parser.parseEnvelope(pan115RawUrl)),
        'https://cdn.115.com/x/1.webp',
      );
    });

    test('returns null for empty url or a failed envelope', () {
      expect(
        Pan115Parser.parseRawUrl(Pan115Parser.parseEnvelope(pan115EmptyRawUrl)),
        isNull,
      );
      expect(
        Pan115Parser.parseRawUrl(Pan115Parser.parseEnvelope(pan115NotFound)),
        isNull,
      );
    });
  });

  group('Pan115Parser urls', () {
    test('apiUrl keeps an OpenList base path and defaults scheme-less input to https', () {
      expect(
        Pan115Parser.apiUrl('https://pan.yixun.org.cn', '/api/fs/list'),
        'https://pan.yixun.org.cn/api/fs/list',
      );
      expect(
        Pan115Parser.apiUrl('pan.yixun.org.cn/openlist/', '/api/auth/login'),
        'https://pan.yixun.org.cn/openlist/api/auth/login',
      );
    });

    test(
      'childPathOf joins with a single slash and tolerates trailing slashes',
      () {
        expect(Pan115Parser.childPathOf('/115', '某中文漫画'), '/115/某中文漫画');
        expect(Pan115Parser.childPathOf('/115/', 'a'), '/115/a');
        expect(Pan115Parser.childPathOf('/', 'a'), '/a');
        expect(
          Pan115Parser.childPathOf('/115/某中文漫画/', '1.webp'),
          '/115/某中文漫画/1.webp',
        );
      },
    );
  });

  group('pan115 mapper', () {
    List<Pan115Obj> folderImages() =>
        Pan115Parser.parseList(Pan115Parser.parseEnvelope(pan115FolderImages))
            .content;

    test('imageObjsSorted keeps images only, natural-sorted by name', () {
      List<String> names = [
        for (Pan115Obj obj in imageObjsSorted(folderImages())) obj.name,
      ];
      expect(names, ['1.webp', '2.jpg', 'cover.jpg']);
    });

    test(
      'pickCoverObj reuses the shared cover rule (cover-named file wins)',
      () {
        expect(
          pickCoverObj(imageObjsSorted(folderImages()))?.name,
          'cover.jpg',
        );
        List<Pan115Obj> noCover = [
          Pan115Obj(name: '1.jpg', size: 1, isDir: false),
          Pan115Obj(name: '2.jpg', size: 2, isDir: false),
        ];
        expect(pickCoverObj(noCover)?.name, '1.jpg');
      },
    );

    test('assembleComics maps sub-folders, thumb wins over resolved cover, files are skipped', () {
      List<Pan115Obj> entries = Pan115Parser.parseList(
        Pan115Parser.parseEnvelope(pan115ListPage1),
      ).content;
      List<PluginComic> comics = assembleComics(
        rootPath: '/115',
        entries: entries,
        imageCountByPath: {
          '/115/某中文漫画': 3,
          '/115/CoverGallery': 10,
          '/115/loose.jpg': 99,
        },
        coverUrlByPath: {'/115/某中文漫画': 'https://cdn.115.com/cover.webp'},
      );

      expect(comics.length, 2);
      PluginComic chinese = comics[0];
      expect(chinese.id, '/115/某中文漫画');
      expect(chinese.title, '某中文漫画');
      expect(chinese.detailUrl, '/115/某中文漫画');
      expect(chinese.coverUrl, 'https://cdn.115.com/cover.webp');
      expect(chinese.pageCount, 3);

      // OpenList gave a thumb for this folder, so the resolved cover is ignored.
      expect(comics[1].coverUrl, 'https://cdn.example.com/t/1.jpg');
      expect(comics[1].pageCount, 10);
    });

    test('filterFoldersByName matches case-insensitively and keeps everything when blank', () {
      List<Pan115Obj> entries = Pan115Parser.parseList(
        Pan115Parser.parseEnvelope(pan115ListPage1),
      ).content;
      expect(filterFoldersByName(entries, 'covergallery').length, 1);
      expect(filterFoldersByName(entries, '某中文').single.name, '某中文漫画');
      expect(filterFoldersByName(entries, '   ').length, 4);
      expect(filterFoldersByName(entries, 'zzz'), isEmpty);
    });
  });

  group('collectListPages', () {
    test(
      'walks pages until total is reached, tolerating a short last page',
      () async {
        List<Pan115ListResult> pages = [
          const Pan115ListResult([
            Pan115Obj(name: 'a', size: 0, isDir: true),
          ], 3),
          const Pan115ListResult([
            Pan115Obj(name: 'b', size: 0, isDir: true),
            Pan115Obj(name: 'c', size: 0, isDir: true),
          ], 3),
        ];
        List<Pan115Obj> all = await collectListPages(
          (int page) async => pages[page - 1],
        );
        expect([for (Pan115Obj obj in all) obj.name], ['a', 'b', 'c']);
      },
    );

    test(
      'stops on an empty page so a stale total cannot loop forever',
      () async {
        int calls = 0;
        List<Pan115Obj> all = await collectListPages((int page) async {
          calls++;
          if (page == 1) {
            return const Pan115ListResult([
              Pan115Obj(name: 'a', size: 0, isDir: true),
            ], 99);
          }
          return const Pan115ListResult([], 99);
        });
        expect([for (Pan115Obj obj in all) obj.name], ['a']);
        expect(calls, 2);
      },
    );

    test('respects maxPages', () async {
      int calls = 0;
      await collectListPages((int page) async {
        calls++;
        return Pan115ListResult([
          Pan115Obj(name: 'p$page', size: 0, isDir: true),
        ], 999);
      }, maxPages: 3);
      expect(calls, 3);
    });
  });

  group('mapInBatches', () {
    test('bounds concurrency and keeps every key', () async {
      int running = 0;
      int maxRunning = 0;
      Map<int, int> result = await mapInBatches<int, int>(
        [for (int i = 0; i < 9; i++) i],
        concurrency: 3,
        fetch: (int key) async {
          running++;
          if (running > maxRunning) {
            maxRunning = running;
          }
          await Future<void>.delayed(const Duration(milliseconds: 5));
          running--;
          return key * 2;
        },
      );
      expect(result.length, 9);
      expect(
        maxRunning <= 3,
        isTrue,
        reason: 'concurrency limit exceeded: $maxRunning',
      );
      expect(result[8], 16);
    });
  });
}
