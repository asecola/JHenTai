import 'dart:convert';

import 'package:test/test.dart';

import 'package:jhentai/src/plugin/sites/webdav/webdav_parser.dart';

import 'webdav_fixtures.dart';

void main() {
  group('WebDavParser.parseMultistatus', () {
    test('parses collections with displayname and drops the requested dir by href', () {
      WebDavPropfindParse parse = WebDavParser.parseMultistatus(webdavRootListing);
      expect(parse.resources.length, 3);

      List<WebDavResource> collections = WebDavParser.childCollections(parse, '/dav/comics/');
      expect(collections.length, 2);
      expect(WebDavParser.displayNameOf(collections[0]), 'A Comic');
      // No displayname: falls back to the decoded href basename.
      expect(WebDavParser.displayNameOf(collections[1]), '中文名');
    });

    test('is namespace agnostic (d: prefix) and reads content types', () {
      WebDavPropfindParse parse = WebDavParser.parseMultistatus(webdavMultiCoverListing);
      List<WebDavResource> images = WebDavParser.imageFiles(parse);
      expect(images.length, 2);
      // Natural sort: 'Cover.png' sorts before 'xxx_cover.webp'.
      expect(WebDavParser.fileNameOf(images[0]), 'Cover.png');
      expect(images[0].contentType, 'image/png');
      expect(WebDavParser.fileNameOf(images[1]), 'xxx_cover.webp');
    });

    test('extracts image files natural-sorted and skips non-images/nested dirs', () {
      WebDavPropfindParse parse = WebDavParser.parseMultistatus(webdavFolderListing);
      List<WebDavResource> images = WebDavParser.imageFiles(parse);
      expect(images.length, 3);
      expect(WebDavParser.fileNameOf(images[0]), '1.jpg');
      expect(WebDavParser.fileNameOf(images[1]), '2.webp');
      expect(WebDavParser.fileNameOf(images[2]), 'cover.jpg');
    });
  });

  group('WebDavParser urls', () {
    test('propfindUrl joins server and root path, defaulting scheme-less input to https', () {
      expect(WebDavParser.propfindUrl('https://nas.example.com', 'comics'),
          'https://nas.example.com/comics/');
      expect(WebDavParser.propfindUrl('nas.example.com/dav/', '/a/b/'),
          'https://nas.example.com/dav/a/b/');
    });

    test('resolveHref handles absolute paths and encoded segments', () {
      expect(WebDavParser.resolveHref('https://h/dav/comics/A%20Comic/', '1.jpg'),
          'https://h/dav/comics/A%20Comic/1.jpg');
      expect(WebDavParser.resolveHref('https://h/dav/', '/dav/x.png'), 'https://h/dav/x.png');
    });

    // Image credentials travel in the Authorization header, not the url (see
    // plugin_image_headers.dart), so url building here is credential-free.
    test('resolveHref leaves encoded names untouched for header-authenticated loads', () {
      String url = WebDavParser.resolveHref('https://h/dav/', '%E4%B8%AD%E6%96%87%20cover.jpg');
      expect(url, 'https://h/dav/%E4%B8%AD%E6%96%87%20cover.jpg');
      expect(Uri.parse(url).userInfo, isEmpty);
    });

    test('basicAuthHeader matches base64(user:secret), special characters included', () {
      expect(WebDavParser.basicAuthHeader('user', 'pass'), 'Basic dXNlcjpwYXNz');
      // A ':' inside the password must survive verbatim in the Basic value.
      expect(base64Decode(WebDavParser.basicAuthHeader('us er', 'p@ss:w/rd?').substring(6)),
          utf8.encode('us er:p@ss:w/rd?'));
    });
  });
}
