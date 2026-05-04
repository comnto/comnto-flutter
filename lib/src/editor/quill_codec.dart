// flutter_quill documents <-> the draft model; internal.
// ignore_for_file: public_member_api_docs

import 'dart:convert';

import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';

import 'body_codec.dart';

/// A spoiler is an inline attribute of its own. Quill keeps keys it does not
/// know when it loads a document (as [AttributeScope.ignore]), so no
/// sentinel value is needed. It is never sent: the codec writes `<mark>`.
const spoilerKey = 'spoiler';
const spoilerAttribute = Attribute<bool?>(
  spoilerKey,
  AttributeScope.inline,
  true,
);
const spoilerUnset = Attribute<bool?>(spoilerKey, AttributeScope.inline, null);

/// Quill has no soft-break node: every `\n` ends a line (a paragraph). A
/// stored `<br>` is kept inside its line as U+2028 so it round-trips.
const softBreak = '\u2028';

/// An image in a paragraph. Quill embeds carry one value, so the data is a
/// JSON string `{source, href?}`.
const imageEmbed = 'comment-image';

/// An image being uploaded (the data is its id). Never sent.
const uploadEmbed = 'comment-upload';

/// A mention: one atom, as in the web editor. The data is a JSON string
/// `{id?, label}`; a guest has no id.
const mentionEmbed = 'comment-mention';

final class QuillBodyCodec implements CommentBodyCodec<Document> {
  const QuillBodyCodec();

  @override
  Document decode(String html) =>
      Document.fromDelta(deltaFromDraft(draftFromHtml(html)));

  @override
  EncodedBody encode(Document document) =>
      EncodedBody(draftFromDelta(document.toDelta()));
}

/// Reads a document delta. Line attributes other than code blocks
/// (direction, alignment, headings, lists) and other embeds are ignored,
/// as are upload placeholders.
List<DraftBlock> draftFromDelta(Delta delta) {
  final blocks = <DraftBlock>[];
  var inlines = <DraftInline>[];
  final code = <String>[];

  void flushCode() {
    if (code.isEmpty) return;
    blocks.add(DraftCodeBlock(code.join('\n')));
    code.clear();
  }

  void endLine(Map<String, dynamic>? lineAttributes) {
    if (lineAttributes?[Attribute.codeBlock.key] == true) {
      code.add(inlines.whereType<DraftText>().map((t) => t.text).join());
    } else {
      flushCode();
      blocks.add(DraftParagraph(inlines));
    }
    inlines = [];
  }

  for (final op in delta.toList()) {
    if (!op.isInsert) continue;
    final data = op.data;
    final attributes = op.attributes;
    if (data is String) {
      final parts = data.split('\n');
      for (var i = 0; i < parts.length; i++) {
        if (parts[i].isNotEmpty) {
          inlines.add(
            DraftText(
              parts[i].replaceAll(softBreak, '\n'),
              marksOf(attributes),
            ),
          );
        }
        if (i < parts.length - 1) endLine(attributes);
      }
    } else if (data is Map) {
      final mention = mentionOf(data);
      if (mention != null) {
        inlines.add(
          DraftMention(
            mention.label,
            id: mention.id,
            marks: marksOf(attributes).withoutLink(),
          ),
        );
      }
      final image = imageOf(data);
      if (image != null) {
        inlines.add(
          DraftImage(
            image.source,
            href: image.href,
            marks: marksOf(attributes).withoutLink(),
          ),
        );
      }
    }
  }
  if (inlines.isNotEmpty) endLine(null);
  flushCode();
  return blocks;
}

/// The image in an embed's data, or null when it is not a usable image.
({String source, String? href})? imageOf(Map<Object?, Object?> embed) {
  final json = embed[imageEmbed];
  if (json is! String) return null;
  final Object? image;
  try {
    image = jsonDecode(json);
  } on FormatException {
    return null;
  }
  if (image is! Map) return null;
  final source = image['source'];
  final href = image['href'];
  if (source is! String || source.isEmpty) return null;
  return (
    source: source,
    href: href is String && href.isNotEmpty ? href : null,
  );
}

/// The mention in an embed's data, or null when it is not a usable mention.
({String? id, String label})? mentionOf(Map<Object?, Object?> embed) {
  final json = embed[mentionEmbed];
  if (json is! String) return null;
  final Object? mention;
  try {
    mention = jsonDecode(json);
  } on FormatException {
    return null;
  }
  if (mention is! Map) return null;
  final id = mention['id'];
  final label = mention['label'];
  if (label is! String || label.trim().isEmpty) return null;
  return (id: id is String && id.isNotEmpty ? id : null, label: label);
}

DraftMarks marksOf(Map<String, dynamic>? attributes) {
  if (attributes == null || attributes.isEmpty) return DraftMarks.none;
  final link = attributes[Attribute.link.key];
  return DraftMarks(
    bold: attributes[Attribute.bold.key] == true,
    italic: attributes[Attribute.italic.key] == true,
    underline: attributes[Attribute.underline.key] == true,
    strike: attributes[Attribute.strikeThrough.key] == true,
    spoiler: attributes[spoilerKey] == true,
    code: attributes[Attribute.inlineCode.key] == true,
    link: link is String && link.isNotEmpty ? link : null,
  );
}

Map<String, dynamic>? attributesOf(DraftMarks marks) {
  final out = <String, dynamic>{
    if (marks.link != null) Attribute.link.key: marks.link,
    if (marks.bold) Attribute.bold.key: true,
    if (marks.italic) Attribute.italic.key: true,
    if (marks.underline) Attribute.underline.key: true,
    if (marks.strike) Attribute.strikeThrough.key: true,
    if (marks.spoiler) spoilerKey: true,
    if (marks.code) Attribute.inlineCode.key: true,
  };
  return out.isEmpty ? null : out;
}

/// A document delta for the blocks; always ends with a line break.
Delta deltaFromDraft(List<DraftBlock> blocks) {
  final delta = Delta();
  for (final block in blocks) {
    switch (block) {
      case DraftParagraph(:final inlines):
        for (final inline in inlines) {
          switch (inline) {
            case DraftText(:final text, :final marks):
              delta.insert(
                text.replaceAll('\n', softBreak),
                attributesOf(marks),
              );
            case DraftImage(:final src, :final href, :final marks):
              delta.insert(
                imageEmbedFor(src, href: href).toJson(),
                attributesOf(marks),
              );
            case DraftMention(:final id, :final label, :final marks):
              delta.insert(
                mentionEmbedFor(label, id: id).toJson(),
                attributesOf(marks),
              );
          }
        }
        delta.insert('\n');
      case DraftCodeBlock(:final text):
        for (final line in text.split('\n')) {
          if (line.isNotEmpty) delta.insert(line);
          delta.insert('\n', {Attribute.codeBlock.key: true});
        }
    }
  }
  if (delta.isEmpty) delta.insert('\n');
  return delta;
}

Embeddable imageEmbedFor(String src, {String? href}) =>
    Embeddable(imageEmbed, jsonEncode({'source': src, 'href': ?href}));

Embeddable uploadEmbedFor(String id) => Embeddable(uploadEmbed, id);

Embeddable mentionEmbedFor(String label, {String? id}) =>
    Embeddable(mentionEmbed, jsonEncode({'id': ?id, 'label': label}));
