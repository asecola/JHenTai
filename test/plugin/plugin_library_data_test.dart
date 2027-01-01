import 'package:test/test.dart';

import 'package:jhentai/src/plugin/plugin_library_data.dart';

PluginComicSnapshot snapshot({
  required String pluginId,
  required String comicId,
  String title = 'Title',
  String? coverUrl,
  String? coverPath,
  int? pageCount,
}) {
  return PluginComicSnapshot(
    pluginId: pluginId,
    comicId: comicId,
    title: title,
    coverUrl: coverUrl ?? 'https://example.com/cover.jpg',
    coverPath: coverPath,
    detailUrl: 'https://example.com/comic/$comicId',
    pageCount: pageCount,
  );
}

void main() {
  group('favorites', () {
    test('adds once per pluginId + comicId and refreshes the snapshot', () {
      PluginLibraryData data = PluginLibraryData();
      data.addFavorite(snapshot(pluginId: 'sshs', comicId: '42', title: 'Old'), timestamp: 100);
      data.addFavorite(
        snapshot(pluginId: 'sshs', comicId: '42', title: 'New', pageCount: 20),
        timestamp: 200,
      );

      expect(data.favorites.length, 1);
      expect(data.favorites.single.title, 'New');
      expect(data.favorites.single.pageCount, 20);
      expect(data.isFavorite('sshs', '42'), isTrue);
      expect(data.favorites.single.addedAt, 100);
    });

    test('distinguishes the same comic id across plugins and colons in ids', () {
      PluginLibraryData data = PluginLibraryData();
      data.addFavorite(snapshot(pluginId: 'sshs', comicId: 'a:b', title: 'Web'), timestamp: 1);
      data.addFavorite(snapshot(pluginId: 'webdav', comicId: 'a:b', title: 'Dav'), timestamp: 2);
      data.addFavorite(snapshot(pluginId: 'local', comicId: 'C:\\g\\a', title: 'Local'), timestamp: 3);
      data.addFavorite(snapshot(pluginId: 'local', comicId: 'C:\\g\\a:b', title: 'Local2'), timestamp: 4);

      expect(data.favorites.length, 4);
      expect(data.favorites.map((e) => e.title).toList(), ['Local2', 'Local', 'Dav', 'Web']);
      expect(data.removeFavorite('sshs', 'a:b'), isTrue);
      expect(data.removeFavorite('sshs', 'a:b'), isFalse);
      expect(data.favorites.length, 3);
    });

    test('toggleFavorite adds then removes', () {
      PluginLibraryData data = PluginLibraryData();
      PluginComicSnapshot comic = snapshot(pluginId: 'pan115', comicId: '/115/A');

      expect(data.toggleFavorite(comic), isTrue);
      expect(data.isFavorite('pan115', '/115/A'), isTrue);
      expect(data.toggleFavorite(comic), isFalse);
      expect(data.favorites, isEmpty);
    });
  });

  group('history', () {
    test('records in descending time order and updates without stacking', () {
      PluginLibraryData data = PluginLibraryData();
      PluginComicSnapshot a = snapshot(pluginId: 'sshs', comicId: '1', title: 'A');
      PluginComicSnapshot b = snapshot(pluginId: 'webdav', comicId: 'B', title: 'B');
      PluginComicSnapshot c = snapshot(pluginId: 'pan115', comicId: '/115/C', title: 'C');

      data.recordHistory(a, readPage: 1, timestamp: 1000);
      data.recordHistory(b, readPage: 3, timestamp: 2000);
      data.recordHistory(c, readPage: 5, timestamp: 3000);
      expect(data.history.map((e) => e.comicId).toList(), ['/115/C', 'B', '1']);

      // Re-watching A refreshes its time/page and moves it to the front.
      data.recordHistory(
        snapshot(pluginId: 'sshs', comicId: '1', title: 'A updated'),
        readPage: 12,
        timestamp: 4000,
      );
      expect(data.history.length, 3);
      expect(data.history.first.title, 'A updated');
      expect(data.history.first.readPage, 12);
      expect(data.history.first.visitedAt, 4000);
      expect(data.history.map((e) => e.comicId).toList(), ['1', '/115/C', 'B']);
    });

    test('updates read page without changing visit time and supports clear', () {
      PluginLibraryData data = PluginLibraryData();
      data.recordHistory(snapshot(pluginId: 'sshs', comicId: '7'), readPage: 2, timestamp: 500);

      expect(data.updateHistoryReadPage('sshs', '7', 18), isTrue);
      expect(data.updateHistoryReadPage('sshs', 'missing', 1), isFalse);
      expect(data.history.single.readPage, 18);
      expect(data.history.single.visitedAt, 500);

      expect(data.clearHistory(), isTrue);
      expect(data.history, isEmpty);
      expect(data.clearHistory(), isFalse);
      expect(data.removeHistory('sshs', '7'), isFalse);
    });
  });

  group('custom tags', () {
    test('adds, trims, dedups case-insensitively and removes', () {
      PluginLibraryData data = PluginLibraryData();
      expect(data.addCustomTag('sshs', '1', '  收藏  '), isTrue);
      expect(data.addCustomTag('sshs', '1', '收藏'), isFalse);
      expect(data.addCustomTag('sshs', '1', '  '), isFalse);
      expect(data.addCustomTag('sshs', '1', 'Favorite'), isTrue);
      expect(data.addCustomTag('sshs', '1', 'favorite'), isFalse);
      expect(data.addCustomTag('webdav', '1', '收藏'), isTrue);

      expect(data.customTagsOf('sshs', '1'), ['收藏', 'Favorite']);
      expect(data.hasCustomTag('sshs', '1', ' favorite '), isTrue);
      expect(data.hasCustomTag('sshs', '1', 'nope'), isFalse);
      expect(data.allCustomTags, ['Favorite', '收藏']);

      expect(data.removeCustomTag('sshs', '1', 'FAVORITE'), isTrue);
      expect(data.removeCustomTag('sshs', '1', 'Favorite'), isFalse);
      expect(data.customTagsOf('sshs', '1'), ['收藏']);
      expect(data.removeCustomTag('sshs', '1', '收藏'), isTrue);
      expect(data.customTagsOf('sshs', '1'), isEmpty);
    });

    test('setCustomTags replaces and dedups', () {
      PluginLibraryData data = PluginLibraryData();
      data.setCustomTags('local', '/g/A', ['a', 'A ', '', 'b']);
      expect(data.customTagsOf('local', '/g/A'), ['a', 'b']);
      data.setCustomTags('local', '/g/A', const []);
      expect(data.customTagsOf('local', '/g/A'), isEmpty);
    });
  });

  group('serialization', () {
    test('round trips favorites, history and custom tags', () {
      PluginLibraryData data = PluginLibraryData();
      data.addFavorite(snapshot(pluginId: 'sshs', comicId: '9', title: 'Nine'), timestamp: 11);
      data.recordHistory(snapshot(pluginId: 'pan115', comicId: '/115/X'), readPage: 4, timestamp: 22);
      data.addCustomTag('sshs', '9', '待看');
      data.addCustomTag('pan115', '/115/X', '待看');

      PluginLibraryData restored = PluginLibraryData();
      restored.applyConfigString(data.toConfigString());

      expect(restored.favorites.length, 1);
      expect(restored.favorites.single.comicId, '9');
      expect(restored.history.length, 1);
      expect(restored.history.single.readPage, 4);
      expect(restored.customTagsOf('sshs', '9'), ['待看']);
      expect(restored.hasCustomTag('pan115', '/115/X', '待看'), isTrue);
      expect(restored.allCustomTags, ['待看']);
    });

    test('tolerates malformed config and duplicate history entries', () {
      PluginLibraryData data = PluginLibraryData();
      data.applyConfigString('not json');
      expect(data.favorites, isEmpty);

      data.applyConfigString('{"history":[{"pluginId":"sshs","comicId":"1","detailUrl":"u","visitedAt":10},{"pluginId":"sshs","comicId":"1","detailUrl":"u","visitedAt":20}]}');
      expect(data.history.length, 1);
      expect(data.history.single.visitedAt, 20);
    });

    test('toComic rebuilds a lightweight comic for detail navigation', () {
      PluginComicSnapshot snap = snapshot(
        pluginId: 'local',
        comicId: '/g/A',
        title: 'A',
        coverPath: 'local_gallery/A/1.jpg',
        pageCount: 7,
      );
      expect(snap.toComic().id, '/g/A');
      expect(snap.toComic().coverPath, 'local_gallery/A/1.jpg');
      expect(snap.toComic().pageCount, 7);
    });
  });
}
