import 'package:flutter/material.dart';

import 'language_picker.dart';
import 'settings.dart';

/// App bar buttons for the language picker and the theme, so they can be
/// switched without leaving a screen.
List<Widget> quickToggles(ExampleSettings settings) => [
  LanguagePicker(
    settings: settings,
    builder: (context, open) => Tooltip(
      message: 'Language',
      child: TextButton(
        onPressed: open,
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        child: Text(settings.language.shortCode),
      ),
    ),
  ),
  IconButton(
    tooltip: 'Theme',
    onPressed: () => settings.setDark(!settings.dark),
    icon: Icon(settings.dark ? Icons.light_mode : Icons.dark_mode),
  ),
];
