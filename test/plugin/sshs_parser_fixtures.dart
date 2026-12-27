/// Synthetic HTML fixtures for the SSHS parser, built from the DOM anchors
/// observed on the real site: cards are `a[href=/r1[58]/<id>.html]` inside
/// lazy-loading containers, covers live in `data-original`, page counts in
/// `[100P]` labels, the next page link is `a[rel=next]`, and detail pages
/// link original images as `a[href=https://cdn.../<40-hex>.webp]`.
class SshsParserFixtures {
  SshsParserFixtures._();

  static const String baseUrl = 'https://www.hentaiclub.net';

  /// List page: two cards (one cdn cover, one thumb_ cover), a next page
  /// link, an ad link and a bare cdn host link that must be ignored.
  static const String listPage = '''
<html><body>
  <nav><a href="/r15rand" title="R-15 随机">🎲 15</a></nav>
  <main id="main">
    <div class="tiles row">
      <div class="item col-xs-6">
        <img class="item-img lazy" src="/static/thumbnail.gif" data-original="https://cdn.sshs.rip/0f/de/0fbea5c04d24978f23ba4cfbe00b1cde.webp" alt="雪晴Astra 原神 莫娜女仆">
        <div class="item-title">
          <a class="tile" href="/r15/72925.html"><span class="item-link-text">雪晴Astra 原神 莫娜女仆</span></a>
          <a href="/r15/72925.html" tabindex="-1" aria-hidden="true"><span class="item-sort">R-15</span></a>
          <span class="item-num">[100P] <span class="glyphicon glyphicon-picture"></span></span>
        </div>
      </div>
      <div class="item col-xs-6">
        <img class="item-img lazy" src="https://cdn.sshs.rip/thumbnail/thumb_d1225356609bdd3ab18705868a527577.webp" alt="樱落酱w 碧蓝航线">
        <div class="item-title">
          <a class="tile" href="/r18/72924.html">樱落酱w 碧蓝航线</a>
          <span class="item-num">[24P]</span>
        </div>
      </div>
    </div>
    <nav><ol>
      <li><a href="/page/1/">1</a></li>
      <li><a href="/page/2/" rel="next" aria-label="下一页">»</a></li>
    </ol></nav>
  </main>
  <a href="https://cdn.sshs.rip" target="_blank"><img src="/static/images/ad.gif"></a>
</body></html>
''';

  /// Search page: a heading and cards where the same comic is referenced by
  /// two anchors (title anchor + rating anchor) and there is no next page.
  static const String searchPage = '''
<html><body>
  <h1>包含关键字 莫娜 的文章</h1>
  <main id="main">
    <div class="tiles row">
      <div class="item">
        <img src="/static/thumbnail.gif" data-original="https://cdn.sshs.rip/aa/bb/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.webp" alt="莫娜同人">
        <div class="item-title">
          <a href="/r15/111.html"><span class="item-link-text">莫娜同人</span></a>
          <a href="/r15/111.html"><span class="item-sort">R-15</span></a>
          <span class="item-num">[50P]</span>
        </div>
      </div>
    </div>
  </main>
</body></html>
''';

  /// Detail page: h1 title, an image grid of `a > img` (one duplicate url,
  /// one thumbnail href that must be excluded), tag links, and a header nav
  /// with a random link that must not be mistaken for pagination.
  static const String detailPage = '''
<html><body>
  <nav class="primary">
    <ul><li><a href="/r15rand" title="R-15 随机">🎲 15</a></li><li><a href="/rand">全</a></li></ul>
  </nav>
  <main id="main">
    <h1>雪晴Astra 原神 莫娜女仆</h1>
    <div class="post gallery">
      <a class="gallery-item" href="https://cdn.sshs.rip/0f/de/0fbea5c04d24978f23ba4cfbe00b1cde.webp"><img src="/static/thumbnail.gif"></a>
      <a class="gallery-item" href="https://cdn.sshs.rip/29/b1/292324cd7ad98a854e15b3c8ea1c29b1.webp"><img src="https://cdn.sshs.rip/29/b1/292324cd7ad98a854e15b3c8ea1c29b1.webp"></a>
      <a class="gallery-item" href="https://cdn.sshs.rip/0f/de/0fbea5c04d24978f23ba4cfbe00b1cde.webp"><img src="/static/thumbnail.gif"></a>
      <a class="gallery-item" href="https://cdn.sshs.rip/thumbnail/thumb_292324cd7ad98a854e15b3c8ea1c29b1.webp"><img src="/static/thumbnail.gif"></a>
      <a href="/cdn-cgi/l/email-protection#d9aab1bcb7">mail</a>
    </div>
    <div class="tags">
      <a href="/tag/%E9%9B%AA%E6%99%B4Astra/">雪晴Astra</a>
      <a href="/tag/%E5%8E%9F%E7%A5%9E/">原神</a>
      <a href="/tag/%E5%8E%9F%E7%A5%9E/">原神</a>
    </div>
  </main>
</body></html>
''';

  /// A page without any comic anchor.
  static const String emptyPage = '''
<html><body><main><p>nothing here</p></main></body></html>
''';
}
