/// Synthetic OpenList API fixtures for the pan115 parser/assembly tests.
///
/// They mirror the envelope shape of OpenList v4:
/// `{"code":200,"message":"success","data":{...}}`, with `content[]` entries
/// carrying name/size/is_dir/thumb/modified. The fixtures deliberately include
/// a Chinese folder name, entries whose thumb is empty, mixed is_dir values and
/// one non-object item, so the tests cover what the plugin really consumes.

const String pan115LoginOk =
    '{"code":200,"message":"success","data":{"token":"tok-abc"}}';

const String pan115LoginDenied =
    '{"code":401,"message":"invalid username or password","data":null}';

/// Root page 1: total 5 > 4 returned, so the caller must ask for page 2.
const String pan115ListPage1 = '''
{
  "code": 200,
  "message": "success",
  "data": {
    "content": [
      {"name": "某中文漫画", "size": 0, "is_dir": true, "thumb": "", "modified": "2026-12-01T10:00:00Z"},
      {"name": "CoverGallery", "size": 0, "is_dir": true, "thumb": "https://cdn.example.com/t/1.jpg", "modified": "2026-12-02T10:00:00Z"},
      {"name": "loose.jpg", "size": 7, "is_dir": false, "thumb": "", "modified": "2026-12-03T10:00:00Z"},
      {"name": "README.txt", "size": 12, "is_dir": false, "thumb": "", "modified": "2026-12-04T10:00:00Z"}
    ],
    "total": 5
  }
}
''';

/// Root page 2: the last folder, which makes total == returned entries.
const String pan115ListPage2 = '''
{"code":200,"message":"success","data":{
  "content": [
    {"name": "第二本", "size": 0, "is_dir": true, "thumb": "", "modified": "2026-12-05T10:00:00Z"}
  ],
  "total": 5
}}
''';

/// Folder whose images are listed for detail/cover resolution.
const String pan115FolderImages = '''
{"code":200,"message":"success","data":{
  "content": [
    {"name": "2.jpg", "size": 20, "is_dir": false, "thumb": "", "modified": "2026-12-01T10:00:00Z"},
    {"name": "cover.jpg", "size": 30, "is_dir": false, "thumb": "", "modified": "2026-12-01T10:00:00Z"},
    {"name": "1.webp", "size": 10, "is_dir": false, "thumb": "", "modified": "2026-12-01T10:00:00Z"},
    {"name": "notes.txt", "size": 5, "is_dir": false, "thumb": "", "modified": "2026-12-01T10:00:00Z"},
    {"name": "sub", "size": 0, "is_dir": true, "thumb": "", "modified": "2026-12-01T10:00:00Z"}
  ],
  "total": 5
}}
''';

/// Only structurally valid entries survive; the rest are skipped, not fatal.
const String pan115ListMalformed = '''
{"code":200,"message":"success","data":{
  "content": [
    {"name": "ok", "size": 1, "is_dir": true, "thumb": "", "modified": "2026-12-01T10:00:00Z"},
    "junk",
    42,
    null
  ],
  "total": 4
}}
''';

const String pan115RawUrl =
    '{"code":200,"message":"success","data":{"raw_url":"https://cdn.115.com/x/1.webp","name":"1.webp"}}';

const String pan115EmptyRawUrl =
    '{"code":200,"message":"success","data":{"raw_url":"","name":"1.webp"}}';

const String pan115NotFound =
    '{"code":404,"message":"object not found","data":null}';

/// Not JSON at all, e.g. a gateway/proxy error page.
const String pan115BrokenBody = '<html><body>502 Bad Gateway</body></html>';
