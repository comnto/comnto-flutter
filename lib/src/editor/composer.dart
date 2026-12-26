// The comment composer: editor, toolbar, Post, the guest's name and the
// counter; or, collapsed, one row with its draft's last line; internal.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show Document, QuillEditorState;

import '../auth/callbacks.dart';
import '../data/client.dart';
import '../data/models.dart';
import '../rendering/comment_body.dart' show CommentTextDirection;
import '../state/composer_controller.dart';
import '../state/mentions.dart';
import '../state/sign_in_flow.dart';
import '../strings/strings.dart';
import '../theming/icons.dart';
import '../theming/remote.dart';
import '../theming/sheet.dart';
import '../theming/tokens.dart';
import '../uploads/comment_uploads.dart';
import '../widgets/sign_in.dart';
import 'comment_editor.dart';
import 'composer_style.dart';
import 'guest_sheet.dart';
import 'mention_picker.dart';
import 'quill_codec.dart';
import 'toolbar.dart';

class CommentComposer extends StatefulWidget {
  const CommentComposer({
    super.key,
    required this.client,
    required this.topic,
    this.settings,
    this.controller,
    this.replyTo,
    this.onPosted,
    this.direction = CommentTextDirection.auto,
    this.style,
    this.strings,
    this.pageTitle,
    this.pageUrl,
    this.pageDescription,
    this.autofocus = false,
    this.onSignInRequested,
    this.signInPrompt,
    this.disabledEditorTools = const {},
    this.allowImages = true,
    this.leading,
    this.mentionAvatar,
    this.collapsed = false,
    this.collapsedPill = true,
    this.onExpand,
    this.onDone,
    this.doneOnTapOutside = true,
  });

  final ComntoClient client;
  final String topic;

  /// Defaults to the client's last loaded settings.
  final SiteSettings? settings;

  /// Keeps the draft outside this widget (for example across a reply sheet
  /// being closed and opened). Created and disposed here when null.
  final ComposerController? controller;

  /// Reply mode: the reply is sent with this parent.
  final ComposerReplyTarget? replyTo;

  /// The created comment. Place it by its `parentId`: the server may attach
  /// a reply higher up than the comment answered.
  final ValueChanged<Comment>? onPosted;

  final CommentTextDirection direction;

  /// Defaults to [ComposerStyle.fromTheme].
  final ComposerStyle? style;

  /// Defaults to the ambient locale's strings.
  final ComntoStrings? strings;
  final String? pageTitle;
  final String? pageUrl;
  final String? pageDescription;
  final bool autofocus;

  /// The host's sign-in on an SSO-only site, as
  /// `ComntoComments.onSignInRequested`: a guest who may not post as a
  /// guest is asked to sign in the same way as everywhere in the comments.
  final CommentsSignInRequestedCallback? onSignInRequested;

  /// Asks the way the comments around this composer do; replaces the sign-in
  /// built from [onSignInRequested].
  final SignInPrompt? signInPrompt;

  /// Tools to hide on top of those the site's dashboard turned off. It cannot
  /// bring back a tool the dashboard turned off.
  final Set<EditorTool> disabledEditorTools;

  /// False hides the image button. True leaves it to the site's settings.
  final bool allowImages;

  /// Beside the editor, at its start, level with its first line (the user's
  /// avatar). The toolbar and the lines under it start where the editor does.
  final Widget? leading;

  /// The avatars in the mention list; none when null.
  final MentionAvatarBuilder? mentionAvatar;

  /// One row: [leading], the draft's last line, and Post. A tap on the line
  /// calls [onExpand].
  final bool collapsed;

  /// Collapsed, the line sits in a rounded field; false underlines it.
  final bool collapsedPill;
  final VoidCallback? onExpand;

  /// The reader is done for now: the keyboard went away, or they tapped
  /// outside the composer. Not while a sheet or the gallery is over it.
  final VoidCallback? onDone;

  /// Whether a tap outside counts for [onDone]; false where something else
  /// handles it (a sheet's barrier).
  final bool doneOnTapOutside;

  @override
  State<CommentComposer> createState() => _CommentComposerState();
}

class _CommentComposerState extends State<CommentComposer>
    with WidgetsBindingObserver {
  ComposerController? _own;
  ComposerController get _c => widget.controller ?? _own!;
  final _focus = FocusNode();
  final _quillKey = GlobalKey<QuillEditorState>();
  final _dropdown = OverlayPortalController();

  /// The `@query` the suggestions are for, and the one Escape closed.
  MentionQuery? _query;
  MentionQuery? _dismissed;
  List<MentionCandidate> _matches = const [];
  int _selected = 0;

  /// The draft and the topic's users, made once per draft: a new one on each
  /// build would subscribe again to a draft the list may have just disposed.
  Listenable get _changes {
    if (_changesOf != _c) {
      _changesOf = _c;
      _changesCache = Listenable.merge([_c, _c.mentions]);
    }
    return _changesCache!;
  }

  ComposerController? _changesOf;
  Listenable? _changesCache;

  /// The query the dropdown was last placed for, and where its caret is in
  /// the overlay. The caret's place can only be read once the editor is laid
  /// out, so a new query is placed after its frame.
  MentionQuery? _placedFor;
  Rect? _caret;
  bool _placing = false;

  void _placeDropdown() {
    if (_placing) return;
    _placing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _placing = false;
      final query = _query;
      if (!mounted || query == null) return;
      final render =
          _quillKey.currentState?.editableTextKey.currentState?.renderEditor;
      final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
      if (render == null || !render.attached || overlay is! RenderBox) return;
      final local = render.getLocalRectForCaret(
        TextPosition(offset: query.end),
      );
      setState(() {
        _placedFor = query;
        _caret = MatrixUtils.transformRect(
          render.getTransformTo(overlay),
          local,
        );
      });
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) _own = _create();
    _sync();
    _focus.addListener(_focusChanged);
    // Always shown; it draws nothing without suggestions.
    _dropdown.show();
    WidgetsBinding.instance.addObserver(this);
  }

  /// The keyboard's tallest height since it came up for this composer; 0
  /// while it is down.
  double _keyboardPeak = 0;

  /// The keyboard is sliding down and the composer was told; until it is
  /// down, the rest of the slide is not another leaving.
  bool _keyboardGoingAway = false;

  /// Where a press outside the composer started.
  Offset? _downOutside;

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    if (widget.collapsed) {
      _keyboardPeak = 0;
      _keyboardGoingAway = false;
      return;
    }
    final view = View.of(context);
    final height = view.viewInsets.bottom / view.devicePixelRatio;
    if (_keyboardGoingAway) {
      if (height == 0) _keyboardGoingAway = false;
    } else if (height > _keyboardPeak) {
      _keyboardPeak = height;
    } else if (height < _keyboardPeak - 1) {
      // The keyboard is on its way down: close at its first frame, as a tap
      // outside does, so both go together (as keyboard_detection on pub.dev
      // tells a hide). Flutter has no earlier sign; Android 11+ and iOS give
      // the height frame by frame. A keyboard that only shrinks (another
      // layout) closes it too; the draft stays.
      _keyboardPeak = 0;
      _keyboardGoingAway = height > 0;
      _done();
    }
  }

  /// Tells [CommentComposer.onDone], unless what took the keyboard or the tap
  /// is the composer's own: the gallery, or a sheet it opened. A tap waits a
  /// frame, so what it tapped acts first (the "Replying to" ✕ swaps the
  /// composer, and the old one then says nothing); the keyboard going does
  /// not, so the composer closes in step with it.
  void _done({bool afterFrame = false}) {
    final onDone = widget.onDone;
    if (onDone == null || widget.collapsed || _c.sending) return;
    if (_c.uploads.picking) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    if (!afterFrame) return onDone();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.collapsed) onDone();
    });
  }

  void _focusChanged() {
    // The topic's users load when a composer first takes focus, as in the web
    // widget, so they are there by the time `@` is typed.
    if (_focus.hasFocus && _c.mentionsOffered) {
      unawaited(_c.mentions.ensureLoaded());
    }
    if (mounted) setState(() {});
  }

  /// Finds the `@query` at the caret and what matches it; called on every
  /// build, which follows every edit and caret move.
  void _findMentions() {
    final c = _c;
    final query = c.mentionsOffered && !c.sending && _focus.hasFocus
        ? mentionQueryOf(c.editor)
        : null;
    if (query?.at != _query?.at) _dismissed = null;
    if (query?.text != _query?.text) _selected = 0;
    if (query != null && _query == null) {
      scheduleMicrotask(() => unawaited(c.mentions.ensureForMention()));
    }
    _query = query;
    _matches = query == null || query.at == _dismissed?.at
        ? const []
        : c.mentions.search(query.text);
    if (_selected >= _matches.length) _selected = 0;
  }

  void _pick(MentionCandidate who) {
    final query = _query;
    if (query == null) return;
    _c.insertMention(query, who);
  }

  /// Up, Down, Enter, Tab and Escape belong to the suggestions while they
  /// show, as in the web widget's list.
  KeyEventResult? _onKey(KeyEvent event) {
    if (_matches.isEmpty) return null;
    final key = event.logicalKey;
    final ours =
        key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.tab ||
        key == LogicalKeyboardKey.escape;
    if (!ours) return null;
    if (event is KeyUpEvent) return KeyEventResult.handled;
    final n = _matches.length;
    setState(() {
      if (key == LogicalKeyboardKey.arrowDown) {
        _selected = (_selected + 1) % n;
      } else if (key == LogicalKeyboardKey.arrowUp) {
        _selected = (_selected + n - 1) % n;
      } else if (key == LogicalKeyboardKey.escape) {
        _dismissed = _query;
      } else if (event is KeyDownEvent) {
        _pick(_matches[_selected]);
      }
    });
    return KeyEventResult.handled;
  }

  ComposerController _create() => ComposerController(
    client: widget.client,
    topic: widget.topic,
    settings: widget.settings,
    direction: widget.direction,
    replyTo: widget.replyTo,
    pageTitle: widget.pageTitle,
    pageUrl: widget.pageUrl,
    pageDescription: widget.pageDescription,
  );

  @override
  void didUpdateWidget(CommentComposer old) {
    super.didUpdateWidget(old);
    if (widget.controller != old.controller) {
      if (widget.controller != null) {
        _own?.dispose();
        _own = null;
      } else {
        _own ??= _create();
      }
    }
    _sync();
  }

  void _sync() {
    _c.signInPrompt = widget.signInPrompt ?? _askToSignIn;
    final settings = widget.settings;
    if (settings != null && settings != _c.settings) _c.settings = settings;
    if (widget.replyTo case final reply?) _c.replyTo = reply;
    _c.hostDisabledTools = widget.disabledEditorTools;
    if (_c.allowImages != widget.allowImages) {
      _c.allowImages = widget.allowImages;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focus.removeListener(_focusChanged);
    _own?.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<bool> _askToSignIn(CommentsAuthAction action) {
    if (!mounted) return Future.value(false);
    final style = widget.style ?? ComposerStyle.fromTheme(Theme.of(context));
    return SignInGate(
      client: widget.client,
      sheetStyle: style.sheetStyle,
      strings: widget.strings ?? ComntoStrings.of(context),
      onSignInRequested: widget.onSignInRequested,
    ).ask(context, action);
  }

  Future<void> _post(ComntoStrings strings) async {
    final c = _c;
    // Nothing is sent, and nothing asked first: the tap only says why.
    if (c.rejectIfEmpty()) return;
    if (c.guestMode) {
      await c.guest.ready;
      if (!mounted) return;
      if (c.needsGuestDetails && !await _askGuestDetails(forPost: true)) {
        return;
      }
    }
    final comment = await c.submit(strings);
    if (!mounted) return;
    if (comment != null) {
      widget.onPosted?.call(comment);
    } else if (c.nameError != null || c.emailError != null) {
      // The server refused the name or e-mail: fix them, then post again.
      if (await _askGuestDetails(
            forPost: true,
            nameError: c.nameError,
            emailError: c.emailError,
          ) &&
          mounted) {
        await _post(strings);
      }
    }
  }

  Future<bool> _askGuestDetails({
    required bool forPost,
    String? nameError,
    String? emailError,
  }) {
    final style = widget.style ?? ComposerStyle.fromTheme(Theme.of(context));
    return showGuestDetailsSheet(
      context,
      details: _c.guest,
      style: style.sheetStyle,
      strings: widget.strings ?? ComntoStrings.of(context),
      forPost: forPost,
      nameError: nameError,
      emailError: emailError,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style ?? ComposerStyle.fromTheme(Theme.of(context));
    final strings = widget.strings ?? ComntoStrings.of(context);
    return ComntoThemeScope(
      colors: style.colors,
      textTheme: style.sheetStyle.textTheme,
      fontFamily: style.fontFamily,
      fontFamilyFallback: style.fontFamilyFallback,
      child: _KeepInView(
        focus: _focus,
        child: ListenableBuilder(
          listenable: _changes,
          builder: (context, _) {
            final c = _c;
            if (widget.collapsed) return _collapsed(context, style, strings);
            final error = c.errorText(strings);
            final imagesNote = c.imagesNote(strings);
            _findMentions();
            // On touch and narrow screens the list sits above the field (in
            // the sheet, over the keyboard); with a mouse, at the caret.
            final listAbove = menusOpenAsSheets(context);
            final dropdown = !listAbove && _matches.isNotEmpty;
            if (dropdown && _placedFor != _query) _placeDropdown();
            // In the editor's tap region: a press on the list is not outside
            // the editor, which would drop its focus (quill does on a mouse
            // press, and on any press on a computer) and so close the list
            // before the click lands.
            final list = _matches.isEmpty
                ? null
                : TextFieldTapRegion(
                    child: MentionList(
                      // A new query starts at the top.
                      key: ValueKey(_query?.text),
                      candidates: _matches,
                      selected: _selected,
                      style: style,
                      onPick: _pick,
                      avatar: widget.mentionAvatar,
                      maxRows: listAbove
                          ? MentionList.sheetRows
                          : MentionList.dropdownRows,
                      // Above the field, at most half the room left beside
                      // the keyboard, so the field stays in view.
                      maxHeight: listAbove
                          ? _roomAbove(context) / 2
                          : double.infinity,
                    ),
                  );
            final field = OverlayPortal(
              controller: _dropdown,
              overlayChildBuilder: (context) =>
                  dropdown && _placedFor == _query && _caret != null
                  ? CustomSingleChildLayout(
                      delegate: _AtCaretLayout(_caret!),
                      child: MentionDropdown(style: style, child: list!),
                    )
                  : const SizedBox.shrink(),
              child: _EditorField(
                style: style,
                child: CommentEditor(
                  quillKey: _quillKey,
                  onKeyPressed: _onKey,
                  controller: c.editor,
                  focusNode: _focus,
                  style: style,
                  direction: widget.direction,
                  readOnly: c.sending,
                  autofocus: widget.autofocus,
                  placeholder: c.replyTo == null
                      ? strings.composerPlaceholder
                      : strings.composerReplyPlaceholder,
                  embedBuilder: _embedBuilder(style, strings),
                ),
              ),
            );
            final send = _SendButton(
              style: style,
              label: c.editing != null
                  ? strings.edit
                  : c.replyTo == null
                  ? strings.composerPost
                  : strings.reply,
              sendingLabel: strings.composerSending,
              sending: c.sending,
              empty: c.isEmpty,
              onPressed: c.canTapPost ? () => unawaited(_post(strings)) : null,
            );
            Widget toolbarRow({required bool narrow}) => CommentToolbar(
              controller: c.editor,
              style: style,
              strings: strings,
              editorFocus: _focus,
              enabled: !c.sending,
              narrow: narrow,
              onImage: c.imagesOffered
                  ? () => unawaited(c.uploads.pick())
                  : null,
              onMention: c.mentionsOffered ? c.startMention : null,
              closedEnd: _guestName(style, strings, narrow: narrow),
              end: [
                // The counter, past nine tenths of the limit, is level with
                // the button.
                if (c.showCounter)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: ComntoScale.space1,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: style.toolbarButtonSize,
                      ),
                      child: Center(
                        heightFactor: 1,
                        child: _Counter(
                          controller: c,
                          style: style,
                          strings: strings,
                        ),
                      ),
                    ),
                  ),
                send,
              ],
            );
            final message = error ?? imagesNote;
            final leading = widget.leading;
            // Where the editor starts, and the toolbar's buttons under it: the
            // first icon's edge, not its button's, lines up with the field.
            // Without a leading the field still starts that padding in, so
            // the first button stays inside the composer and takes taps.
            final hang = (style.toolbarButtonSize - style.toolbarIconSize) / 2;
            final start = leading == null
                ? hang
                : style.leadingSize + style.spacing;
            Widget underField(Widget child, {double shift = 0}) => Padding(
              padding: EdgeInsetsDirectional.only(
                start: math.max(0, start - shift),
              ),
              child: child,
            );

            final column = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Above the whole row, so nothing beside the editor moves.
                if (listAbove && list != null) ...[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: style.background,
                      borderRadius: style.borderRadius,
                      border: Border.all(color: style.borderColor),
                    ),
                    child: ClipRRect(
                      borderRadius: style.borderRadius,
                      child: list,
                    ),
                  ),
                  SizedBox(height: style.spacing),
                ],
                if (leading == null)
                  Padding(
                    padding: EdgeInsetsDirectional.only(start: start),
                    child: field,
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: style.spacing,
                    children: [
                      // Centred on the editor's first line.
                      SizedBox(
                        width: style.leadingSize,
                        height: _firstLineBand(context, style),
                        child: Center(child: leading),
                      ),
                      Expanded(child: field),
                    ],
                  ),
                SizedBox(height: style.spacing),
                LayoutBuilder(
                  builder: (context, box) {
                    // Little room: the tools start under the avatar, at the
                    // composer's edge, and spoiler joins the formatting.
                    final narrow = box.maxWidth < _narrowBelow;
                    return narrow
                        ? toolbarRow(narrow: true)
                        : underField(toolbarRow(narrow: false), shift: hang);
                  },
                ),
                if (message != null)
                  underField(
                    Padding(
                      padding: EdgeInsets.only(top: style.spacing / 2),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          message,
                          style: style.labelStyle.copyWith(
                            color: error != null || c.imagesNoteIsError
                                ? style.errorColor
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
            // A tap outside the composer, or its mention list, is the
            // reader leaving it; a drag (scrolling the list) is not.
            return widget.onDone == null || !widget.doneOnTapOutside
                ? column
                : TextFieldTapRegion(
                    onTapOutside: (event) => _downOutside = event.position,
                    onTapUpOutside: (event) {
                      final down = _downOutside;
                      _downOutside = null;
                      if (down != null &&
                          (event.position - down).distance < kTouchSlop) {
                        _done(afterFrame: true);
                      }
                    },
                    child: column,
                  );
          },
        ),
      ),
    );
  }

  /// Below this width the composer is narrow (phones under about 384, with
  /// the list's side padding): the tools start at its edge rather than under
  /// the field, and spoiler is only among the formatting tools, so that a
  /// guest's name still fits beside Post. See [CommentToolbar.narrow].
  static const _narrowBelow = 360.0;

  /// For a guest with saved details: the name they post as, a tap to change
  /// it. Only the name where room is short.
  Widget? _guestName(
    ComposerStyle style,
    ComntoStrings strings, {
    required bool narrow,
  }) {
    final c = _c;
    final guest = c.guestMode ? c.guest.saved : null;
    if (guest == null) return null;
    final name = guest.anonymous || guest.name.trim().isEmpty
        ? strings.commentAnonymous
        : guest.name.trim();
    // The sentence around the name, in this language's order: "As " here.
    final around = narrow
        ? const ['', '']
        : strings.guestPostingAsShort('\u0000').split('\u0000');
    return _GuestName(
      style: style,
      before: around.first,
      name: narrow ? name : _isolate(name),
      after: around.length > 1 ? around.last : '',
      tooltip: strings.guestChange,
      onPressed: c.sending
          ? null
          : () => unawaited(_askGuestDetails(forPost: false)),
    );
  }

  /// One row: the avatar, the draft's last line (a tap opens the composer),
  /// and Post.
  Widget _collapsed(
    BuildContext context,
    ComposerStyle style,
    ComntoStrings strings,
  ) {
    final c = _c;
    final line = draftLastLine(c.editor.document);
    final text = Text(
      line.isEmpty
          ? (c.replyTo == null
                ? strings.composerPlaceholder
                : strings.composerReplyPlaceholder)
          : line,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: line.isEmpty ? style.placeholderStyle : style.textStyle,
    );
    final height = style.editorMinHeight;
    final sheet = style.sheetStyle;
    // With a remote the focused field fills with the package's focus colour,
    // its text on it, as the comments' buttons do.
    Widget lit() => Container(
      constraints: BoxConstraints(minHeight: height),
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(horizontal: ComntoScale.space4),
      decoration: BoxDecoration(
        color: sheet.focusFill,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: sheet.onFocusFill),
        child: Text(
          text.data!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.style!.copyWith(color: sheet.onFocusFill),
        ),
      ),
    );
    final field = widget.collapsedPill
        ? Container(
            constraints: BoxConstraints(minHeight: height),
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsets.symmetric(horizontal: ComntoScale.space4),
            decoration: BoxDecoration(
              color: style.editorBackground,
              borderRadius: BorderRadius.circular(height / 2),
            ),
            child: text,
          )
        : Container(
            constraints: BoxConstraints(minHeight: height),
            alignment: AlignmentDirectional.centerStart,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: style.borderColor)),
            ),
            child: text,
          );
    final leading = widget.leading;
    return Row(
      spacing: style.spacing,
      children: [
        if (leading != null)
          SizedBox(
            width: style.leadingSize,
            child: Center(child: leading),
          ),
        Expanded(
          child: Semantics(
            button: true,
            child: FocusLit(
              builder: (context, focused) => InkWell(
                key: const ValueKey('composer-collapsed-draft'),
                onTap: widget.onExpand,
                borderRadius: BorderRadius.circular(height / 2),
                focusColor: remoteNavigation(context)
                    ? const Color(0x00000000)
                    : null,
                child: focused && remoteNavigation(context) ? lit() : field,
              ),
            ),
          ),
        ),
        _SendButton(
          buttonKey: const ValueKey('composer-collapsed-send'),
          style: style,
          label: c.editing != null
              ? strings.edit
              : c.replyTo == null
              ? strings.composerPost
              : strings.reply,
          sendingLabel: strings.composerSending,
          sending: c.sending,
          empty: c.isEmpty,
          onPressed: c.canTapPost ? () => unawaited(_post(strings)) : null,
        ),
      ],
    );
  }

  CommentEmbedBuilder _embedBuilder(ComposerStyle style, ComntoStrings s) {
    final images = defaultCommentEmbed(style);
    return (context, embed, {required inline}) {
      if (embed.type != uploadEmbed) {
        final source = imageOf(embed.toJson())?.source;
        if (source == null) return const SizedBox.shrink();
        final remove = _c.sending ? null : () => _c.images.removeImage(source);
        if (inline) {
          return _Removable(
            style: style,
            label: s.uploadRemove,
            onRemove: remove,
            child: images(context, embed, inline: true),
          );
        }
        final local = _c.uploads.previewFor(source);
        return EditorImageRow(
          image: local == null
              ? editorNetworkImage(source)
              : MemoryImage(local),
          style: style,
          overlay: [
            if (remove != null)
              PositionedDirectional(
                top: 0,
                end: 0,
                child: _CornerButton(
                  style: style,
                  label: s.uploadRemove,
                  onPressed: remove,
                ),
              ),
          ],
        );
      }
      final Object? id = embed.data;
      final job = id is String ? _c.uploads.job(id) : null;
      if (id is! String || job == null) return const SizedBox.shrink();
      return _UploadRow(
        job: job,
        style: style,
        strings: s,
        onRemove: () => _c.images.remove(id),
        onRetry: () => _c.uploads.retry(id),
      );
    };
  }
}

/// Places the dropdown under [caret] (in the overlay's coordinates), or above
/// it when there is no room below; inside the screen either way.
class _AtCaretLayout extends SingleChildLayoutDelegate {
  _AtCaretLayout(this.caret);

  final Rect caret;
  static const _gap = 8.0;

  /// As tall as the larger of the room below and above the caret.
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final below = constraints.maxHeight - caret.bottom - 2 * _gap;
    final above = caret.top - 2 * _gap;
    final room = below > above ? below : above;
    return constraints.loosen().copyWith(maxHeight: room < 0 ? 0 : room);
  }

  @override
  Offset getPositionForChild(Size size, Size child) {
    var left = caret.left;
    if (left + child.width > size.width - _gap) {
      left = size.width - child.width - _gap;
    }
    var top = caret.bottom + _gap;
    if (top + child.height > size.height - _gap) {
      top = caret.top - child.height - _gap;
    }
    return Offset(left < _gap ? _gap : left, top < _gap ? _gap : top);
  }

  @override
  bool shouldRelayout(_AtCaretLayout old) => old.caret != caret;
}

/// The editor's filled, borderless field.
class _EditorField extends StatelessWidget {
  const _EditorField({required this.style, required this.child});

  final ComposerStyle style;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: style.editorBackground,
      borderRadius: style.borderRadius,
    ),
    child: ClipRRect(borderRadius: style.borderRadius, child: child),
  );
}

/// The screen's height left beside the keyboard and the system bars.
double _roomAbove(BuildContext context) {
  final media = MediaQuery.of(context);
  return media.size.height -
      media.viewInsets.bottom -
      media.padding.top -
      media.padding.bottom;
}

/// The editor's first line with the field's padding above and below it, so
/// that what is centred in it is level with that line at any text size.
double _firstLineBand(BuildContext context, ComposerStyle style) {
  final text = style.textStyle;
  final size = MediaQuery.textScalerOf(context).scale(text.fontSize ?? 14);
  return style.editorPadding.top * 2 + size * (text.height ?? 1.2);
}

/// Scrolls the composer back into view when it takes focus and when the
/// keyboard comes up over it.
class _KeepInView extends StatefulWidget {
  const _KeepInView({required this.focus, required this.child});

  final FocusNode focus;
  final Widget child;

  @override
  State<_KeepInView> createState() => _KeepInViewState();
}

class _KeepInViewState extends State<_KeepInView> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.focus.addListener(_reveal);
  }

  @override
  void dispose() {
    widget.focus.removeListener(_reveal);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() => _reveal();

  void _reveal() {
    if (!widget.focus.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.focus.hasFocus) return;
      unawaited(
        Scrollable.ensureVisible(
          context,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The Post (or Reply) button at the end of the toolbar's row: a small pill
/// (36 high, as wide as it is high), muted while there is nothing to send. Its
/// tap target is the toolbar's 44 square, on every platform.
class _SendButton extends StatelessWidget {
  const _SendButton({
    this.buttonKey = const ValueKey('composer-send'),
    required this.style,
    required this.label,
    required this.sendingLabel,
    required this.sending,
    required this.empty,
    required this.onPressed,
  });

  final Key buttonKey;
  final ComposerStyle style;
  final String label;
  final String sendingLabel;
  final bool sending;

  /// Nothing written: the button looks and reads as disabled, but a tap still
  /// reaches [onPressed], which says why nothing is sent.
  final bool empty;
  final VoidCallback? onPressed;

  static const _size = Size.square(36);

  @override
  Widget build(BuildContext context) {
    final explains = empty && onPressed != null;
    var look = IconButton.styleFrom(
      backgroundColor: explains ? style.sendDisabledColor : style.sendColor,
      foregroundColor: explains ? style.onSendDisabledColor : style.onSendColor,
      // While sending the spinner keeps the button's own colours.
      disabledBackgroundColor: sending
          ? style.sendColor
          : style.sendDisabledColor,
      disabledForegroundColor: sending
          ? style.onSendColor
          : style.onSendDisabledColor,
      enabledMouseCursor: explains ? SystemMouseCursors.forbidden : null,
      minimumSize: _size,
      fixedSize: _size,
      shape: const StadiumBorder(),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    look = explains
        ? look.copyWith(
            overlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
          )
        : withHoverFill(look, style.sendHoverColor);
    Widget button = IconButton(
      key: buttonKey,
      tooltip: label,
      onPressed: onPressed,
      iconSize: ComntoScale.iconList,
      padding: EdgeInsets.zero,
      style: remoteFocusStyle(
        context,
        look,
        fill: style.sheetStyle.focusFill,
        onFill: style.sheetStyle.onFocusFill,
      ),
      icon: sending
          ? SizedBox.square(
              dimension: ComntoScale.iconList,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: style.onSendColor,
                semanticsLabel: sendingLabel,
              ),
            )
          : CommentsIconView(style.icons.send),
    );
    if (explains) {
      // Read out as disabled, as it looks; activating it still explains.
      button = Semantics(
        container: true,
        button: true,
        enabled: false,
        label: label,
        onTap: onPressed,
        excludeSemantics: true,
        child: button,
      );
    }
    // A tap target as tall as the tools beside it, around the smaller pill.
    return MouseRegion(
      cursor: explains ? SystemMouseCursors.forbidden : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onPressed,
        child: SizedBox.square(
          dimension: style.toolbarButtonSize,
          child: Center(child: button),
        ),
      ),
    );
  }
}

/// First-strong isolate: a name keeps its own direction inside a sentence.
String _isolate(String name) => '\u2068$name\u2069';

/// The last line of a draft with something on it, as plain text: mentions
/// as `@Name`, images left out.
String draftLastLine(Document document) {
  final text = StringBuffer();
  for (final op in document.toDelta().toList()) {
    final data = op.data;
    if (data is String) {
      text.write(data);
    } else if (data is Map) {
      final mention = data[mentionEmbed];
      if (mention is String) {
        final who = mentionOf({mentionEmbed: mention});
        if (who != null) text.write('@${who.label}');
      }
    }
  }
  final lines = text
      .toString()
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty);
  return lines.isEmpty ? '' : lines.last;
}

/// "As {name}" (the name bold) and a pencil, a tap to change it; shrinks
/// with an ellipsis.
class _GuestName extends StatelessWidget {
  const _GuestName({
    required this.style,
    required this.before,
    required this.name,
    required this.after,
    required this.tooltip,
    required this.onPressed,
  });

  final ComposerStyle style;
  final String before;
  final String name;
  final String after;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FocusLit(
    builder: (context, focused) =>
        _chip(context, lit: focused && remoteNavigation(context)),
  );

  /// [lit]: focused with a remote, in the package's focus colours.
  Widget _chip(BuildContext context, {required bool lit}) {
    final sheet = style.sheetStyle;
    final ink = lit ? sheet.onFocusFill : style.toolbarIconColor;
    // The name stands out; the words around it are quieter.
    final quiet = style.labelStyle.copyWith(color: ink);
    final strong = style.labelStyle.copyWith(
      color: lit ? sheet.onFocusFill : style.toolbarActiveColor,
      fontWeight: FontWeight.w600,
    );
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: InkWell(
          key: const ValueKey('guest-change'),
          onTap: onPressed,
          focusColor: remoteNavigation(context)
              ? const Color(0x00000000)
              : null,
          borderRadius: BorderRadius.circular(ComntoScale.tap / 2),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: style.toolbarButtonSize),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Container(
                constraints: const BoxConstraints(minHeight: 32),
                padding: const EdgeInsets.symmetric(
                  horizontal: ComntoScale.space3,
                  vertical: ComntoScale.space1,
                ),
                decoration: BoxDecoration(
                  color: lit ? sheet.focusFill : style.editorBackground,
                  borderRadius: BorderRadius.circular(ComntoScale.tap),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: ComntoScale.space1,
                  children: [
                    Flexible(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            if (before.isNotEmpty) TextSpan(text: before),
                            TextSpan(text: name, style: strong),
                            if (after.isNotEmpty) TextSpan(text: after),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: quiet,
                      ),
                    ),
                    CommentsIconView(
                      style.icons.accountSettings,
                      size: ComntoScale.textSmall,
                      color: ink,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter({
    required this.controller,
    required this.style,
    required this.strings,
  });

  final ComposerController controller;
  final ComposerStyle style;
  final ComntoStrings strings;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final color = c.overLimit
        ? style.errorColor
        : c.nearLimit
        ? style.warningColor
        : null;
    return Semantics(
      label: strings.composerCounterLabel(c.length, c.maxLength),
      excludeSemantics: true,
      child: Text(
        strings.composerCounter(c.length, c.maxLength),
        key: const ValueKey('composer-counter'),
        style: style.counterStyle.copyWith(color: color),
      ),
    );
  }
}

/// A small ✕ over the top end corner of an image in the editor.
class _Removable extends StatelessWidget {
  const _Removable({
    required this.style,
    required this.label,
    required this.onRemove,
    required this.child,
  });

  final ComposerStyle style;
  final String label;
  final VoidCallback? onRemove;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final onRemove = this.onRemove;
    return Stack(
      children: [
        child,
        if (onRemove != null)
          PositionedDirectional(
            top: 0,
            end: 0,
            child: _CornerButton(
              style: style,
              label: label,
              onPressed: onRemove,
            ),
          ),
      ],
    );
  }
}

class _CornerButton extends StatelessWidget {
  const _CornerButton({
    required this.style,
    required this.label,
    required this.onPressed,
  });

  final ComposerStyle style;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onPressed,
    // A small dark circle at the corner, inside a full-size tap target.
    iconSize: ComntoScale.iconList - 2 * ComntoScale.space1,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(
      width: ComntoScale.tap,
      height: ComntoScale.tap,
    ),
    style: remoteFocusStyle(
      context,
      IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      fill: style.sheetStyle.focusFill,
      onFill: style.sheetStyle.onFocusFill,
    ),
    icon: DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0x99000000),
        shape: BoxShape.circle,
      ),
      child: Padding(
        padding: const EdgeInsets.all(ComntoScale.space1),
        child: CommentsIconView(
          style.icons.close,
          color: const Color(0xFFFFFFFF),
        ),
      ),
    ),
  );
}

/// An image on its way, on its row: the picked image at once, dimmed under a
/// ring with its progress, and when it failed the way to try again. It can
/// always be removed. No file name or size: the image says what it is.
class _UploadRow extends StatelessWidget {
  const _UploadRow({
    required this.job,
    required this.style,
    required this.strings,
    required this.onRemove,
    required this.onRetry,
  });

  final UploadJob job;
  final ComposerStyle style;
  final ComntoStrings strings;
  final VoidCallback onRemove;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: job,
    builder: (context, _) {
      final failed = job.stage == UploadStage.failed;
      final bytes = job.preview ?? job.bytes;
      return KeyedSubtree(
        key: ValueKey('upload-${job.id}'),
        child: EditorImageRow(
          // Until the file is read, an empty image keeps the row's shape.
          image: bytes == null ? MemoryImage(_empty) : MemoryImage(bytes),
          style: style,
          failed: failed,
          overlay: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(ComntoScale.radiusField),
                child: ColoredBox(
                  color: const Color(0x66000000),
                  child: Center(child: failed ? _failure(context) : _ring()),
                ),
              ),
            ),
            PositionedDirectional(
              top: 0,
              end: 0,
              child: _CornerButton(
                style: style,
                label: strings.uploadRemove,
                onPressed: onRemove,
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _failure(BuildContext context) {
    const white = Color(0xFFFFFFFF);
    if (!job.canRetry) {
      return CommentsIconView(
        style.icons.failed,
        color: white,
        semanticLabel: strings.uploadFailed,
      );
    }
    return IconButton(
      tooltip: strings.uploadRetry,
      onPressed: onRetry,
      style: remoteFocusStyle(
        context,
        const ButtonStyle(),
        fill: style.sheetStyle.focusFill,
        onFill: style.sheetStyle.onFocusFill,
      ),
      icon: CommentsIconView(style.icons.retry, color: white),
    );
  }

  Widget _ring() {
    const white = Color(0xFFFFFFFF);
    final progress = job.progress;
    final percent = progress == null ? null : (progress * 100).round();
    return Semantics(
      label: percent == null
          ? strings.uploadPending
          : strings.uploadProgress(percent),
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: 40,
        child: Stack(
          alignment: Alignment.center,
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              strokeWidth: 2.5,
              value: progress,
              color: white,
              backgroundColor: const Color(0x40FFFFFF),
            ),
            if (percent != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: FittedBox(
                  child: Text(
                    '$percent',
                    key: ValueKey('upload-percent-${job.id}'),
                    style: style.labelStyle.copyWith(
                      color: white,
                      fontWeight: style.strongWeight,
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

/// A 1×1 transparent GIF: a valid image that draws nothing.
final _empty = Uint8List.fromList(const [
  0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x01, 0x00, 0x01, 0x00, 0x80, 0x00, //
  0x00, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0xFF, 0x21, 0xF9, 0x04, 0x01, 0x00, //
  0x00, 0x00, 0x00, 0x2C, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, //
  0x00, 0x02, 0x02, 0x44, 0x01, 0x00, 0x3B, //
]);
