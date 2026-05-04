import 'package:comnto/src/editor/body_codec.dart';
import 'package:comnto/src/editor/quill_codec.dart';
import 'package:comnto/src/rendering/document.dart';
import 'package:flutter_quill/flutter_quill.dart' show Document;
import 'package:flutter_quill/quill_delta.dart';
import 'package:flutter_test/flutter_test.dart';

const codec = QuillBodyCodec();
const a = 'target="_blank" rel="noopener noreferrer nofollow"';
const img = 'https://images.comnto.com/comments/demo/m.webp';
const original = 'https://images.comnto.com/comments/demo/o.jpg';

String roundTrip(String html) => codec.encode(codec.decode(html)).html;

EncodedBody encodeDelta(Delta delta) => codec.encode(Document.fromDelta(delta));

void main() {
  group('round trip', () {
    final cases = {
      'plain': '<p>Hello</p>',
      'bold': '<p>a <strong>b</strong> c</p>',
      'italic': '<p><em>i</em></p>',
      'underline': '<p><u>u</u></p>',
      'strike': '<p><s>s</s></p>',
      'spoiler': '<p>x <mark>secret</mark></p>',
      'inline code': '<p>run <code>--help</code></p>',
      'code block': '<pre><code>line 1\n  line 2\n&lt;b&gt;</code></pre>',
      'link': '<p><a href="https://example.com/a?b=1&amp;c=2" $a>site</a></p>',
      'mailto': '<p><a href="mailto:me@example.com" $a>mail</a></p>',
      'line break': '<p>one<br />two</p>',
      'paragraphs': '<p>one</p><p></p><p>two</p>',
      'image': '<p><a href="$original" $a><img src="$img" alt="" /></a></p>',
      'bare image': '<p>see<img src="$img" alt="" />here</p>',
      'nested marks':
          '<p><mark><strong><em><u><s>x</s></u></em></strong></mark></p>',
      'shared tags': '<p><strong>a<em>b</em></strong>c</p>',
      'link around marks':
          '<p><a href="https://e.com" $a><strong>b</strong> t</a></p>',
      'marks around code': '<p><strong><code>x</code></strong></p>',
      'image in spoiler':
          '<p><mark><a href="$original" $a><img src="$img" alt="" /></a></mark></p>',
      'bold image': '<p><strong><img src="$img" alt="" /></strong></p>',
      'code then text': '<pre><code>x = 1</code></pre><p>after</p>',
      'arabic': '<p>مرحبا <strong>بالعالم</strong></p>',
      'mixed': '<p>استخدم <code>flutter run</code> مع Windows 11 و @sam</p>',
      'arabic code block':
          '<p>قبل</p><pre><code>print("سلام")</code></pre><p>بعد</p>',
      'entities': '<p>a &amp; b &lt; c &gt; d "q" \'s\'</p>',
      'emoji': '<p>👍🏽 ok</p>',
    };
    for (final MapEntry(key: name, value: html) in cases.entries) {
      test(name, () => expect(roundTrip(html), html));
    }
  });

  group('decode', () {
    test('reads foreign forms as the reader sees them', () {
      expect(
        roundTrip('<b>x</b><i>y</i><div>z</div>'),
        '<p><strong>x</strong><em>y</em></p><p>z</p>',
      );
      expect(
        roundTrip('<p>a&nbsp;b &quot;c&quot; &#39;d&#39;</p>'),
        '<p>a\u00A0b "c" \'d\'</p>',
      );
      expect(roundTrip('<p>a   b\nc</p>'), '<p>a b c</p>');
      expect(roundTrip('<p><a href="javascript:x()">t</a></p>'), '<p>t</p>');
      expect(roundTrip('<p>x<br></p>'), '<p>x</p>');
    });

    test('a mention stays a mention, in the web editor\'s stored form', () {
      const member =
          '<p><span data-type="mention" data-id="u1" data-label="Sam">@Sam</span> hi</p>';
      expect(roundTrip(member), member);
      // A guest is mentioned by name only.
      const guest =
          '<p>hi <span data-type="mention" data-label="Visitor">@Visitor</span></p>';
      expect(roundTrip(guest), guest);
      // The fallbacks the renderer reads go out in the one form.
      expect(
        roundTrip(
          '<p><span data-type="mention" data-uuid="u1" data-username="sam">@sam</span></p>',
        ),
        '<p><span data-type="mention" data-id="u1" data-label="sam">@sam</span></p>',
      );
    });

    test('an image keeps its link, not its stored alt', () {
      expect(
        roundTrip(
          '<p><a href="$original" $a><img src="$img" alt="IMG_1.jpg"></a></p>',
        ),
        '<p><a href="$original" $a><img src="$img" alt="" /></a></p>',
      );
    });

    test('is a document quill can load', () {
      final doc = codec.decode('<p>a<br />b</p><pre><code>x\ny</code></pre>');
      expect(
        doc.toDelta().toList().map((op) => op.data).join(),
        'a\u2028b\nx\ny\n',
      );
      expect(doc.root.children.length, 2); // a line and a code block
    });
  });

  group('mentions', () {
    Delta mention(String label, {String? id}) =>
        Delta()..insert(mentionEmbedFor(label, id: id).toJson());

    test('written exactly as the web editor writes them', () {
      final body = encodeDelta(
        mention('Nour', id: 'u-1')
          ..insert(' and ')
          ..insert(mentionEmbedFor('Visitor').toJson())
          ..insert('\n'),
      );
      expect(
        body.html,
        '<p><span data-type="mention" data-id="u-1" data-label="Nour">@Nour</span>'
        ' and <span data-type="mention" data-label="Visitor">@Visitor</span></p>',
      );
    });

    test('a label is escaped in the attribute and the text', () {
      final body = encodeDelta(mention('A "&" <B>', id: 'u"1')..insert('\n'));
      expect(
        body.html,
        '<p><span data-type="mention" data-id="u&quot;1" '
        'data-label="A &quot;&amp;&quot; &lt;B&gt;">@A "&amp;" &lt;B&gt;</span></p>',
      );
    });

    test('count as their @Label; alone, nothing is written', () {
      final body = encodeDelta(mention('Nour', id: 'u')..insert('\n'));
      expect(body.isEmpty, isFalse);
      expect(body.visibleLength, '@Nour'.length);
      expect(body.hasContent, isFalse);
    });

    test('content is text outside mentions, or an image (the web rule)', () {
      bool written(Delta d) => encodeDelta(d..insert('\n')).hasContent;
      expect(written(Delta()), isFalse);
      expect(written(mention('A')..insert(' \u00a0 ')), isFalse);
      expect(
        written(mention('A')..insert(mentionEmbedFor('B').toJson())),
        isFalse,
      );
      expect(written(mention('A')..insert(' ok')), isTrue);
      expect(written(Delta()..insert('x', {'code': true})), isTrue);
      expect(
        written(
          Delta()..insert(imageEmbedFor('https://i.example/a.jpg').toJson()),
        ),
        isTrue,
      );
      expect(
        encodeDelta(
          Delta()
            ..insert('x')
            ..insert('\n', {'code-block': true}),
        ).hasContent,
        isTrue,
      );
    });

    test('take marks but never a link', () {
      final body = encodeDelta(
        Delta()
          ..insert(mentionEmbedFor('Nour', id: 'u').toJson(), {
            'bold': true,
            'link': 'https://e.com',
          })
          ..insert('\n'),
      );
      expect(
        body.html,
        '<p><strong><span data-type="mention" data-id="u" data-label="Nour">'
        '@Nour</span></strong></p>',
      );
    });
  });

  group('encode', () {
    test('never writes dir, alignment, classes or styles', () {
      final html = encodeDelta(
        Delta()
          ..insert('مرحبا')
          ..insert('\n', {'direction': 'rtl', 'align': 'right'})
          ..insert('x')
          ..insert('\n', {'header': 1})
          ..insert('y')
          ..insert('\n', {'list': 'bullet'})
          ..insert('code')
          ..insert('\n', {'code-block': true, 'direction': 'rtl'}),
      ).html;
      expect(html, '<p>مرحبا</p><p>x</p><p>y</p><pre><code>code</code></pre>');
      expect(html, isNot(matches(RegExp('dir|style|class|align'))));
    });

    test('escapes text and attributes', () {
      final html = encodeDelta(
        Delta()
          ..insert('<b>&"</b>', {'link': 'https://e.com/?q="x"&y=<z>'})
          ..insert('\n'),
      ).html;
      expect(
        html,
        '<p><a href="https://e.com/?q=&quot;x&quot;&amp;y=&lt;z&gt;" $a>'
        '&lt;b&gt;&amp;"&lt;/b&gt;</a></p>',
      );
    });

    test('a spoiler is only the spoiler attribute', () {
      final html = encodeDelta(
        Delta()
          ..insert('a', {spoilerKey: true})
          ..insert('b', {'background': '#ff0000'})
          ..insert('\n'),
      ).html;
      expect(html, '<p><mark>a</mark>b</p>');
    });

    test('consecutive spoiler text is one mark, whatever it holds', () {
      final html = encodeDelta(
        Delta()
          ..insert('a', {spoilerKey: true, 'bold': true})
          ..insert('b', {spoilerKey: true})
          ..insert('c', {spoilerKey: true, 'link': 'https://e.com'})
          ..insert('d', {spoilerKey: true, 'code': true})
          ..insert(' e\n'),
      ).html;
      expect(
        html,
        '<p><mark><strong>a</strong>b<a href="https://e.com" $a>c</a>'
        '<code>d</code></mark> e</p>',
      );
    });

    test('upload placeholders are not sent', () {
      final body = encodeDelta(
        Delta()
          ..insert('a')
          ..insert(uploadEmbedFor('1').toJson())
          ..insert('\n'),
      );
      expect(body.html, '<p>a</p>');
      expect(body.imageCount, 0);
    });

    test('blank paragraphs collapse and are trimmed at both ends', () {
      final body = encodeDelta(
        Delta()..insert('\n\n  \na\n\n\n\u00A0\nb\n\n\n'),
      );
      expect(body.html, '<p>a</p><p></p><p>b</p>');
    });

    test('code blocks lose blank leading lines and trailing whitespace', () {
      final code = {'code-block': true};
      final body = encodeDelta(
        Delta()
          ..insert('\n', code)
          ..insert('  x')
          ..insert('\n', code)
          ..insert('y  ')
          ..insert('\n', code)
          ..insert('\n', code),
      );
      expect(body.html, '<pre><code>  x\ny</code></pre>');
    });

    test('a trailing line break is dropped', () {
      expect(roundTrip('<p>a<br /><br /></p>'), '<p>a</p>');
    });

    group('empty', () {
      for (final MapEntry(key: name, value: delta) in {
        'new document': Delta()..insert('\n'),
        'blank lines': Delta()..insert('\n\n\n'),
        'whitespace': Delta()..insert(' \t \u00A0\u3000\n \n'),
        'line breaks': Delta()..insert('\u2028\u2028\n'),
        'empty code block': Delta()
          ..insert('  ')
          ..insert('\n', {'code-block': true}),
        'only a pending upload': Delta()
          ..insert(uploadEmbedFor('1').toJson())
          ..insert('\n'),
      }.entries) {
        test(name, () {
          final body = encodeDelta(delta);
          expect(body.isEmpty, isTrue);
          expect(body.html, '');
          expect(body.visibleLength, 0);
        });
      }

      test('an image alone is not empty', () {
        final body = encodeDelta(
          Delta()
            ..insert(imageEmbedFor(img, href: original).toJson())
            ..insert('\n'),
        );
        expect(body.isEmpty, isFalse);
        expect(body.imageCount, 1);
        expect(body.visibleLength, 0);
      });
    });
  });

  group('visible length (the server rule)', () {
    int length(String html) => codec.encode(codec.decode(html)).visibleLength;

    test('entities count once, markup nothing', () {
      expect(length('<p>a &amp; b &lt; c</p>'), 9);
      expect(
        length('<p><strong>ab</strong><a href="https://e.com" $a>cd</a></p>'),
        4,
      );
    });
    test('breaks and paragraph boundaries count nothing', () {
      expect(length('<p>ab<br />cd</p><p></p><p>ef</p>'), 6);
    });
    test('spoilers and code count', () {
      expect(length('<p><mark>abc</mark> <code>d</code></p>'), 5);
    });
    test("a code block's own line breaks count", () {
      expect(length('<pre><code>a\nb</code></pre>'), 3);
    });
    test('code points, not UTF-16 units', () {
      expect(length('<p>👍🏽 مرحبا</p>'), 8);
    });
    test('images count nothing', () {
      expect(length('<p>a<img src="$img" alt="" />b</p>'), 2);
    });
    test('a mention counts as @Label', () {
      expect(
        length(
          '<p><span data-type="mention" data-label="Sam">@Sam</span>!</p>',
        ),
        5,
      );
    });
    test('trimmed as JavaScript trims; inner spaces count', () {
      final body = encodeDelta(
        Delta()
          ..insert('\u00A0 a  b\u3000\n')
          ..insert('\u0085c\n'),
      );
      // JavaScript does not trim U+0085.
      expect(body.visibleLength, 'a  b\u3000\u0085c'.runes.length);
    });
  });

  group('output parses back to the same document', () {
    final deltas = {
      'formats': Delta()
        ..insert('Hi ')
        ..insert('bold', {'bold': true})
        ..insert(' ')
        ..insert('both', {'bold': true, 'italic': true})
        ..insert(' ')
        ..insert('u', {'underline': true})
        ..insert(' ')
        ..insert('s', {'strike': true})
        ..insert(' ')
        ..insert('hidden', {spoilerKey: true})
        ..insert(' ')
        ..insert('code', {'code': true})
        ..insert(' ')
        ..insert('link', {'link': 'https://example.com/x'})
        ..insert('\n'),
      'arabic and mixed': Delta()
        ..insert('مرحبا ')
        ..insert('Flutter', {'bold': true})
        ..insert(' ٢٠٢٦\n')
        ..insert('English أولاً\n'),
      'code block': Delta()
        ..insert('قبل\n')
        ..insert('if (a < b) {', {})
        ..insert('\n', {'code-block': true})
        ..insert('  return;')
        ..insert('\n', {'code-block': true})
        ..insert('}')
        ..insert('\n', {'code-block': true})
        ..insert('بعد\n'),
      'images': Delta()
        ..insert('look')
        ..insert(imageEmbedFor(img, href: original).toJson())
        ..insert(imageEmbedFor(img).toJson(), {spoilerKey: true})
        ..insert('\n'),
      'blank lines': Delta()..insert('\n\na\n\n\nb\n\n'),
    };
    for (final MapEntry(key: name, value: delta) in deltas.entries) {
      test(name, () {
        final body = encodeDelta(delta);
        expect(draftFromHtml(body.html), body.blocks);
        expect(
          CommentDocument.parse(body.html).toString(),
          CommentDocument.parse(roundTrip(body.html)).toString(),
        );
        // The decoded document encodes to the same HTML again.
        expect(roundTrip(body.html), body.html);
      });
    }

    test('the rendering model of one sample', () {
      final body = encodeDelta(deltas['formats']!);
      expect(
        CommentDocument.parse(body.html).toString(),
        'p["Hi " bold["bold"] " " bold[italic["both"]] " " underline["u"] " " '
        'strike["s"] " " spoiler["hidden"] " " code["code"] " " '
        'a(https://example.com/x)["link"]]',
      );
    });
  });
}
