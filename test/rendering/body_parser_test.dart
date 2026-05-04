import 'dart:math';

import 'package:comnto/src/rendering/document.dart';
import 'package:flutter_test/flutter_test.dart';

String parse(String html) => CommentDocument.parse(html).toString();

void main() {
  group('server subset', () {
    test('paragraphs and formatting', () {
      expect(
        parse(
          '<p>Hi <strong>b</strong> <em>i</em> <u>u</u> <s>s</s></p>'
          '<p><strong><em>both</em></strong></p>',
        ),
        'p["Hi " bold["b"] " " italic["i"] " " underline["u"] " " strike["s"]]\n'
        'p[bold[italic["both"]]]',
      );
    });

    test('inline code and code blocks', () {
      expect(
        parse(
          '<p>run <code>npm  i</code></p>'
          '<pre><code>\nif (a &lt; b) {\n  go();\n}\n</code></pre>',
        ),
        'p["run " code["npm i"]]\n'
        r'pre["if (a < b) {\n  go();\n}"]',
      );
    });

    test('mentions keep their text; guests have no id', () {
      final doc = CommentDocument.parse(
        '<p><span data-type="mention" data-id="u1" data-label="Sara">@Sara</span>'
        ' <span data-type="mention" data-uuid="u2" data-username="ali">@Ali</span>'
        ' hi <span data-type="mention" data-label="Guest">@Guest</span></p>',
      );
      expect(
        doc.toString(),
        'p[mention["@Sara"] " " mention["@Ali"] " hi " mention["@Guest"]]',
      );
      final p = doc.blocks.single as ParagraphBlock;
      final first = p.children.first as MentionInline;
      expect(first.userId, 'u1');
      expect(first.label, 'Sara');
      expect(first.name, 'Sara');
      final second = p.children[2] as MentionInline;
      expect(second.userId, 'u2');
      expect(second.username, 'ali');
      expect(second.name, 'ali');
      final guest = p.children.last as MentionInline;
      expect(guest.userId, isNull);
      expect(guest.name, 'Guest');
    });

    test('an empty mention falls back to its label, or is dropped', () {
      expect(
        parse(
          '<p><span data-type="mention" data-label="Ali"></span>'
          '<span data-type="mention"></span></p>',
        ),
        'p[mention["@Ali"]]',
      );
    });

    test('a span that is not a mention is unwrapped', () {
      expect(parse('<p><span style="x">plain</span></p>'), 'p["plain"]');
    });

    test('spoilers hold any inline content; nested ones merge', () {
      expect(
        parse('<p>a <mark>b <strong>c</strong> <mark>d</mark></mark></p>'),
        'p["a " spoiler["b " bold["c"] " d"]]',
      );
    });

    test('uploaded image links open the original on the same host', () {
      expect(
        parse(
          '<p><a href="https://images.example/o.jpg" target="_blank" '
          'rel="noopener noreferrer nofollow">'
          '<img src="https://images.example/m.jpg" alt="IMG_1.jpg" /></a></p>',
        ),
        'p[a(https://images.example/o.jpg)'
        '[img[https://images.example/m.jpg => https://images.example/o.jpg]]]',
      );
    });

    test('a link to another host is not used as the original', () {
      expect(
        parse(
          '<p><a href="https://tracker.example/p">'
          '<img src="https://images.example/m.jpg"></a></p>',
        ),
        'p[a(https://tracker.example/p)[img[https://images.example/m.jpg]]]',
      );
    });

    test('a bare top-level image is its own paragraph', () {
      expect(
        parse('<p>a</p><img src="https://images.example/m.jpg"><p>b</p>'),
        'p["a"]\np[img[https://images.example/m.jpg]]\np["b"]',
      );
    });

    test('images inside spoilers are listed in reading order', () {
      final doc = CommentDocument.parse(
        '<p><img src="https://i.example/1.jpg"> x '
        '<mark><img src="https://i.example/2.jpg"></mark></p>',
      );
      expect(doc.images.map((i) => i.src.path), ['/1.jpg', '/2.jpg']);
    });
  });

  group('links', () {
    test('http, https and mailto are links', () {
      expect(
        parse(
          '<p><a href="http://a.example">a</a> '
          '<a href=" https://b.example/x?q=1 ">b</a> '
          '<a href="mailto:me@c.example">c</a></p>',
        ),
        'p[a(http://a.example)["a"] " " a(https://b.example/x?q=1)["b"] " " '
        'a(mailto:me@c.example)["c"]]',
      );
    });

    test('other targets render as plain text', () {
      for (final href in [
        'javascript:alert(1)',
        'JaVaScRiPt:alert(1)',
        'data:text/html,x',
        'tel:123',
        '//evil.example',
        '/relative',
        'word',
        'https://',
        'mailto:',
        '',
      ]) {
        expect(parse('<p><a href="$href">t</a></p>'), 'p["t"]', reason: href);
      }
      expect(parse('<p><a>t</a></p>'), 'p["t"]');
    });

    test('Arabic paths are kept and encoded', () {
      final doc = CommentDocument.parse(
        '<p><a href="https://ar.wikipedia.org/wiki/مصر">مصر</a></p>',
      );
      final link = (doc.blocks.single as ParagraphBlock).children.single;
      expect((link as LinkInline).uri.host, 'ar.wikipedia.org');
      expect(Uri.decodeComponent(link.uri.path), '/wiki/مصر');
    });

    test('a link inside a link is not a second link', () {
      expect(
        parse(
          '<p><a href="https://a.example">x <a href="https://b.example">y</a></a></p>',
        ),
        // A browser closes the first anchor too; either way only one target.
        contains('a(https://a.example)'),
      );
      expect(
        parse(
          '<p><a href="https://a.example">x <a href="https://b.example">y</a></a></p>',
        ),
        isNot(contains('a(https://b.example)')),
      );
    });

    test('unsafe image sources are dropped', () {
      for (final src in [
        'javascript:x',
        'data:image/png;base64,AAAA',
        '//i.example/a.jpg',
        'file:///etc/passwd',
        '',
      ]) {
        expect(parse('<p>a<img src="$src">b</p>'), 'p["ab"]', reason: src);
      }
    });
  });

  group('entities', () {
    test('named, numeric and hex references decode', () {
      expect(
        parse(
          '<p>a &amp; b &lt;c&gt; &quot;q&quot; &apos;s&#39; &#1605;&#x0631; '
          '&hellip;&nbsp;x</p>',
        ),
        'p["a & b <c> "q" \'s\' مر …\u00A0x"]',
      );
    });

    test('unknown or malformed references stay as written', () {
      expect(
        parse('<p>&unknown; &#; &#x; &amp &ampx &copy &</p>'),
        'p["&unknown; &#; &#x; & &ampx &copy &"]',
      );
    });

    test('invalid code points become the replacement character', () {
      expect(parse('<p>&#0;&#xD800;&#x110000;&#99999999999;</p>'), 'p["����"]');
    });

    test('attribute values decode', () {
      expect(
        parse('<p><a href="https://a.example/?x=1&amp;y=2">l</a></p>'),
        'p[a(https://a.example/?x=1&y=2)["l"]]',
      );
    });

    test('decoded text is never read as markup', () {
      expect(
        parse('<p>&lt;strong&gt;x&lt;/strong&gt;</p>'),
        'p["<strong>x</strong>"]',
      );
    });
  });

  group('whitespace and breaks', () {
    test('runs collapse and line edges are trimmed, as in a browser', () {
      expect(
        parse('<p>  a \n\t b <em> c </em> d  </p>'),
        'p["a b " italic["c "] "d"]',
      );
    });

    test('a whitespace-only element between words keeps the space', () {
      expect(
        parse('<p>قالت<em> </em>عادت</p>'),
        'p["قالت" italic[" "] "عادت"]',
      );
    });

    test('no-break spaces are content', () {
      expect(parse('<p>\u00A0a\u00A0</p>'), 'p["\u00A0a\u00A0"]');
    });

    test('a final break is dropped and long runs stop at two', () {
      expect(parse('<p>a<br />b<br></p>'), 'p["a" br "b"]');
      expect(
        parse('<p>a<br><br><br><br><br><br><br><br>b</p>'),
        'p["a" br br "b"]',
      );
      expect(parse('<p>a <br> b</p>'), 'p["a" br "b"]');
    });

    test('a stray </br> is a break, as in a browser', () {
      expect(parse('<p>a<br></br>b</p>'), 'p["a" br br "b"]');
    });

    test('blank paragraphs: one between blocks, none at the ends', () {
      expect(
        parse(
          '<p></p><p> </p><p>a</p><p></p><p></p><p><br></p><p>b</p><p></p>',
        ),
        'p["a"]\np[]\np["b"]',
      );
    });

    test('plain text with raw newlines reads as one line', () {
      expect(parse('<p>hello\nworld</p>'), 'p["hello world"]');
    });
  });

  group('outside the subset', () {
    test('loose text becomes a paragraph', () {
      expect(parse('intro<p>para</p>tail'), 'p["intro"]\np["para"]\np["tail"]');
      expect(parse('just text'), 'p["just text"]');
    });

    test('unknown tags are unwrapped and their attributes ignored', () {
      expect(
        parse('<p><font color="red" onclick="x()">red</font> <sub>s</sub></p>'),
        'p["red s"]',
      );
    });

    test('old tag names map to the editor marks', () {
      expect(
        parse('<p><b>b</b><i>i</i><del>d</del><strike>s</strike></p>'),
        'p[bold["b"] italic["i"] strike["d"] strike["s"]]',
      );
    });

    test('scripts, styles and embeds go with their content', () {
      expect(
        parse(
          '<p>a<script>alert("<p>x</p>")</script>b<style>p{}</style>'
          '<iframe src="https://x.example">c</iframe><svg><text>d</text></svg>e</p>',
        ),
        'p["abe"]',
      );
    });

    test('block elements become paragraphs or lines', () {
      expect(
        parse(
          '<blockquote><p>q1</p><p>q2</p></blockquote><ul><li>x</li><li>y</li></ul>',
        ),
        'p["q1"]\np["q2"]\np["x"]\np["y"]',
      );
      expect(parse('<p>a<span><li>b</li></span>c</p>'), 'p["a" br "b" br "c"]');
      // As in a browser, a <div> start closes the paragraph.
      expect(parse('<p>a<div>b</div>c</p>'), 'p["a"]\np["b"]\np["c"]');
    });

    test('a paragraph start closes the open one', () {
      expect(parse('<p>a<p>b</p></p>'), 'p["a"]\np["b"]');
    });

    test('comments and doctypes are ignored', () {
      expect(
        parse('<!doctype html><p>a<!-- <b>x</b> -->b<?php ?></p>'),
        'p["ab"]',
      );
    });
  });

  group('malformed input degrades to text', () {
    test('unclosed and stray tags', () {
      expect(parse('<p>a <strong>b'), 'p["a " bold["b"]]');
      expect(parse('</em>a</p></strong>b'), 'p["ab"]');
      expect(
        parse('<p>a <em>b <strong>c</em> d</strong></p>'),
        'p["a " italic["b " bold["c"]] " d"]',
      );
    });

    test('a lone < and an unterminated tag are text', () {
      expect(parse('<p>1 < 2 and 3<4</p>'), 'p["1 < 2 and 3<4"]');
      expect(
        parse('<p>x</p><a href="https://a.example'),
        'p["x"]\np["<a href="https://a.example"]',
      );
      expect(parse('a <3 b'), 'p["a <3 b"]');
    });

    test('unquoted, odd and duplicate attributes', () {
      expect(
        parse('<p><a href=https://a.example/x title=t>l</a></p>'),
        'p[a(https://a.example/x)["l"]]',
      );
      expect(
        parse(
          '<p><a href="https://first.example" href="javascript:x">l</a></p>',
        ),
        'p[a(https://first.example)["l"]]',
      );
      expect(
        parse('<p><a = href = "https://a.example" / >l</a></p>'),
        'p[a(https://a.example)["l"]]',
      );
    });

    test('very deep nesting keeps the words', () {
      final html = '${'<em>' * 5000}deep${'</em>' * 5000}';
      final out = parse(html);
      expect(out, contains('"deep"'));
    });

    test('a script that never closes swallows the rest, nothing more', () {
      expect(parse('<p>a</p><script>alert(1)<p>b</p>'), 'p["a"]');
    });

    test('random input never throws', () {
      const pieces = [
        '<',
        '>',
        '</',
        '/>',
        '"',
        "'",
        '=',
        '&',
        ';',
        '#',
        'x',
        '1',
        ' ',
        '\n',
        'p',
        'a',
        'b',
        'strong',
        'mark',
        'code',
        'pre',
        'img',
        'br',
        'span',
        'href',
        'src',
        'data-type',
        'mention',
        'https://a.example',
        '<!--',
        '-->',
        'مرحبا',
        '😀',
        'script',
        '&amp;',
        '&#x',
        '\u202E',
      ];
      final random = Random(7);
      for (var n = 0; n < 3000; n++) {
        final html = List.generate(
          random.nextInt(60),
          (_) => pieces[random.nextInt(pieces.length)],
        ).join();
        expect(
          () => CommentDocument.parse(html),
          returnsNormally,
          reason: html,
        );
      }
    });
  });

  test('Arabic text with formatting, a mention and an image', () {
    expect(
      parse(
        '<p>مرحبا <strong>بالعالم</strong> '
        '<span data-type="mention" data-id="1" data-label="أحمد">@أحمد</span></p>'
        '<p><a href="https://i.example/o.jpg"><img src="https://i.example/m.jpg"></a></p>',
      ),
      'p["مرحبا " bold["بالعالم"] " " mention["@أحمد"]]\n'
      'p[a(https://i.example/o.jpg)[img[https://i.example/m.jpg => https://i.example/o.jpg]]]',
    );
  });
}
