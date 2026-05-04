// Full-screen viewer for a comment's images; internal, not exported.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../strings/strings.dart';
import '../theming/icons.dart';
import '../theming/tokens.dart';
import 'document.dart';
import 'image_saver.dart';

/// The hero tag that links an image in a comment to the same image in the
/// viewer: this very image, not an equal one elsewhere on the screen.
@immutable
class CommentImageHeroTag {
  const CommentImageHeroTag(this.image);

  final ImageInline image;

  @override
  bool operator ==(Object other) =>
      other is CommentImageHeroTag && identical(other.image, image);

  @override
  int get hashCode => identityHashCode(image);
}

/// Opens the images of a comment, starting at `index`. Hosts can replace it.
typedef CommentImageHandler =
    void Function(BuildContext context, List<ImageInline> images, int index);

/// Shows `images` full screen over the whole app, starting at `index`, in
/// [strings] (null: the ambient locale's).
Future<void> showCommentImageViewer(
  BuildContext context,
  List<ImageInline> images,
  int index, {
  CommentsIcons icons = const CommentsIcons(),
  ComntoStrings? strings,
  ImageProvider Function(Uri src)? thumbnailFor,
}) {
  final resolved = strings ?? ComntoStrings.of(context);
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      // Not opaque: dragging down fades the black away over the comment.
      opaque: false,
      pageBuilder: (_, _, _) => CommentImageViewer(
        images: images,
        initialIndex: index,
        strings: resolved,
        icons: icons,
        thumbnailFor: thumbnailFor,
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

/// Pinch (in any direction) or double-tap to zoom, drag to pan, swipe sideways between images,
/// drag up or down (or the close button, or Escape) to close. Arrow keys and, on
/// the web, arrow buttons move between images. The button at the top end
/// shares the original (Android, iOS) or downloads it (web).
class CommentImageViewer extends StatefulWidget {
  const CommentImageViewer({
    super.key,
    required this.images,
    required this.initialIndex,
    required this.strings,
    this.icons = const CommentsIcons(),
    this.thumbnailFor,
    @visibleForTesting this.imageFor = networkImageFor,
    @visibleForTesting this.saveImage = saveCommentImage,
    @visibleForTesting this.downloads = imageSaveDownloads,
  });

  final List<ImageInline> images;
  final int initialIndex;
  final ComntoStrings strings;
  final CommentsIcons icons;

  /// The thumbnail (`src`) exactly as the comment showed it, so the viewer
  /// opens on it from the image cache. Null: [imageFor] capped to the screen.
  final ImageProvider Function(Uri src)? thumbnailFor;

  /// Where an image's pixels come from (tests feed their own).
  final ImageProvider Function(Uri url) imageFor;

  /// Shares or downloads an original (tests feed their own).
  final CommentImageSaver saveImage;

  /// Download (web) rather than share: the icon, label and failure text.
  final bool downloads;

  @override
  State<CommentImageViewer> createState() => _CommentImageViewerState();
}

class _CommentImageViewerState extends State<CommentImageViewer>
    with SingleTickerProviderStateMixin {
  late final _pages = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;
  bool _zoomed = false;
  bool _saving = false;

  /// Fingers on the screen. From the second one until all are lifted, the
  /// drag to close and the swipe between images are off, so a pinch in any
  /// direction zooms instead of moving the image.
  final _fingers = <int>{};
  bool _pinching = false;

  void _fingerDown(PointerDownEvent e) {
    _fingers.add(e.pointer);
    if (_fingers.length > 1 && !_pinching) setState(() => _pinching = true);
  }

  void _fingerUp(PointerEvent e) {
    _fingers.remove(e.pointer);
    if (_fingers.isEmpty && _pinching) setState(() => _pinching = false);
  }

  final _messenger = GlobalKey<ScaffoldMessengerState>();

  /// How far the image has been dragged up (negative) or down to close.
  double _drag = 0;
  late final AnimationController _dragBack =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 180),
      )..addListener(
        () => setState(() => _drag = _dragFrom * (1 - _dragBack.value)),
      );
  double _dragFrom = 0;

  static const _closeDistance = 120.0;
  static const _closeVelocity = 800.0;

  @override
  void initState() {
    super.initState();
    // Create the controller now: first created in dispose(), it looks up a
    // deactivated ancestor, which Flutter 3.44 asserts against.
    _dragBack;
  }

  @override
  void dispose() {
    _pages.dispose();
    _dragBack.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).maybePop();

  void _go(int delta) {
    final target = _index + delta;
    if (target < 0 || target >= widget.images.length || _zoomed) return;
    _pages.animateToPage(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  Future<void> _save(Rect? origin) async {
    setState(() => _saving = true);
    final result = await widget.saveImage(
      widget.images[_index].original,
      origin: origin,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (result == ImageSaveResult.failed) {
      final strings = widget.strings;
      _messenger.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            widget.downloads
                ? strings.viewerDownloadFailed
                : strings.viewerShareFailed,
          ),
        ),
      );
    }
  }

  Widget _saveButton() {
    final strings = widget.strings;
    return Builder(
      builder: (context) => IconButton(
        color: Colors.white,
        disabledColor: Colors.white,
        tooltip: widget.downloads ? strings.viewerDownload : strings.share,
        iconSize: ComntoScale.iconMenu,
        icon: _saving
            ? const SizedBox.square(
                dimension: ComntoScale.iconMenu,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : CommentsIconView(
                widget.downloads ? widget.icons.download : widget.icons.share,
              ),
        onPressed: _saving
            ? null
            : () {
                // Where the share sheet points from on iPad.
                final box = context.findRenderObject() as RenderBox?;
                final origin = box != null && box.hasSize
                    ? box.localToGlobal(Offset.zero) & box.size
                    : null;
                unawaited(_save(origin));
              },
      ),
    );
  }

  void _onDragUpdate(DragUpdateDetails d) {
    _dragBack.stop();
    setState(() => _drag += d.delta.dy);
  }

  void _onDragEnd(DragEndDetails d) {
    final velocity = d.primaryVelocity ?? 0;
    // Far enough, or flung away (not back towards the middle).
    if (_drag.abs() > _closeDistance ||
        (velocity.abs() > _closeVelocity && velocity.sign == _drag.sign)) {
      _close();
      return;
    }
    _dragFrom = _drag;
    _dragBack.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.images.length;
    // The black fades as the image moves away, to clear at 3× the close
    // distance.
    final fade = (1 - _drag.abs() / (_closeDistance * 3)).clamp(0.0, 1.0);
    final strings = widget.strings;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _close,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _go(Directionality.of(context) == TextDirection.rtl ? 1 : -1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _go(Directionality.of(context) == TextDirection.rtl ? -1 : 1),
      },
      child: Focus(
        autofocus: true,
        // Its own messenger: the app's would show behind this route.
        child: ScaffoldMessenger(
          key: _messenger,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            resizeToAvoidBottomInset: false,
            body: Material(
              color: Colors.black.withValues(alpha: fade),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Listener(
                    onPointerDown: _fingerDown,
                    onPointerUp: _fingerUp,
                    onPointerCancel: _fingerUp,
                    child: GestureDetector(
                      onVerticalDragUpdate: _zoomed || _pinching
                          ? null
                          : _onDragUpdate,
                      onVerticalDragEnd: _zoomed || _pinching
                          ? null
                          : _onDragEnd,
                      child: Transform.translate(
                        offset: Offset(0, _drag),
                        child: ScrollConfiguration(
                          // Mouse and trackpad can swipe too (web, desktop).
                          behavior: ScrollConfiguration.of(context).copyWith(
                            dragDevices: PointerDeviceKind.values.toSet(),
                          ),
                          child: PageView.builder(
                            controller: _pages,
                            physics: _zoomed || _pinching
                                ? const NeverScrollableScrollPhysics()
                                : const PageScrollPhysics(),
                            itemCount: count,
                            onPageChanged: (i) => setState(() {
                              _index = i;
                              _zoomed = false;
                            }),
                            itemBuilder: (context, i) => _ViewerPage(
                              image: widget.images[i],
                              strings: strings,
                              icons: widget.icons,
                              imageFor: widget.imageFor,
                              thumbnailFor: widget.thumbnailFor,
                              onZoomChanged: (zoomed) {
                                if (i == _index && zoomed != _zoomed) {
                                  setState(() => _zoomed = zoomed);
                                }
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SafeArea(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: const EdgeInsets.all(ComntoScale.space1),
                        child: Row(
                          children: [
                            IconButton(
                              color: Colors.white,
                              iconSize: ComntoScale.iconMenu,
                              tooltip: strings.close,
                              icon: CommentsIconView(widget.icons.close),
                              onPressed: _close,
                            ),
                            if (count > 1)
                              Text(
                                '${_index + 1} / $count',
                                semanticsLabel: strings.viewerPosition(
                                  _index + 1,
                                  count,
                                ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: ComntoScale.textBody,
                                ),
                              ),
                            const Spacer(),
                            _saveButton(),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (kIsWeb && count > 1) ...[
                    _arrow(
                      AlignmentDirectional.centerStart,
                      widget.icons.previous,
                      strings.viewerPrevious,
                      _index > 0 ? () => _go(-1) : null,
                    ),
                    _arrow(
                      AlignmentDirectional.centerEnd,
                      widget.icons.next,
                      strings.viewerNext,
                      _index < count - 1 ? () => _go(1) : null,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _arrow(
    AlignmentDirectional alignment,
    CommentsIcon icon,
    String tooltip,
    VoidCallback? onPressed,
  ) => SafeArea(
    child: Align(
      alignment: alignment,
      child: IconButton(
        color: Colors.white,
        disabledColor: Colors.white24,
        iconSize: ComntoScale.iconTool,
        tooltip: tooltip,
        // The chevrons flip with the reading direction.
        icon: CommentsIconView(icon),
        onPressed: onPressed,
      ),
    ),
  );
}

class _ViewerPage extends StatefulWidget {
  const _ViewerPage({
    required this.image,
    required this.strings,
    required this.icons,
    required this.imageFor,
    required this.thumbnailFor,
    required this.onZoomChanged,
  });

  final ImageInline image;
  final ComntoStrings strings;
  final CommentsIcons icons;
  final ImageProvider Function(Uri url) imageFor;
  final ImageProvider Function(Uri src)? thumbnailFor;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<_ViewerPage>
    with SingleTickerProviderStateMixin {
  final _transform = TransformationController();
  late final _zoom = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  Animation<Matrix4>? _zoomAnimation;
  Offset _doubleTapAt = Offset.zero;
  bool _zoomed = false;

  /// The original's first frame is on screen (fading in, or done).
  bool _originalShown = false;

  /// The original could not be loaded: the spinner goes, the thumbnail stays.
  bool _originalFailed = false;

  /// The original is fully opaque, so the thumbnail under it can go (it
  /// would show through a transparent original).
  bool _thumbnailGone = false;

  static const _doubleTapScale = 2.5;
  static const _fadeIn = Duration(milliseconds: 150);

  @override
  void initState() {
    super.initState();
    _transform.addListener(_onTransform);
    _zoom.addListener(() {
      final a = _zoomAnimation;
      if (a != null) _transform.value = a.value;
    });
  }

  @override
  void dispose() {
    _transform.dispose();
    _zoom.dispose();
    super.dispose();
  }

  void _onTransform() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed == _zoomed) return;
    _zoomed = zoomed;
    widget.onZoomChanged(zoomed);
  }

  void _toggleZoom() {
    final Matrix4 target;
    if (_zoomed) {
      target = Matrix4.identity();
    } else {
      final p = _doubleTapAt;
      // Scale around the tapped point.
      // Built by hand: works with the vector_math of every Flutter we support.
      target = Matrix4.diagonal3Values(_doubleTapScale, _doubleTapScale, 1)
        ..setTranslationRaw(
          -p.dx * (_doubleTapScale - 1),
          -p.dy * (_doubleTapScale - 1),
          0,
        );
    }
    _zoomAnimation = Matrix4Tween(
      begin: _transform.value,
      end: target,
    ).animate(CurvedAnimation(parent: _zoom, curve: Curves.easeOut));
    _zoom.forward(from: 0);
  }

  void _onOriginalFrame({required bool immediate}) {
    if (_originalShown) return;
    // After this frame: frameBuilder runs during build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _originalShown = true;
        // Already in the cache: shown at once, no fade.
        if (immediate) _thumbnailGone = true;
      });
    });
  }

  void _onOriginalError() {
    if (_originalFailed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _originalFailed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.image;
    final single = image.original == image.src;
    final thumbnail = Image(
      image:
          widget.thumbnailFor?.call(image.src) ??
          _capped(context, widget.imageFor(image.src)),
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      // With no separate original, this is the one the spinner waits for.
      frameBuilder: single
          ? (_, child, frame, sync) {
              if (sync || frame != null) _onOriginalFrame(immediate: sync);
              return child;
            }
          : null,
      errorBuilder: (_, _, _) {
        if (single) _onOriginalError();
        return Center(
          child: CommentsIconView(
            widget.icons.image,
            size: ComntoScale.iconTool,
            color: Colors.white54,
          ),
        );
      },
    );
    // The thumbnail stays underneath; the original is laid over it in the
    // same box and fades in once its first frame is decoded. Its subtree
    // never changes shape (always the fade around the image), so the image
    // is not rebuilt when the frame arrives (on the web that would be a new
    // <img> element, blank for a frame). If the original fails, the
    // thumbnail stays.
    final Widget picture = single
        ? thumbnail
        : Stack(
            fit: StackFit.expand,
            children: [
              Opacity(opacity: _thumbnailGone ? 0 : 1, child: thumbnail),
              Image(
                image: _capped(context, widget.imageFor(image.original)),
                fit: BoxFit.contain,
                excludeFromSemantics: true,
                frameBuilder: (_, child, frame, sync) {
                  final ready = sync || frame != null;
                  if (ready) _onOriginalFrame(immediate: sync);
                  return AnimatedOpacity(
                    opacity: _originalShown || sync ? 1 : 0,
                    duration: sync ? Duration.zero : _fadeIn,
                    onEnd: () {
                      if (mounted && _originalShown && !_thumbnailGone) {
                        setState(() => _thumbnailGone = true);
                      }
                    },
                    child: child,
                  );
                },
                errorBuilder: (_, _, _) {
                  _onOriginalError();
                  return const SizedBox.shrink();
                },
              ),
            ],
          );
    return Semantics(
      image: true,
      label: widget.strings.image,
      child: GestureDetector(
        onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
        onDoubleTap: _toggleZoom,
        child: Stack(
          fit: StackFit.expand,
          children: [
            InteractiveViewer(
              transformationController: _transform,
              maxScale: 5,
              child: Hero(
                tag: CommentImageHeroTag(image),
                child: SizedBox.expand(child: picture),
              ),
            ),
            if (!_originalShown && !_originalFailed)
              const IgnorePointer(
                child: Center(
                  child: SizedBox.square(
                    key: ValueKey('viewer-loading'),
                    dimension: ComntoScale.iconMenu,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// [image] decoded no larger than twice the screen, so a huge image cannot
/// take all memory, while zooming in stays sharp.
ImageProvider _capped(BuildContext context, ImageProvider image) {
  final view = View.of(context);
  final screen = view.physicalSize;
  final side = (screen.longestSide * 2).round();
  if (side <= 0) return image;
  return ResizeImage(
    image,
    width: side,
    height: side,
    policy: ResizeImagePolicy.fit,
  );
}

ImageProvider networkImageFor(Uri url) => NetworkImage(
  url.toString(),
  // Falls back to an <img> element on the web when the image host sends no
  // CORS headers.
  webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
);
