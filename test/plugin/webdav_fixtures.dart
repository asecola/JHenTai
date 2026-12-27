/// Synthetic PROPFIND fixtures for the WebDAV parser/assembly tests.
///
/// They mirror what nginx-mod-dav / Apache mod_dav send: a multistatus body
/// with D: (or unprefixed) DAV namespaces, percent-encoded hrefs, optional
/// displayname and getcontenttype, and <resourcetype><collection/>.

/// Root listing: the requested collection itself plus two sub-folders.
const String webdavRootListing = '''
<?xml version="1.0" encoding="utf-8"?>
<D:multistatus xmlns:D="DAV:">
  <D:response>
    <D:href>/dav/comics/</D:href>
    <D:propstat><D:prop>
      <D:displayname>comics</D:displayname>
      <D:resourcetype><D:collection/></D:resourcetype>
    </D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/comics/A%20Comic/</D:href>
    <D:propstat><D:prop>
      <D:displayname>A Comic</D:displayname>
      <D:resourcetype><D:collection/></D:resourcetype>
    </D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/comics/%E4%B8%AD%E6%96%87%E5%90%8D/</D:href>
    <D:propstat><D:prop>
      <D:resourcetype><D:collection/></D:resourcetype>
    </D:prop></D:propstat>
  </D:response>
</D:multistatus>
''';

/// Listing of one folder: 1.jpg, 2.jpg, cover.jpg (natural order would put
/// it last), plus a non-image file and a nested directory.
const String webdavFolderListing = '''
<?xml version="1.0" encoding="utf-8"?>
<D:multistatus xmlns:D="DAV:">
  <D:response>
    <D:href>/dav/comics/A%20Comic/</D:href>
    <D:propstat><D:prop>
      <D:resourcetype><D:collection/></D:resourcetype>
    </D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/comics/A%20Comic/cover.jpg</D:href>
    <D:propstat><D:prop>
      <D:getcontenttype>image/jpeg</D:getcontenttype>
    </D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/comics/A%20Comic/1.jpg</D:href>
    <D:propstat><D:prop>
      <D:getcontenttype>image/jpeg</D:getcontenttype>
    </D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/comics/A%20Comic/2.webp</D:href>
    <D:propstat><D:prop>
      <D:getcontenttype>image/webp</D:getcontenttype>
    </D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/comics/A%20Comic/notes.txt</D:href>
    <D:propstat><D:prop>
      <D:getcontenttype>text/plain</D:getcontenttype>
    </D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/comics/A%20Comic/sub/</D:href>
    <D:propstat><D:prop>
      <D:resourcetype><D:collection/></D:resourcetype>
    </D:prop></D:propstat>
  </D:response>
</D:multistatus>
''';

/// Folder whose names carry a mix of cases: Cover.png sorts before
/// xxx_cover.webp in natural order, so Cover.png must win.
const String webdavMultiCoverListing = '''
<?xml version="1.0" encoding="utf-8"?>
<d:multistatus xmlns:d="DAV:">
  <d:response><d:href>/dav/C/</d:href><d:propstat><d:prop>
    <d:resourcetype><d:collection/></d:resourcetype>
  </d:prop></d:propstat></d:response>
  <d:response><d:href>/dav/C/xxx_cover.webp</d:href><d:propstat><d:prop>
    <d:getcontenttype>image/webp</d:getcontenttype>
  </d:prop></d:propstat></d:response>
  <d:response><d:href>/dav/C/Cover.png</d:href><d:propstat><d:prop>
    <d:getcontenttype>image/png</d:getcontenttype>
  </d:prop></d:propstat></d:response>
</d:multistatus>
''';
