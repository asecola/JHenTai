import 'dart:convert';

import 'package:jhentai/src/utils/file_util.dart';
import 'package:xml/xml.dart';

/// Pure WebDAV protocol helpers: PROPFIND multistatus parsing (namespace
/// agnostic - D:, d: and unprefixed servers all work) and url building.
/// No Flutter, no network - unit-testable in a plain Dart VM with synthetic
/// fixtures. See test/plugin/webdav_parser_test.dart.

/// One <response> element of a multistatus body.
class WebDavResource {
  /// Href as returned by the server (usually percent-encoded), either an
  /// absolute path ('/dav/foo/') or a full url.
  final String href;

  /// <displayname> when the server sends one, null otherwise.
  final String? displayName;

  /// <getcontenttype> when present, e.g. 'image/jpeg'.
  final String? contentType;

  /// Whether <resourcetype> contains a <collection>.
  final bool isCollection;

  const WebDavResource({
    required this.href,
    this.displayName,
    this.contentType,
    this.isCollection = false,
  });
}

class WebDavPropfindParse {
  final List<WebDavResource> resources;

  const WebDavPropfindParse(this.resources);
}

class WebDavParser {
  /// Parse a PROPFIND (Depth:1) multistatus response body.
  static WebDavPropfindParse parseMultistatus(String body) {
    XmlDocument document = XmlDocument.parse(body);
    List<WebDavResource> resources = [];
    for (XmlNode node in document.descendants) {
      if (node is! XmlElement || node.localName != 'response') {
        continue;
      }
      XmlElement? href = _property(node, 'href');
      if (href == null) {
        continue;
      }
      XmlElement? resourceType = _property(node, 'resourcetype');
      XmlElement? contentType = _property(node, 'getcontenttype');
      XmlElement? displayName = _property(node, 'displayname');
      bool isCollection = false;
      if (resourceType != null) {
        for (XmlNode child in resourceType.descendants) {
          if (child is XmlElement && child.localName == 'collection') {
            isCollection = true;
            break;
          }
        }
      }
      resources.add(WebDavResource(
        href: href.innerText.trim(),
        displayName: displayName == null ? null : displayName.innerText.trim(),
        contentType: contentType == null ? null : contentType.innerText.trim(),
        isCollection: isCollection,
      ));
    }
    return WebDavPropfindParse(resources);
  }

  /// Child collections of the requested directory, excluding the directory
  /// itself, natural-sorted by display name. [requestPath] is the decoded
  /// path of the PROPFIND target (e.g. '/dav/').
  static List<WebDavResource> childCollections(WebDavPropfindParse parse, String requestPath) {
    String self = _normalizePath(requestPath);
    List<WebDavResource> collections = [];
    for (WebDavResource resource in parse.resources) {
      String path = _normalizePath(resource.href);
      if (resource.isCollection && path.isNotEmpty && path != self) {
        collections.add(resource);
      }
    }
    collections.sort((a, b) => FileUtil.naturalCompare(displayNameOf(a), displayNameOf(b)));
    return collections;
  }

  /// Image files of the parsed response, natural-sorted. A resource counts
  /// as image when its content type is image/* or, when the server doesn't
  /// send content types, its href has an image extension.
  static List<WebDavResource> imageFiles(WebDavPropfindParse parse) {
    List<WebDavResource> images = [];
    for (WebDavResource resource in parse.resources) {
      if (resource.isCollection) {
        continue;
      }
      bool isImage = (resource.contentType?.startsWith('image/') ?? false) || isImagePath(resource.href);
      if (isImage) {
        images.add(resource);
      }
    }
    images.sort((a, b) => FileUtil.naturalCompare(displayNameOf(a), displayNameOf(b)));
    return images;
  }

  /// Whether [hrefOrName] looks like an image file by extension, matching
  /// FileUtil.isImageExtension used for local galleries.
  static bool isImagePath(String hrefOrName) {
    return FileUtil.isImageExtension(decodedPathOf(hrefOrName));
  }

  /// Best display name of [resource]: the server's displayname or the
  /// decoded basename of the href.
  static String displayNameOf(WebDavResource resource) {
    String? name = resource.displayName;
    if (name != null && name.isNotEmpty) {
      return name;
    }
    String path = decodedPathOf(resource.href);
    List<String> segments = path.split('/').where((String s) => s.isNotEmpty).toList();
    return segments.isEmpty ? path : segments.last;
  }

  /// Base name of the resource's own href, percent-decoded. Unlike
  /// [displayNameOf] this never uses <displayname>, so cover selection and
  /// url building stay tied to the actual file name.
  static String fileNameOf(WebDavResource resource) {
    String path = decodedPathOf(resource.href);
    List<String> segments = path.split('/').where((String s) => s.isNotEmpty).toList();
    return segments.isEmpty ? path : segments.last;
  }

  /// Percent-decode [href], falling back to the raw value on malformed
  /// escapes (some servers send raw non-ASCII hrefs).
  static String decodedPathOf(String href) {
    try {
      return Uri.decodeFull(href);
    } on FormatException {
      return href;
    }
  }

  /// PROPFIND target url from the configured server url and root path:
  /// 'https://host' + '/dav' -> 'https://host/dav/'. A scheme-less server
  /// url defaults to https.
  static String propfindUrl(String serverUrl, String rootPath) {
    String server = serverUrl.trim();
    if (!server.startsWith('http://') && !server.startsWith('https://')) {
      server = 'https://' + server;
    }
    Uri uri = Uri.parse(server);
    String root = rootPath.trim();
    while (root.startsWith('/')) {
      root = root.substring(1);
    }
    while (root.endsWith('/')) {
      root = root.substring(0, root.length - 1);
    }
    String basePath = uri.path;
    if (basePath.isEmpty) {
      basePath = '/';
    }
    if (!basePath.endsWith('/')) {
      basePath = basePath + '/';
    }
    String path = root.isEmpty ? basePath : (basePath + root + '/');
    return uri.replace(path: path).toString();
  }

  /// Resolve a href from a PROPFIND response against the request url,
  /// handling absolute paths, relative segments and full urls alike.
  static String resolveHref(String requestUrl, String href) {
    return Uri.parse(requestUrl).resolve(href).toString();
  }

  /// Authorization header value for the WebDAV requests themselves (the
  /// PROPFINDs can't rely on url userInfo).
  static String basicAuthHeader(String username, String secret) {
    String raw = username + ':' + secret;
    return 'Basic ' + base64Encode(utf8.encode(raw));
  }

  /// First property element named [localName] anywhere inside [response].
  /// Per RFC 4918 the interesting properties sit in <propstat><prop>, i.e.
  /// grandchildren of <response>, and some servers additionally mix in
  /// non-standard top-level elements - searching descendants covers both.
  /// Namespaces are ignored (D:, d: or none) via [XmlElement.localName].
  static XmlElement? _property(XmlElement response, String localName) {
    for (XmlNode node in response.descendants) {
      if (node is XmlElement && node.localName == localName) {
        return node;
      }
    }
    return null;
  }

  static String _normalizePath(String hrefOrPath) {
    String path = decodedPathOf(hrefOrPath);
    Uri? uri = Uri.tryParse(path);
    if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
      path = uri.path;
    }
    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    return path;
  }
}
