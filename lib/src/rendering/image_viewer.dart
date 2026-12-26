// Full-screen viewer for a comment's images; internal, not exported.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../strings/strings.dart';
import '../theming/icons.dart';
import '../theming/tokens.dart';
import 'document.dart';
import 'image_saver.dart';

/// Images taller than this (width / height) are treated apart with a remote
/// ([NavigationMode.directional]): a comment shows them cut to this shape,
/// and the viewer opens them at a readable width to scroll through, since
/// fitted to the screen they would be a sliver and a remote cannot zoom by
/// pinching.
const remoteImageMinAspect = 1 / 3;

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
///
/// With a remote ([NavigationMode.directional]) there is nothing to focus:
/// OK zooms to 2× and back, the arrows pan while zoomed (stopping at the
/// image's edges) and move between images otherwise, and Back zooms out
/// first, then closes. An image taller than [remoteImageMinAspect] opens at a
/// readable width instead, scrolled with Up and Down. No close button (Back
/// is the way out on a TV) and no share button (a TV has nowhere to share
/// to, and a button that cannot be reached is worse than none).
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
  /// With a remote, Left and Right go round: past the last image is the
  /// first. The pages are then endless, each showing image `page % count`,
  /// so the step from the last to the first slides like any other. Fixed
  /// when the viewer opens; a phone keeps its ends.
  late final bool _loop = widget.images.length > 1 && _remote(context);
  late final _pages = PageController(
    initialPage: _loop
        ? widget.images.length * _loopRounds + widget.initialIndex
        : widget.initialIndex,
  );
  static const _loopRounds = 1000;

  /// The page shown; the same as [_index] unless [_loop].
  late int _at = _pages.initialPage;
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

  /// Each page's state, for the remote's keys.
  final _pageKeys = <int, GlobalKey<_ViewerPageState>>{};
  GlobalKey<_ViewerPageState> _pageKey(int i) =>
      _pageKeys.putIfAbsent(i, GlobalKey<_ViewerPageState>.new);
  _ViewerPageState? get _page => _pageKeys[_at]?.currentState;

  bool _remote(BuildContext context) =>
      MediaQuery.maybeNavigationModeOf(context) == NavigationMode.directional;

  /// A remote's keys; everything else goes on to the shortcuts.
  KeyEventResult _onRemoteKey(FocusNode node, KeyEvent event) {
    if (!_remote(context) || event is KeyUpEvent) return KeyEventResult.ignored;
    final page = _page;
    if (page == null) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.gameButtonA) {
      if (event is KeyDownEvent) page.remoteToggleZoom();
      return KeyEventResult.handled;
    }
    final (dx, dy) = switch (key) {
      LogicalKeyboardKey.arrowLeft => (-1, 0),
      LogicalKeyboardKey.arrowRight => (1, 0),
      LogicalKeyboardKey.arrowUp => (0, -1),
      LogicalKeyboardKey.arrowDown => (0, 1),
      _ => (0, 0),
    };
    if (dx == 0 && dy == 0) return KeyEventResult.ignored;
    if (page.tall) {
      if (dy != 0) page.remoteScroll(dy);
      if (dy != 0) return KeyEventResult.handled;
    } else if (_zoomed) {
      page.remotePan(dx, dy);
      return KeyEventResult.handled;
    }
    if (dy != 0) return KeyEventResult.handled;
    // Left and Right move between images. A held key stops at the end; a new
    // press goes round.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    _go(rtl ? -dx : dx, repeat: event is KeyRepeatEvent);
    return KeyEventResult.handled;
  }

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

  void _go(int delta, {bool repeat = false}) {
    final target = _index + delta;
    final past = target < 0 || target >= widget.images.length;
    if (_zoomed || (past && (!_loop || repeat))) return;
    _pages.animateToPage(
      _at + delta,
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
    final remote = _remote(context);
    return PopScope(
      // With a remote, Back zooms out before it closes.
      canPop: !(remote && _zoomed),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _page?.remoteZoomOut();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _close,
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _go(Directionality.of(context) == TextDirection.rtl ? 1 : -1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _go(Directionality.of(context) == TextDirection.rtl ? -1 : 1),
        },
        child: Focus(
          autofocus: true,
          onKeyEvent: _onRemoteKey,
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
                              itemCount: _loop ? null : count,
                              onPageChanged: (i) => setState(() {
                                _at = i;
                                _index = i % count;
                                _zoomed = false;
                              }),
                              itemBuilder: (context, i) => _ViewerPage(
                                key: _pageKey(i),
                                image: widget.images[i % count],
                                strings: strings,
                                icons: widget.icons,
                                imageFor: widget.imageFor,
                                thumbnailFor: widget.thumbnailFor,
                                onZoomChanged: (zoomed) {
                                  if (i == _at && zoomed != _zoomed) {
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
                          padding: EdgeInsets.all(
                            remote ? ComntoScale.space4 : ComntoScale.space1,
                          ),
                          child: Row(
                            children: [
                              if (!remote)
                                IconButton(
                                  color: Colors.white,
                                  iconSize: ComntoScale.iconMenu,
                                  tooltip: strings.close,
                                  icon: CommentsIconView(widget.icons.close),
                                  onPressed: _close,
                                )
                              else
                                const SizedBox(
                                  width: ComntoScale.space3,
                                  height: kMinInteractiveDimension,
                                ),
                              if (count > 1)
                                Text(
                                  '${_index + 1} / $count',
                                  semanticsLabel: strings.viewerPosition(
                                    _index + 1,
                                    count,
                                  ),
                                  style: remote
                                      ? _remoteCounter
                                      : const TextStyle(
                                          color: Colors.white,
                                          fontSize: ComntoScale.textBody,
                                        ),
                                ),
                              const Spacer(),
                              if (!remote) _saveButton(),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (kIsWeb && count > 1 && !remote) ...[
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
    super.key,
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
  static const _remoteScale = 2.0;
  static const _fadeIn = Duration(milliseconds: 150);

  final _scroll = ScrollController();

  /// The image's shape (width / height), once its thumbnail is known.
  double? _aspect;
  ImageStream? _shapeStream;
  ImageStreamListener? _shapeListener;

  bool get _remote =>
      MediaQuery.maybeNavigationModeOf(context) == NavigationMode.directional;

  /// With a remote: taller than [remoteImageMinAspect], so shown at a
  /// readable width and scrolled rather than fitted and zoomed.
  bool get tall {
    final aspect = _aspect;
    return _remote && aspect != null && aspect < remoteImageMinAspect;
  }

  /// The thumbnail, shown until the original is in; set in
  /// [didChangeDependencies].
  late ImageProvider _thumbnailProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _thumbnailProvider =
        widget.thumbnailFor?.call(widget.image.src) ??
        _capped(context, widget.imageFor(widget.image.src));
    final stream = _thumbnailProvider.resolve(
      createLocalImageConfiguration(context),
    );
    if (stream.key == _shapeStream?.key) return;
    _unwatchShape();
    _shapeStream = stream;
    // Already decoded (the comment showed it), this is called at once, so
    // the first frame already has the right layout for the hero.
    _shapeListener = ImageStreamListener((info, _) {
      final aspect = info.image.width / info.image.height;
      if (aspect != _aspect && mounted) setState(() => _aspect = aspect);
    });
    stream.addListener(_shapeListener!);
  }

  void _unwatchShape() {
    final listener = _shapeListener;
    if (listener != null) _shapeStream?.removeListener(listener);
    _shapeStream = null;
    _shapeListener = null;
  }

  /// The viewport this page fills (the page's own size).
  Size get _viewport =>
      (context.findRenderObject() as RenderBox?)?.size ?? Size.zero;

  /// Where a contained image sits inside the viewport, unzoomed.
  Rect _imageRect(Size viewport) {
    final aspect = _aspect;
    if (aspect == null || viewport.isEmpty) return Offset.zero & viewport;
    var width = viewport.width;
    var height = width / aspect;
    if (height > viewport.height) {
      height = viewport.height;
      width = height * aspect;
    }
    return Rect.fromCenter(
      center: viewport.center(Offset.zero),
      width: width,
      height: height,
    );
  }

  /// [scale] and translation clamped so the image never leaves a gap at an
  /// edge it could fill; an axis it cannot fill is centred.
  Matrix4 _clamped(double scale, double tx, double ty) {
    final viewport = _viewport;
    final image = _imageRect(viewport);
    double clamp(double t, double start, double extent, double screen) {
      final scaled = extent * scale;
      if (scaled <= screen) return (screen - scaled) / 2 - start * scale;
      return t.clamp(screen - (start + extent) * scale, -start * scale);
    }

    return Matrix4.diagonal3Values(scale, scale, 1)..setTranslationRaw(
      clamp(tx, image.left, image.width, viewport.width),
      clamp(ty, image.top, image.height, viewport.height),
      0,
    );
  }

  void _animateTo(Matrix4 target, {Duration? duration}) {
    _zoom.duration = duration ?? const Duration(milliseconds: 220);
    _zoomAnimation = Matrix4Tween(
      begin: _transform.value,
      end: target,
    ).animate(CurvedAnimation(parent: _zoom, curve: Curves.easeOut));
    _zoom.forward(from: 0);
  }

  /// OK: 2× around the middle, or back. Nothing on a tall image, which is
  /// already at a readable width.
  void remoteToggleZoom() {
    if (tall) return;
    if (_zoomed) {
      remoteZoomOut();
      return;
    }
    final viewport = _viewport;
    const s = _remoteScale;
    _animateTo(
      _clamped(
        s,
        -viewport.width * (s - 1) / 2,
        -viewport.height * (s - 1) / 2,
      ),
    );
  }

  void remoteZoomOut() => _animateTo(Matrix4.identity());

  /// An arrow while zoomed: a fifth of the screen that way, up to the edge.
  void remotePan(int dx, int dy) {
    final m = _transform.value;
    final scale = m.getMaxScaleOnAxis();
    final t = m.getTranslation();
    final viewport = _viewport;
    _animateTo(
      _clamped(
        scale,
        t.x - dx * viewport.width / 5,
        t.y - dy * viewport.height / 5,
      ),
      duration: const Duration(milliseconds: 150),
    );
  }

  /// Up or Down on a tall image: most of a screen, so a line read at the
  /// bottom is still in view at the top.
  void remoteScroll(int dy) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final target = (position.pixels + dy * position.viewportDimension * 0.6)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    unawaited(
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      ),
    );
  }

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
    _unwatchShape();
    _scroll.dispose();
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
    _animateTo(target);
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
    final tall = this.tall;
    final thumbnail = Image(
      image: _thumbnailProvider,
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
                image: tall
                    ? _cappedWidth(context, widget.imageFor(image.original))
                    : _capped(context, widget.imageFor(image.original)),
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
    if (tall) {
      return Semantics(
        image: true,
        label: widget.strings.image,
        child: _tallPage(picture),
      );
    }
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

  /// A tall image at a readable width from its top, scrolled by Up and
  /// Down; the hero is the whole image, so it lands at the top.
  Widget _tallPage(Widget picture) => LayoutBuilder(
    builder: (context, constraints) {
      final width = _readableWidth(constraints.biggest);
      return SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.symmetric(vertical: kMinInteractiveDimension),
        child: Center(
          child: SizedBox(
            width: width,
            height: width / _aspect!,
            child: Hero(tag: CommentImageHeroTag(widget.image), child: picture),
          ),
        ),
      );
    },
  );
}

/// The column a tall image is read in: as wide as the screen is high, the
/// shape of a phone screenshot shown large; the screen's width if narrower.
double _readableWidth(Size screen) => math.min(screen.width, screen.height);

/// [image] decoded at the readable width, and no taller than 8192 pixels (a
/// size most GPUs take as one texture), so a very long image stays a single
/// picture.
ImageProvider _cappedWidth(BuildContext context, ImageProvider image) {
  final screen = MediaQuery.sizeOf(context);
  final dpr = MediaQuery.devicePixelRatioOf(context);
  return ResizeImage(
    image,
    width: (_readableWidth(screen) * dpr).round().clamp(1, 8192),
    height: 8192,
    policy: ResizeImagePolicy.fit,
  );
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

/// Read from across a room over any picture, with no badge covering it: larger
/// and bolder, with a tight dark edge and a wide soft shadow, so it holds
/// even on white.
const _remoteCounter = TextStyle(
  color: Colors.white,
  fontSize: ComntoScale.textTitle,
  fontWeight: FontWeight.w600,
  shadows: [
    Shadow(color: Color(0xE6000000), blurRadius: 1, offset: Offset(0, 1)),
    Shadow(color: Color(0x99000000), blurRadius: 3),
    Shadow(color: Color(0x66000000), blurRadius: 12),
  ],
);

ImageProvider networkImageFor(Uri url) => NetworkImage(
  url.toString(),
  // Falls back to an <img> element on the web when the image host sends no
  // CORS headers.
  webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
);
