import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import '../../plugin_models.dart';

/// Re-exported so consumers of the parser (tests, clients) see the models too.
export '../../plugin_models.dart' show PluginComic, PluginComicDetail, PluginEntry, PluginListResult;

/// Pure-HTML parser for 绅士会所 (hentaiclub.net). Depends only on package:html
/// so it can run and be unit-tested in a plain Dart VM.
///
/// Anchors are chosen defensively against layout changes: comic cards are
/// located by their detail links (`/r1[58]/<id>.html`) instead of container
/// class names; covers are read from lazy-loading img attributes in order
/// `data-original` -> `data-src` -> `src`; the next page link is read from
/// `a[rel=next]`, falling back to `aria-label`/'下一页'/`»` links. Thumbnail
/// urls (`/thumbnail/` or `thumb_` filenames) are distinguished from
/// original image urls so the reader always receives originals.
class SshsListParse {
  final List<PluginComic> comics;
  final String? nextPageUrl;

  const SshsListParse(this.comics, this.nextPageUrl);

  bool get hasNext => nextPageUrl != null;
}

class SshsDetailParse {
  final String title;
  final List<String> imageUrls;
  final List<String> tags;
  final String? nextPageUrl;

  const SshsDetailParse({
    required this.title,
    required this.imageUrls,
    required this.tags,
    this.nextPageUrl,
  });
}

class SshsParser {
  static final RegExp _detailIdRegex = RegExp(r'/r1[58]/(\d+)\.html$');
  static final RegExp _pageCountRegex = RegExp(r'\[(\d+)P\]');

  /// Original images live on the image cdn as `<32-40 hex chars>.webp`, with
  /// optional short prefix path segments. Thumbnail urls additionally carry
  /// a `/thumbnail/` path or a `thumb_` filename prefix. (Observed
  /// filenames on the live site are 32 hex chars, 40 is kept as tolerance.)
  static final RegExp _imageRegex = RegExp(r'^https?://[^/\s]+/(?:[\w.]+/)*[0-9a-f]{32,40}\.webp$');
  static final RegExp _thumbRegex = RegExp(r'thumb_[0-9a-f]{32,40}\.webp');

  static const List<String> _imageAttrs = ['data-original', 'data-src', 'src'];

  // ---------------------------------------------------------------- list

  /// Parse a list/search page. Cards are located by detail links; per-card
  /// info (cover, page count, rating label) is gathered from the anchor's
  /// surrounding containers (up to 4 levels up) so container class changes
  /// don't break parsing.
  static SshsListParse parseList(String html, String baseUrl) {
    dom.Document document = html_parser.parse(html);

    Map<String, _CardData> dataById = {};
    for (dom.Element anchor in document.querySelectorAll('a[href]')) {
      String href = (anchor.attributes['href'] ?? '').trim();
      String? id = extractDetailId(href);
      if (id == null) {
        continue;
      }

      _CardData data = dataById.putIfAbsent(id, () => _cardDataFromAnchor(anchor, href, baseUrl));
      if (data.firstAnchorSeen) {
        _mergeAnchorData(data, anchor, id);
      }
      data.firstAnchorSeen = true;
    }

    List<PluginComic> comics = [
      for (_CardData data in dataById.values)
        PluginComic(
          id: data.id,
          title: data.title ?? data.imageAlt ?? data.id,
          coverUrl: data.coverUrl,
          pageCount: data.pageCount,
          category: data.category,
          detailUrl: data.detailUrl,
        ),
    ];
    return SshsListParse(comics, _nextPageUrl(document, baseUrl));
  }

  static _CardData _cardDataFromAnchor(dom.Element anchor, String href, String baseUrl) {
    String id = extractDetailId(href)!;
    _CardScan scan = _scanCardContainer(anchor, id);

    return _CardData(
      id: id,
      title: _cleanText(anchor.text),
      imageAlt: scan.image?.alt,
      coverUrl: scan.image?.url,
      pageCount: scan.pageCount,
      category: scan.sortLabel ?? SshsParser.categoryFromDetailUrl(href),
      detailUrl: _resolve(href, baseUrl),
    );
  }

  /// A second anchor of the same card (e.g. the rating badge link) may
  /// contain info the first one lacks - fill in missing fields only.
  static void _mergeAnchorData(_CardData data, dom.Element anchor, String id) {
    if ((data.title == null || data.title!.isEmpty) && _cleanText(anchor.text).isNotEmpty) {
      data.title = _cleanText(anchor.text);
    }
    if (data.category == null) {
      _CardScan scan = _scanCardContainer(anchor, id);
      data.category = scan.sortLabel;
    }
  }

  /// Walk up from [anchor] collecting card info (cover, page count, rating
  /// label), but stop as soon as the container would also hold a DIFFERENT
  /// comic's detail link - beyond that point, queried labels and covers
  /// belong to sibling cards, not to this one.
  static _CardScan _scanCardContainer(dom.Element anchor, String id) {
    _CardImage? image;
    int? pageCount;
    String? sortLabel;

    dom.Element? container = anchor;
    for (int depth = 0; depth < 6 && container != null; depth++) {
      if (_containsOtherComic(container, id)) {
        break;
      }
      image ??= _firstCardImage(container);
      pageCount ??= _pageCountFromText(container.text);
      sortLabel ??= _sortLabel(container);
      container = container.parent;
    }

    return _CardScan(image: image, pageCount: pageCount, sortLabel: sortLabel);
  }

  static bool _containsOtherComic(dom.Element container, String id) {
    for (dom.Element anchor in container.querySelectorAll('a[href]')) {
      String? otherId = extractDetailId(anchor.attributes['href'] ?? '');
      if (otherId != null && otherId != id) {
        return true;
      }
    }
    return false;
  }

  static _CardImage? _firstCardImage(dom.Element element) {
    for (dom.Element img in element.querySelectorAll('img')) {
      for (String attr in _imageAttrs) {
        String? value = img.attributes[attr]?.trim();
        if (value == null || value.isEmpty) {
          continue;
        }
        if (_imageRegex.hasMatch(value) || _thumbRegex.hasMatch(value)) {
          return _CardImage(url: value, alt: _cleanText(img.attributes['alt'] ?? ''));
        }
      }
    }
    return null;
  }

  static int? _pageCountFromText(String text) {
    Match? match = _pageCountRegex.firstMatch(text);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static String? _sortLabel(dom.Element container) {
    String? label = container.querySelector('[class*="item-sort"]')?.text.trim();
    return (label == null || label.isEmpty) ? null : label;
  }

  /// Next page url: `a[rel=next]` first, then `aria-label`/'下一页'/'»' links.
  /// Never returns a link pointing into a comic detail page.
  static String? _nextPageUrl(dom.Document document, String baseUrl) {
    for (dom.Element anchor in document.querySelectorAll('a[rel="next"]')) {
      String? href = anchor.attributes['href'];
      if (href != null && href.isNotEmpty) {
        return _resolve(href, baseUrl);
      }
    }

    for (dom.Element anchor in document.querySelectorAll('a[href]')) {
      String label = '${anchor.attributes['aria-label'] ?? ''} ${anchor.text}';
      if (!label.contains('下一页') && !label.contains('»')) {
        continue;
      }
      String href = anchor.attributes['href'] ?? '';
      if (href.isEmpty || extractDetailId(href) != null) {
        continue;
      }
      return _resolve(href, baseUrl);
    }
    return null;
  }

  // -------------------------------------------------------------- detail

  static SshsDetailParse parseDetail(String html, String baseUrl) {
    dom.Document document = html_parser.parse(html);

    String title = _cleanText(document.querySelector('h1')?.text ?? '');

    List<String> imageUrls = [];
    for (dom.Element anchor in document.querySelectorAll('a[href]')) {
      String href = (anchor.attributes['href'] ?? '').trim();
      if (!_isOriginalImageUrl(href)) {
        continue;
      }
      String url = href.startsWith('http') ? href : _resolve(href, baseUrl);
      if (!imageUrls.contains(url)) {
        imageUrls.add(url);
      }
    }

    List<String> tags = [];
    for (dom.Element anchor in document.querySelectorAll('a[href]')) {
      String href = anchor.attributes['href'] ?? '';
      if (!href.contains('/tag/')) {
        continue;
      }
      String tag = _cleanText(anchor.text);
      if (tag.isNotEmpty && !tags.contains(tag)) {
        tags.add(tag);
      }
    }

    return SshsDetailParse(
      title: title,
      imageUrls: imageUrls,
      tags: tags,
      nextPageUrl: _detailNextPageUrl(document, baseUrl),
    );
  }

  /// Detail pages on this site ship all images in one page; if a future
  /// layout paginates them, only follow the next link when it stays on the
  /// same comic (a 'next comic' link must not be mistaken for pagination).
  static String? _detailNextPageUrl(dom.Document document, String baseUrl) {
    String? nextPageUrl = _nextPageUrl(document, baseUrl);
    if (nextPageUrl == null) {
      return null;
    }
    String? currentId = extractDetailId(baseUrl);
    String? nextId = extractDetailId(nextPageUrl);
    return currentId != null && currentId == nextId ? nextPageUrl : null;
  }

  static bool _isOriginalImageUrl(String url) {
    return _imageRegex.hasMatch(url) && !url.contains('/thumbnail/') && !_thumbRegex.hasMatch(url);
  }

  // ------------------------------------------------------------- helpers

  /// Extract the comic id from a detail url or path like `/r15/123.html`.
  static String? extractDetailId(String urlOrPath) {
    String path = Uri.tryParse(urlOrPath)?.path ?? urlOrPath;
    return _detailIdRegex.firstMatch(path)?.group(1);
  }

  /// Map a detail url/path to its rating label, e.g. `/r15/...` -> 'R-15'.
  static String? categoryFromDetailUrl(String urlOrPath) {
    String path = Uri.tryParse(urlOrPath)?.path ?? urlOrPath;
    if (path.startsWith('/r15')) {
      return 'R-15';
    }
    if (path.startsWith('/r18')) {
      return 'R-18';
    }
    return null;
  }

  static String _resolve(String href, String baseUrl) {
    Uri base = Uri.parse(baseUrl);
    return base.resolve(href).toString();
  }

  static String _cleanText(String? text) {
    return text?.trim() ?? '';
  }
}

class _CardImage {
  final String url;
  final String alt;

  const _CardImage({required this.url, required this.alt});
}

class _CardScan {
  final _CardImage? image;
  final int? pageCount;
  final String? sortLabel;

  const _CardScan({this.image, this.pageCount, this.sortLabel});
}

class _CardData {
  final String id;
  String? title;
  String? imageAlt;
  String? coverUrl;
  int? pageCount;
  String? category;
  final String detailUrl;

  /// Whether more anchors of this card have been seen (used by merging).
  bool firstAnchorSeen = false;

  _CardData({
    required this.id,
    this.title,
    this.imageAlt,
    this.coverUrl,
    this.pageCount,
    this.category,
    required this.detailUrl,
  });
}
