import 'dart:convert';

/// Pure OpenList API helpers for the 115 (pan115) plugin: response-envelope
/// decoding, directory-entry models and url/path building. No Flutter, no
/// network - unit-testable in a plain Dart VM with synthetic fixtures (see
/// test/plugin/pan115_parser_test.dart).

/// One entry of an OpenList `/api/fs/list` response (`data.content[]`).
class Pan115Obj {
  final String name;
  final int size;

  /// `is_dir` of the OpenList object.
  final bool isDir;

  /// `thumb` of the OpenList object; empty/null when the storage provides no
  /// thumbnail (115 folders usually have none).
  final String? thumb;

  final String? modified;

  const Pan115Obj({
    required this.name,
    required this.size,
    required this.isDir,
    this.thumb,
    this.modified,
  });

  /// A usable thumbnail url, i.e. present and not blank.
  bool get hasThumb => thumb != null && thumb!.trim().isNotEmpty;
}

/// Decoded OpenList envelope: `{"code":200,"message":"success","data":...}`.
/// Errors travel the same shape with a non-200 code, so parsing and API-level
/// failures are handled in one place.
class Pan115Envelope {
  final int code;
  final String message;
  final dynamic data;

  const Pan115Envelope({
    required this.code,
    required this.message,
    required this.data,
  });

  bool get isSuccess => code == 200;
}

/// `/api/fs/list` payload: the requested page's entries plus the server's
/// total entry count. [hasMore] therefore means 'entries still outstanding'
/// and is used only to decide whether the *caller* should ask for the next
/// page; the walkers in `pan115_mapper.dart` additionally stop on an empty
/// page so a short/blank last page cannot loop.
class Pan115ListResult {
  final List<Pan115Obj> content;
  final int total;

  const Pan115ListResult(this.content, this.total);

  bool get hasMore => content.isNotEmpty && content.length < total;
}

class Pan115Parser {
  Pan115Parser._();

  /// Decode any OpenList JSON body into an envelope. Throws [FormatException]
  /// on malformed JSON or a non-object root so callers can tell a broken
  /// proxy/page apart from an API-level error carried by [Pan115Envelope.code].
  static Pan115Envelope parseEnvelope(String body) {
    dynamic decoded = jsonDecode(body);
    if (decoded is! Map) {
      throw const FormatException('OpenList response is not a JSON object');
    }
    return Pan115Envelope(
      code: decoded['code'] is int ? decoded['code'] as int : -1,
      message: decoded['message']?.toString() ?? '',
      data: decoded['data'],
    );
  }

  /// Token of a successful `/api/auth/login` envelope, null otherwise.
  static String? loginToken(Pan115Envelope envelope) {
    if (!envelope.isSuccess) {
      return null;
    }
    dynamic data = envelope.data;
    if (data is Map && data['token'] is String) {
      String token = data['token'] as String;
      return token.isEmpty ? null : token;
    }
    return null;
  }

  /// Entries and total count of an `/api/fs/list` envelope. Unknown item
  /// shapes are skipped instead of failing the whole listing.
  static Pan115ListResult parseList(Pan115Envelope envelope) {
    List<Pan115Obj> content = const [];
    int total = 0;
    dynamic data = envelope.data;
    if (data is Map) {
      dynamic rawContent = data['content'];
      if (rawContent is List) {
        content = [
          for (dynamic item in rawContent)
            if (item is Map) _objFrom(item),
        ];
      }
      dynamic rawTotal = data['total'];
      if (rawTotal is int) {
        total = rawTotal;
      }
    }
    return Pan115ListResult(content, total);
  }

  /// `data.raw_url` of a successful `/api/fs/get` envelope (the 115 CDN
  /// direct link), null when absent.
  static String? parseRawUrl(Pan115Envelope envelope) {
    if (!envelope.isSuccess) {
      return null;
    }
    dynamic data = envelope.data;
    if (data is Map && data['raw_url'] is String) {
      String url = (data['raw_url'] as String).trim();
      return url.isEmpty ? null : url;
    }
    return null;
  }

  static Pan115Obj _objFrom(Map map) {
    return Pan115Obj(
      name: map['name']?.toString() ?? '',
      size: map['size'] is int ? map['size'] as int : 0,
      isDir: map['is_dir'] == true,
      thumb: map['thumb']?.toString(),
      modified: map['modified']?.toString(),
    );
  }

  /// Absolute API url under [server]. Keeps a possible OpenList base path
  /// (`url.path`) and defaults a scheme-less server to https.
  static String apiUrl(String server, String apiPath) {
    String normalized = server.trim();
    if (!normalized.startsWith('http://') &&
        !normalized.startsWith('https://')) {
      normalized = 'https://' + normalized;
    }
    Uri uri = Uri.parse(normalized);
    String basePath = uri.path;
    while (basePath.endsWith('/')) {
      basePath = basePath.substring(0, basePath.length - 1);
    }
    String path = apiPath.startsWith('/') ? apiPath : '/' + apiPath;
    return uri.replace(path: basePath + path).toString();
  }

  /// Child path of a listing entry: [parent] + '/' + [name]. OpenList paths
  /// always use '/', so this is platform independent.
  static String childPathOf(String parent, String name) {
    String trimmed = parent;
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed.isEmpty ? '/' + name : trimmed + '/' + name;
  }
}
