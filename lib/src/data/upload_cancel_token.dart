import 'dart:async';

/// Cancels an image upload started with `ComntoClient.uploadImage`.
///
/// A cancelled upload fails with `ComntoErrorCode.cancelled`. If the server
/// already received the whole image, it keeps it.
final class UploadCancelToken {
  final _cancelled = Completer<void>();

  /// Whether [cancel] was called.
  bool get isCancelled => _cancelled.isCompleted;

  /// Completes when [cancel] is called.
  Future<void> get whenCancelled => _cancelled.future;

  /// Cancels the upload. Calling it again has no effect.
  void cancel() {
    if (!_cancelled.isCompleted) _cancelled.complete();
  }
}
