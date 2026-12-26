// Reporting a comment: reasons, details, result; internal.
// ignore_for_file: public_member_api_docs

import 'package:flutter/material.dart';

import '../data/errors.dart';
import '../data/models.dart';
import '../state/comments_controller.dart';
import '../strings/strings.dart';
import '../theming/icons.dart';
import '../theming/remote.dart';
import '../theming/sheet.dart';
import '../theming/tokens.dart';
import 'comments_scope.dart';
import 'comments_style.dart';
import 'list_parts.dart' show stateIconStroke;

/// Longest report details the server takes.
const reportDetailsMax = 250;

Future<void> showReportSheet(
  BuildContext context,
  CommentsScope scope,
  CommentNode node,
) => showComntoSheet<void>(
  context: context,
  style: scope.style.sheetStyle,
  builder: (_) => ReportSheet(
    style: scope.style,
    strings: scope.strings,
    onSend: (reason, details) => scope.controller.report(node, reason, details),
  ),
);

class ReportSheet extends StatefulWidget {
  const ReportSheet({
    super.key,
    required this.style,
    required this.strings,
    required this.onSend,
  });

  final CommentsStyle style;
  final ComntoStrings strings;
  final Future<void> Function(ReportReason reason, String? details) onSend;

  @override
  State<ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<ReportSheet> {
  ReportReason? _reason;
  final _details = TextEditingController();
  bool _sending = false;
  bool _sent = false;
  String? _error;

  void _pick(ReportReason? reason) => setState(() {
    _reason = reason;
    _error = null;
  });

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final strings = widget.strings;
    final reason = _reason;
    final details = _details.text.trim();
    if (reason == null) {
      setState(() => _error = strings.reportChooseReason);
      return;
    }
    if (reason == ReportReason.other && details.isEmpty) {
      setState(() => _error = strings.reportDetailsRequired);
      return;
    }
    if (details.runes.length > reportDetailsMax) {
      setState(() => _error = strings.reportDetailsTooLong);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.onSend(reason, details.isEmpty ? null : details);
      if (mounted) setState(() => _sent = true);
    } on ComntoException catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _message(ComntoException e) {
    final strings = widget.strings;
    return switch (e.code) {
      ComntoErrorCode.signInRequired => strings.signInNeeded,
      ComntoErrorCode.forbidden => strings.reportForbidden,
      ComntoErrorCode.reportDetailsRequired => strings.reportDetailsRequired,
      ComntoErrorCode.rateLimited => strings.reportRateLimited(e.retryAfter),
      ComntoErrorCode.network => strings.errorNetwork,
      ComntoErrorCode.banned => strings.errorBanned,
      ComntoErrorCode.accountNotAvailable => strings.errorAccountNotAvailable,
      ComntoErrorCode.notFound => strings.errorReplyGone,
      ComntoErrorCode.siteUsageExceeded => strings.errorUnavailable,
      _ => strings.errorGeneric,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.style;
    final sheet = s.sheetStyle;
    final strings = widget.strings;
    if (_sent) {
      return ComntoSheet(
        style: sheet,
        title: strings.reportTitle,
        closeLabel: strings.close,
        body: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            spacing: 16,
            children: [
              CommentsIconView(
                s.icons.done,
                size: s.stateIconSize,
                color: s.link,
                strokeWidth: stateIconStroke,
              ),
              Text(
                strings.reportThanks,
                textAlign: TextAlign.center,
                style: s.bodyText,
              ),
            ],
          ),
        ),
        actions: [
          ComntoSheetButton(
            style: sheet,
            label: strings.close,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      );
    }
    final error = _error;
    return ComntoSheet(
      style: sheet,
      title: strings.reportTitle,
      closeLabel: strings.cancel,
      onClose: _sending ? () {} : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (remoteNavigation(context))
            for (final reason in ReportReason.values)
              _RemoteReason(
                style: s,
                title: strings.reportReason(reason),
                text: strings.reportReasonText(reason),
                picked: _reason == reason,
                onPick: _sending ? null : () => _pick(reason),
              )
          else
            RadioGroup<ReportReason>(
              groupValue: _reason,
              onChanged: (r) => _sending ? null : _pick(r),
              child: Column(
                children: [
                  for (final reason in ReportReason.values)
                    RadioListTile<ReportReason>(
                      value: reason,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      activeColor: s.link,
                      title: Text(
                        strings.reportReason(reason),
                        style: s.sheetRowText
                            .copyWith(fontWeight: FontWeight.w500)
                            .merge(s.sheetRowTextStyle),
                      ),
                      subtitle: Text(
                        strings.reportReasonText(reason),
                        style: s.metaText,
                      ),
                    ),
                ],
              ),
            ),
          SizedBox(height: sheet.gap),
          RemoteEditGate(
            builder: (_, {required locked}) => TextField(
              readOnly: locked,
              controller: _details,
              enabled: !_sending,
              minLines: 2,
              maxLines: 4,
              maxLength: reportDetailsMax,
              style: s.bodyText,
              decoration: InputDecoration(
                hintText: _reason == ReportReason.other
                    ? strings.reportDetailsRequired
                    : strings.reportDetails,
              ),
            ),
          ),
          if (error != null)
            Text(error, style: s.metaText.copyWith(color: s.danger)),
        ],
      ),
      actions: [
        ComntoSheetButton(
          style: sheet,
          label: strings.report,
          busy: _sending,
          onPressed: _send,
        ),
      ],
    );
  }
}

/// A reason with a remote: one stop with the focus tint, picked with OK.
/// Flutter's radio group would take every arrow to change the choice (and
/// wrap from the last to the first), so nothing below it could be reached.
class _RemoteReason extends StatelessWidget {
  const _RemoteReason({
    required this.style,
    required this.title,
    required this.text,
    required this.picked,
    required this.onPick,
  });

  final CommentsStyle style;
  final String title;
  final String text;
  final bool picked;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final s = style;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: picked,
      child: FocusTintRow(
        tint: s.focusTint,
        radius: BorderRadius.circular(ComntoScale.radiusField),
        onActivate: onPick,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: ComntoScale.space2,
            vertical: ComntoScale.space2,
          ),
          child: Row(
            spacing: ComntoScale.space3,
            children: [
              _Dot(picked: picked, color: picked ? s.link : s.textMuted),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: s.sheetRowText
                          .copyWith(fontWeight: FontWeight.w500)
                          .merge(s.sheetRowTextStyle),
                    ),
                    Text(text, style: s.metaText),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.picked, required this.color});

  final bool picked;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: color, width: 2),
    ),
    alignment: Alignment.center,
    child: picked
        ? Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          )
        : null,
  );
}
