// Picking images for a comment and uploading them, one job per image; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../data/client.dart';
import '../data/errors.dart';
import '../data/models.dart';
import '../data/upload_cancel_token.dart';
import '../editor/composer_images.dart';
import 'image_prepare.dart';

/// A chosen image, read on demand.
typedef PickedCommentImage = Future<Uint8List> Function();

/// Replaces the system picker in tests; it is told how many images the comment
/// still has room for.
@visibleForTesting
Future<List<PickedCommentImage>> Function(int limit)? debugCommentImagePicker;

/// Replaces `prepareCommentImage` in tests.
@visibleForTesting
Future<Uint8List> Function(Uint8List source, int maxBytes)?
debugCommentImagePreparer;

/// Uploads that may run at once, as in the web widget.
const _maxConcurrent = 3;

/// Long enough for 2 MiB on a slow connection; this is for a stalled one.
const _uploadTimeout = Duration(seconds: 60);

enum UploadStage { waiting, preparing, uploading, failed }

/// One image on its way into the comment. Its placeholder in the editor listens
/// to it, so progress redraws only that.
class UploadJob extends ChangeNotifier {
  UploadJob(this.id, this._read);

  final String id;
  final PickedCommentImage _read;

  UploadStage _stage = UploadStage.waiting;
  UploadStage get stage => _stage;

  /// 0 to 1 while bytes go out; null while nothing can be measured (reading
  /// and preparing, and waiting for the server once all has been sent).
  double? _progress;
  double? get progress => _progress;

  /// The prepared image, as it is sent.
  Uint8List? _bytes;
  Uint8List? get bytes => _bytes;

  /// The file as picked, read at once so the editor shows it while it is
  /// prepared and sent.
  Future<Uint8List>? _source;
  Uint8List? _preview;
  Uint8List? get preview => _preview;

  ComntoException? _error;
  ComntoException? get error => _error;

  UploadCancelToken? _cancel;
  bool _dead = false;

  /// Worth another attempt: not when the file itself or the site refuses it.
  bool get canRetry => switch (_error?.code) {
    null ||
    ComntoErrorCode.imageTooLarge ||
    ComntoErrorCode.unsupportedImage ||
    ComntoErrorCode.imagesNotAllowed => false,
    _ => true,
  };

  void _set(UploadStage stage, {double? progress}) {
    if (_dead) return;
    _stage = stage;
    _progress = progress;
    notifyListeners();
  }

  void _stop() {
    _dead = true;
    _cancel?.cancel();
    _source = null;
    _preview = null;
    _bytes = null;
    dispose();
  }
}

class CommentImageUploader extends ChangeNotifier {
  CommentImageUploader({
    required this.client,
    required this.images,
    required this.settingsOf,
  }) {
    images.onRemoved = _removed;
  }

  final ComntoClient client;
  final ComposerImages images;
  final SiteSettings Function() settingsOf;

  final _jobs = <String, UploadJob>{};
  final _waiting = <UploadJob>[];
  int _active = 0;

  /// One at a time: decoding and encoding are the heavy part.
  Future<void> _preparing = Future.value();

  final _previews = <String, Uint8List>{};

  /// The local bytes of an image this draft uploaded, by what it shows.
  Uint8List? previewFor(String source) => _previews[source];

  /// The last pick wanted more images than fit, or the gallery could not open.
  bool _limitReached = false;
  bool get limitReached => _limitReached;
  bool _pickFailed = false;
  bool get pickFailed => _pickFailed;

  /// The gallery is open: the keyboard going away then is not the reader
  /// leaving the composer.
  bool get picking => _picking;
  bool _picking = false;

  UploadJob? job(String id) => _jobs[id];

  /// The first image that failed, whose reason the composer shows.
  UploadJob? get firstFailed {
    for (final job in _jobs.values) {
      if (job.stage == UploadStage.failed) return job;
    }
    return null;
  }

  void clearNotices() {
    if (!_limitReached && !_pickFailed) return;
    _limitReached = false;
    _pickFailed = false;
    notifyListeners();
  }

  /// Opens the gallery (the file dialog on the web) and starts on what comes
  /// back, up to what the comment has room for.
  Future<void> pick() async {
    _limitReached = false;
    _pickFailed = false;
    final settings = settingsOf();
    final room = settings.maxImagesPerComment - images.count;
    if (room <= 0) {
      _limitReached = true;
      notifyListeners();
      return;
    }
    notifyListeners();
    final List<PickedCommentImage> picked;
    _picking = true;
    try {
      picked =
          await (debugCommentImagePicker?.call(room) ?? _systemPicker(room));
    } on PlatformException catch (e) {
      // The gallery refused: no access, or it is already open.
      if (kDebugMode) debugPrint('Comnto: the image picker failed ($e).');
      if (e.code != 'already_active') {
        _pickFailed = true;
        notifyListeners();
      }
      return;
    } finally {
      _picking = false;
    }
    // The browser's file dialog cannot be limited, and time has passed.
    final fits = settingsOf().maxImagesPerComment - images.count;
    if (picked.length > fits) {
      _limitReached = true;
      notifyListeners();
    }
    picked.take(fits < 0 ? 0 : fits).forEach(_add);
  }

  static Future<List<PickedCommentImage>> _systemPicker(int limit) async {
    // Unchanged files, so that animated images stay animated; the resizing
    // the picker offers would keep the location in the file. No full metadata:
    // it is thrown away anyway, and on iOS it would ask for photo access.
    final picker = ImagePicker();
    final files = limit == 1
        ? [
            ?await picker.pickImage(
              source: ImageSource.gallery,
              requestFullMetadata: false,
            ),
          ]
        : await picker.pickMultiImage(limit: limit, requestFullMetadata: false);
    return [for (final file in files) file.readAsBytes];
  }

  void _add(PickedCommentImage read) {
    final id = images.begin();
    final job = UploadJob(id, read);
    final source = job._source = read();
    // A failed read is reported by the preparing that awaits it.
    unawaited(
      source.then((bytes) {
        if (job._dead) return;
        job._preview = bytes;
        job.notifyListeners();
      }, onError: (Object _) {}),
    );
    _jobs[id] = job;
    _waiting.add(job);
    _next();
  }

  void _next() {
    while (_active < _maxConcurrent && _waiting.isNotEmpty) {
      _active++;
      unawaited(
        _run(_waiting.removeAt(0)).whenComplete(() {
          _active--;
          _next();
        }),
      );
    }
  }

  Future<void> _run(UploadJob job) async {
    job._error = null;
    try {
      final bytes = job._bytes ?? await _prepare(job);
      if (job._dead) return;
      job._bytes = bytes;
      job._set(UploadStage.uploading, progress: 0);
      final uploaded = await _upload(job, bytes);
      if (job._dead) return;
      _jobs.remove(job.id);
      // The finished image shows from these bytes, not fetched again: the
      // prepared ones, at most the site's limit, not the picked original.
      _previews[uploaded.displayUrl] = bytes;
      images.complete(job.id, uploaded);
      job._stop();
    } on ComntoException catch (e) {
      if (job._dead || e.code == ComntoErrorCode.cancelled) return;
      _fail(job, e);
    } on Object catch (e) {
      // For example no trusted domain known yet (a StateError).
      if (kDebugMode) debugPrint('Comnto: the upload failed ($e).');
      if (!job._dead) {
        _fail(job, const ComntoException(ComntoErrorCode.unknown));
      }
    }
  }

  /// Waits for the images ahead of it.
  Future<Uint8List> _prepare(UploadJob job) {
    final done = Completer<Uint8List>();
    _preparing = _preparing.then((_) async {
      if (job._dead) {
        done.completeError(const ComntoException(ComntoErrorCode.cancelled));
        return;
      }
      job._set(UploadStage.preparing);
      try {
        final source = await (job._source ?? job._read());
        final max = settingsOf().maxImageBytes;
        final preparer = debugCommentImagePreparer;
        done.complete(
          await (preparer == null
              ? prepareCommentImage(source, maxBytes: max)
              : preparer(source, max)),
        );
      } on Object catch (e, stack) {
        done.completeError(e, stack);
      }
    });
    return done.future;
  }

  Future<UploadedImage> _upload(UploadJob job, Uint8List bytes) async {
    final cancel = job._cancel = UploadCancelToken();
    var stalled = false;
    final timer = Timer(_uploadTimeout, () {
      stalled = true;
      cancel.cancel();
    });
    try {
      return await client.uploadImage(
        bytes,
        cancelToken: cancel,
        onProgress: (sent, total) {
          // All sent is not done: the server still has to answer.
          final value = total == 0 ? 0.0 : sent / total;
          job._set(UploadStage.uploading, progress: value >= 1 ? null : value);
        },
      );
    } on ComntoException catch (e) {
      if (stalled && e.code == ComntoErrorCode.cancelled) {
        throw const ComntoException(ComntoErrorCode.network);
      }
      rethrow;
    } finally {
      timer.cancel();
    }
  }

  void _fail(UploadJob job, ComntoException error) {
    job._error = error;
    job._set(UploadStage.failed);
    images.fail(job.id);
  }

  /// Another attempt at a failed image, without preparing it again.
  void retry(String id) {
    final job = _jobs[id];
    if (job == null || job.stage != UploadStage.failed) return;
    images.retrying(id);
    job._set(UploadStage.waiting);
    _waiting.add(job);
    _next();
  }

  /// Its placeholder left the document (the ✕, a delete key, a discarded draft).
  void _removed(String id) {
    final job = _jobs.remove(id);
    if (job == null) return;
    _waiting.remove(job);
    job._stop();
  }

  @override
  void dispose() {
    images.onRemoved = null;
    for (final job in _jobs.values) {
      job._stop();
    }
    _jobs.clear();
    _waiting.clear();
    super.dispose();
  }
}
