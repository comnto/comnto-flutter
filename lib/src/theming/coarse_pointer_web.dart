// ignore_for_file: public_member_api_docs

import 'package:web/web.dart' as web;

/// Whether the browser's primary pointer is a finger: phones, tablets and
/// Chrome's device emulation, but not a touch-screen laptop used with its mouse.
bool get browserPointerIsCoarse =>
    web.window.matchMedia('(pointer: coarse)').matches;
