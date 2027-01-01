import 'dart:convert';

import 'plugin_models.dart';

/// Pure-Dart persistence model shared by all site plugins: favorites, watch
/// history and user-defined custom tags. No Flutter/IO dependency so the
/// serialization and dedup rules can be unit tested directly.
///
/// Identity is the pair (pluginId, comicId), encoded with jsonEncode so that
/// colons in local gallery paths or web urls can never collide.
class PluginLibraryData {
  final Map<String, PluginComicSnapshot> _favorites = {};
  final List<PluginHistoryEntry> _history = [];
  final Map<String, List<String>> _customTags = {};

  static String keyOf(String pluginId, String comicId) =>
      jsonEncode([pluginId, comicId]);

  /// Favorites, newest first.
  List<PluginComicSnapshot> get favorites {
    List<PluginComicSnapshot> list = _favorites.values.toList();
    list.sort((a, b) => b.addedAt.compareTo(a.addedAt));
    return list;
  }

  /// History, newest first; insertion order is kept when timestamps tie.
  List<PluginHistoryEntry> get history => List.unmodifiable(_history);

  /// All distinct custom tags, natural-sorted.
  List<String> get allCustomTags {
    Set<String> tags = {};
    for (List<String> list in _customTags.values) {
      tags.addAll(list);
    }
    List<String> result = tags.toList()..sort();
    return result;
  }

  bool isFavorite(String pluginId, String comicId) =>
      _favorites.containsKey(keyOf(pluginId, comicId));

  /// Add or refresh the stored snapshot of a favorite. Repeated calls keep a
  /// single entry, refreshing its cover/title and the time it was favorited.
  void addFavorite(PluginComicSnapshot comic, {int? timestamp}) {
    String key = keyOf(comic.pluginId, comic.comicId);
    int now = timestamp ?? DateTime.now().millisecondsSinceEpoch;
    int addedAt = _favorites[key]?.addedAt ?? now;
    _favorites[key] = PluginComicSnapshot(
      pluginId: comic.pluginId,
      comicId: comic.comicId,
      title: comic.title,
      coverUrl: comic.coverUrl,
      coverPath: comic.coverPath,
      detailUrl: comic.detailUrl,
      pageCount: comic.pageCount,
      addedAt: addedAt,
    );
  }

  bool removeFavorite(String pluginId, String comicId) =>
      _favorites.remove(keyOf(pluginId, comicId)) != null;

  /// Returns the favorite state after toggling.
  bool toggleFavorite(PluginComicSnapshot comic) {
    if (isFavorite(comic.pluginId, comic.comicId)) {
      removeFavorite(comic.pluginId, comic.comicId);
      return false;
    }
    addFavorite(comic);
    return true;
  }

  /// Record a reading session. The same comic is never stacked twice: its
  /// existing entry is refreshed (cover, title, time, page) and moved to the
  /// front so history is always ordered by most recent visit.
  void recordHistory(
    PluginComicSnapshot comic, {
    int? readPage,
    int? timestamp,
  }) {
    String key = keyOf(comic.pluginId, comic.comicId);
    _history.removeWhere((entry) => entry.key == key);
    _history.insert(
      0,
      PluginHistoryEntry(
        pluginId: comic.pluginId,
        comicId: comic.comicId,
        title: comic.title,
        coverUrl: comic.coverUrl,
        coverPath: comic.coverPath,
        detailUrl: comic.detailUrl,
        pageCount: comic.pageCount,
        visitedAt: timestamp ?? DateTime.now().millisecondsSinceEpoch,
        readPage: readPage,
      ),
    );
  }

  /// Update the page reached in an already-recorded history entry without
  /// changing its visit time.
  bool updateHistoryReadPage(String pluginId, String comicId, int readPage) {
    String key = keyOf(pluginId, comicId);
    for (int i = 0; i < _history.length; i++) {
      if (_history[i].key == key) {
        _history[i] = _history[i].copyWith(readPage: readPage);
        return true;
      }
    }
    return false;
  }

  bool removeHistory(String pluginId, String comicId) {
    String key = keyOf(pluginId, comicId);
    int before = _history.length;
    _history.removeWhere((entry) => entry.key == key);
    return _history.length != before;
  }

  bool clearHistory() {
    bool hadEntries = _history.isNotEmpty;
    _history.clear();
    return hadEntries;
  }

  List<String> customTagsOf(String pluginId, String comicId) =>
      List.unmodifiable(_customTags[keyOf(pluginId, comicId)] ?? const []);

  bool hasCustomTag(String pluginId, String comicId, String tag) {
    String normalized = tag.trim().toLowerCase();
    if (normalized.isEmpty) {
      return false;
    }
    return customTagsOf(pluginId, comicId)
        .any((t) => t.toLowerCase() == normalized);
  }

  /// Add one custom tag. Blank tags and case-insensitive duplicates are
  /// ignored. Returns true when a tag was actually added.
  bool addCustomTag(String pluginId, String comicId, String tag) {
    String trimmed = tag.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    List<String> tags = List.of(_customTags[keyOf(pluginId, comicId)] ?? const []);
    if (tags.any((t) => t.toLowerCase() == trimmed.toLowerCase())) {
      return false;
    }
    tags.add(trimmed);
    _customTags[keyOf(pluginId, comicId)] = tags;
    return true;
  }

  /// Remove one custom tag (case-insensitive). Returns true when removed.
  bool removeCustomTag(String pluginId, String comicId, String tag) {
    String key = keyOf(pluginId, comicId);
    List<String>? tags = _customTags[key];
    if (tags == null) {
      return false;
    }
    String normalized = tag.trim().toLowerCase();
    List<String> remaining =
        tags.where((t) => t.toLowerCase() != normalized).toList();
    if (remaining.length == tags.length) {
      return false;
    }
    if (remaining.isEmpty) {
      _customTags.remove(key);
    } else {
      _customTags[key] = remaining;
    }
    return true;
  }

  /// Replace the full custom-tag list of a comic, keeping the first
  /// occurrence of each distinct tag.
  void setCustomTags(String pluginId, String comicId, Iterable<String> tags) =>
      setCustomTagsFromKey(keyOf(pluginId, comicId), tags);

  Map<String, dynamic> toJson() {
    return {
      'favorites': [for (PluginComicSnapshot item in favorites) item.toJson()],
      'history': [for (PluginHistoryEntry item in _history) item.toJson()],
      'customTags': _customTags,
    };
  }

  String toConfigString() => jsonEncode(toJson());

  void applyJson(dynamic json) {
    _favorites.clear();
    _history.clear();
    _customTags.clear();
    if (json is! Map) {
      return;
    }
    if (json['favorites'] is List) {
      for (dynamic item in json['favorites']) {
        if (item is Map) {
          PluginComicSnapshot? snapshot = PluginComicSnapshot.tryFromJson(item);
          if (snapshot != null) {
            _favorites[keyOf(snapshot.pluginId, snapshot.comicId)] = snapshot;
          }
        }
      }
    }
    if (json['history'] is List) {
      List<PluginHistoryEntry> entries = [];
      for (dynamic item in json['history']) {
        if (item is Map) {
          PluginHistoryEntry? entry = PluginHistoryEntry.tryFromJson(item);
          if (entry != null) {
            entries.add(entry);
          }
        }
      }
      // Sort first so duplicate keys keep the most recent visit, then dedup.
      entries.sort((a, b) => b.visitedAt.compareTo(a.visitedAt));
      for (PluginHistoryEntry entry in entries) {
        if (!_history.any((e) => e.key == entry.key)) {
          _history.add(entry);
        }
      }
    }
    if (json['customTags'] is Map) {
      (json['customTags'] as Map).forEach((dynamic key, dynamic value) {
        if (key is String && value is List) {
          setCustomTagsFromKey(key, value.whereType<String>());
        }
      });
    }
  }

  /// Restore custom tags from a persisted composite key without re-encoding
  /// the (pluginId, comicId) pair.
  void setCustomTagsFromKey(String key, Iterable<String> tags) {
    List<String> normalized = [];
    for (String tag in tags) {
      String trimmed = tag.trim();
      if (trimmed.isEmpty ||
          normalized.any((t) => t.toLowerCase() == trimmed.toLowerCase())) {
        continue;
      }
      normalized.add(trimmed);
    }
    if (normalized.isEmpty) {
      _customTags.remove(key);
    } else {
      _customTags[key] = normalized;
    }
  }

  void applyConfigString(String configString) {
    try {
      applyJson(jsonDecode(configString));
    } on FormatException {
      applyJson(null);
    }
  }
}

/// Minimal snapshot of a plugin comic, enough to rebuild a [PluginComic] and
/// open its detail page without hitting the site again.
class PluginComicSnapshot {
  final String pluginId;
  final String comicId;
  final String title;
  final String? coverUrl;
  final String? coverPath;
  final String detailUrl;
  final int? pageCount;
  final int addedAt;

  const PluginComicSnapshot({
    required this.pluginId,
    required this.comicId,
    required this.title,
    this.coverUrl,
    this.coverPath,
    required this.detailUrl,
    this.pageCount,
    this.addedAt = 0,
  });

  factory PluginComicSnapshot.fromComic(
    String pluginId,
    PluginComic comic, {
    int? addedAt,
  }) {
    return PluginComicSnapshot(
      pluginId: pluginId,
      comicId: comic.id,
      title: comic.title,
      coverUrl: comic.coverUrl,
      coverPath: comic.coverPath,
      detailUrl: comic.detailUrl,
      pageCount: comic.pageCount,
      addedAt: addedAt ?? 0,
    );
  }

  /// Rebuild a lightweight [PluginComic] for opening the detail page.
  PluginComic toComic() => PluginComic(
        id: comicId,
        title: title,
        coverUrl: coverUrl,
        coverPath: coverPath,
        pageCount: pageCount,
        detailUrl: detailUrl,
      );

  String get key => PluginLibraryData.keyOf(pluginId, comicId);

  Map<String, dynamic> toJson() {
    return {
      'pluginId': pluginId,
      'comicId': comicId,
      'title': title,
      if (coverUrl != null) 'coverUrl': coverUrl,
      if (coverPath != null) 'coverPath': coverPath,
      'detailUrl': detailUrl,
      if (pageCount != null) 'pageCount': pageCount,
      'addedAt': addedAt,
    };
  }

  static PluginComicSnapshot? tryFromJson(Map json) {
    String? pluginId = _stringOf(json['pluginId']);
    String? comicId = _stringOf(json['comicId']);
    String? detailUrl = _stringOf(json['detailUrl']);
    if (pluginId == null || comicId == null || detailUrl == null) {
      return null;
    }
    return PluginComicSnapshot(
      pluginId: pluginId,
      comicId: comicId,
      title: _stringOf(json['title']) ?? comicId,
      coverUrl: _stringOf(json['coverUrl']),
      coverPath: _stringOf(json['coverPath']),
      detailUrl: detailUrl,
      pageCount: _intOf(json['pageCount']),
      addedAt: _intOf(json['addedAt']) ?? 0,
    );
  }

  static String? _stringOf(dynamic value) =>
      value is String && value.isNotEmpty ? value : null;

  static int? _intOf(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    if (value is String) {
      return int.tryParse(value);
    }
    return null;
  }
}

class PluginHistoryEntry extends PluginComicSnapshot {
  final int visitedAt;
  final int? readPage;

  const PluginHistoryEntry({
    required super.pluginId,
    required super.comicId,
    required super.title,
    super.coverUrl,
    super.coverPath,
    required super.detailUrl,
    super.pageCount,
    super.addedAt = 0,
    required this.visitedAt,
    this.readPage,
  });

  @override
  Map<String, dynamic> toJson() {
    return {
      ...super.toJson(),
      'visitedAt': visitedAt,
      if (readPage != null) 'readPage': readPage,
    };
  }

  static PluginHistoryEntry? tryFromJson(Map json) {
    PluginComicSnapshot? snapshot = PluginComicSnapshot.tryFromJson(json);
    if (snapshot == null) {
      return null;
    }
    return PluginHistoryEntry(
      pluginId: snapshot.pluginId,
      comicId: snapshot.comicId,
      title: snapshot.title,
      coverUrl: snapshot.coverUrl,
      coverPath: snapshot.coverPath,
      detailUrl: snapshot.detailUrl,
      pageCount: snapshot.pageCount,
      addedAt: snapshot.addedAt,
      visitedAt: PluginComicSnapshot._intOf(json['visitedAt']) ?? 0,
      readPage: PluginComicSnapshot._intOf(json['readPage']),
    );
  }

  PluginHistoryEntry copyWith({int? readPage}) => PluginHistoryEntry(
        pluginId: pluginId,
        comicId: comicId,
        title: title,
        coverUrl: coverUrl,
        coverPath: coverPath,
        detailUrl: detailUrl,
        pageCount: pageCount,
        addedAt: addedAt,
        visitedAt: visitedAt,
        readPage: readPage ?? this.readPage,
      );
}
