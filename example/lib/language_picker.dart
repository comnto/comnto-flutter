// The package's sheet/dropdown helper is not exported publicly.
// ignore_for_file: implementation_imports

import 'dart:async';
import 'dart:math' as math;

import 'package:comnto/src/theming/sheet.dart';
import 'package:flutter/material.dart';

import 'languages.dart';
import 'settings.dart';

/// Opens a scrollable bottom sheet on narrow/touch screens and an anchored
/// dropdown on wide mouse screens, matching the package's `menusOpenAsSheets`.
class LanguagePicker extends StatelessWidget {
  const LanguagePicker({
    super.key,
    required this.settings,
    required this.builder,
  });

  final ExampleSettings settings;
  final Widget Function(BuildContext context, VoidCallback open) builder;

  Future<void> _openSheet(BuildContext context, AppLanguage current) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _LanguageSheet(selectedCode: current.code),
    );
    if (chosen != null) {
      await settings.setLanguage(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = settings.language;
    if (menusOpenAsSheets(context)) {
      return builder(context, () => unawaited(_openSheet(context, current)));
    }
    final maxHeight = math.min(400.0, MediaQuery.sizeOf(context).height * 0.6);
    final checkColor = Theme.of(context).colorScheme.primary;
    final boldText =
        (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
          fontWeight: FontWeight.w600,
        );
    return MenuAnchor(
      style: MenuStyle(
        maximumSize: WidgetStatePropertyAll(Size(260, maxHeight)),
      ),
      menuChildren: [
        for (final language in appLanguages)
          MenuItemButton(
            onPressed: () => unawaited(settings.setLanguage(language.code)),
            trailingIcon: language.code == current.code
                ? Icon(Icons.check, size: 18, color: checkColor)
                : null,
            style: language.code == current.code
                ? ButtonStyle(textStyle: WidgetStatePropertyAll(boldText))
                : null,
            child: Text(language.nativeName),
          ),
      ],
      builder: (context, controller, _) => builder(
        context,
        () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

class _LanguageSheet extends StatelessWidget {
  const _LanguageSheet({required this.selectedCode});

  final String selectedCode;

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.7;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              'Language',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: appLanguages.length,
              itemBuilder: (context, index) {
                final language = appLanguages[index];
                final selected = language.code == selectedCode;
                return ListTile(
                  title: Text(
                    language.nativeName,
                    style: selected
                        ? const TextStyle(fontWeight: FontWeight.w600)
                        : null,
                  ),
                  selected: selected,
                  trailing: selected ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.of(context).pop(language.code),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
