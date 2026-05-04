// The images in a comment's document: uploaded ones and the placeholders of
// those on their way; internal.
//
// Picking, converting and uploading are not done here (`uploads/`): an upload
// calls [ComposerImages.begin] when it starts, then [ComposerImages.complete]
// or [ComposerImages.fail].
// ignore_for_file: public_member_api_docs

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import 'editor_controller.dart';
import 'quill_codec.dart';

enum UploadState { pending, failed }

class ComposerImages extends ChangeNotifier {
  ComposerImages(this._editor) {
    _editor.addListener(_sync);
  }

  final CommentEditorController _editor;
  final _uploads = <String, UploadState>{};
  int _next = 0;

  /// Called when the user deletes a placeholder from the text, so its
  /// upload can be cancelled.
  ValueChanged<String>? onRemoved;

  UploadState? stateOf(String id) => _uploads[id];

  /// Pending or failed uploads: the server would drop their placeholders,
  /// so Post waits until each is done or removed.
  bool get blocksPost => _uploads.isNotEmpty;
  bool get hasFailed => _uploads.containsValue(UploadState.failed);

  /// Images in the comment, uploads included.
  int get count =>
      _embeds().where((e) => imageOf(e.$2) != null).length + _uploads.length;

  /// Whether the site takes one more image.
  bool canAdd(SiteSettings site) =>
      site.imagesAllowed && count < site.maxImagesPerComment;

  /// Inserts a placeholder for an upload that has started, on a line of its
  /// own at the caret, and returns its id. As in the web editor, whose upload
  /// is a block: the text before the caret stays above, the rest goes on the
  /// line after, where the caret then is. So each image is a paragraph of its
  /// own when sent.
  String begin() {
    final id = 'u${_next++}';
    final selection = _editor.selection;
    var at = selection.start;
    if (selection.end > at) {
      _editor.replaceText(
        at,
        selection.end - at,
        '',
        TextSelection.collapsed(offset: at),
      );
    }
    if (!_atLineStart(at)) {
      _editor.replaceText(at, 0, '\n', TextSelection.collapsed(offset: at + 1));
      at++;
    }
    // The line break first: an image never shares its line, even for a
    // moment (the editor would split it off itself).
    _editor.replaceText(at, 0, '\n', TextSelection.collapsed(offset: at + 1));
    // Only now: each edit checks that the known uploads are still there.
    _uploads[id] = UploadState.pending;
    _editor.replaceText(
      at,
      0,
      uploadEmbedFor(id),
      TextSelection.collapsed(offset: at + 2),
    );
    notifyListeners();
    return id;
  }

  bool _atLineStart(int offset) {
    if (offset == 0) return true;
    return _editor.document.queryChild(offset).offset == 0;
  }

  /// Replaces the placeholder with the uploaded image (linked to its
  /// original, as the server stores uploads).
  void complete(String id, UploadedImage image) {
    final offset = _offsetOf(id);
    _uploads.remove(id);
    if (offset != null) {
      _editor.replaceText(
        offset,
        1,
        imageEmbedFor(image.displayUrl, href: image.originalUrl),
        null,
      );
    }
    notifyListeners();
  }

  /// Marks the upload failed; it blocks Post until removed.
  void fail(String id) {
    if (!_uploads.containsKey(id)) return;
    _uploads[id] = UploadState.failed;
    notifyListeners();
    // The placeholder redraws from its state.
    _editor.refresh();
  }

  /// Another attempt has started on a failed upload.
  void retrying(String id) {
    if (!_uploads.containsKey(id)) return;
    _uploads[id] = UploadState.pending;
    notifyListeners();
  }

  /// Removes a placeholder (a cancelled or failed upload).
  void remove(String id) {
    final offset = _offsetOf(id);
    if (offset != null) _deleteAt(offset);
    // Deleting it reported the removal; otherwise it was already gone.
    _uploads.remove(id);
    notifyListeners();
  }

  /// Removes an uploaded image from the comment by what it shows. The server
  /// keeps the file, as it does for every upload that is never posted.
  void removeImage(String source) {
    for (final (offset, embed) in _embeds()) {
      if (imageOf(embed)?.source == source) {
        _deleteAt(offset);
        notifyListeners();
        return;
      }
    }
  }

  /// Deletes the embed at [offset], and the line break after it when the
  /// embed had its line to itself, so no empty line is left where it was.
  void _deleteAt(int offset) {
    final line = _editor.document.queryChild(offset);
    final alone =
        line.offset == 0 && line.node != null && line.node!.length == 2;
    final length = alone ? 2 : 1;
    int moved(int at) => at > offset ? math.max(offset, at - length) : at;
    final selection = _editor.selection;
    _editor.replaceText(
      offset,
      length,
      '',
      selection.copyWith(
        baseOffset: moved(selection.baseOffset),
        extentOffset: moved(selection.extentOffset),
      ),
    );
  }

  int? _offsetOf(String id) {
    for (final (offset, embed) in _embeds()) {
      if (embed[uploadEmbed] == id) return offset;
    }
    return null;
  }

  /// Each embed's offset and data (`{type: value}`).
  Iterable<(int, Map<Object?, Object?>)> _embeds() sync* {
    var offset = 0;
    for (final op in _editor.document.toDelta().toList()) {
      final data = op.data;
      if (data is Map) yield (offset, data);
      offset += op.length!;
    }
  }

  void _sync() {
    if (_uploads.isEmpty) return;
    final present = {
      for (final (_, embed) in _embeds())
        if (embed[uploadEmbed] case final String id) id,
    };
    final gone = _uploads.keys.where((id) => !present.contains(id)).toList();
    if (gone.isEmpty) return;
    for (final id in gone) {
      _uploads.remove(id);
      onRemoved?.call(id);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _editor.removeListener(_sync);
    super.dispose();
  }
}
