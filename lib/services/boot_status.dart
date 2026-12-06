import 'dart:js_interop';

import 'package:flutter/foundation.dart';

@JS('looSetBootStatus')
external void _looSetBootStatus(
  JSString step,
  JSString detail,
  JSNumber percent,
  JSNumber etaSec,
);

@JS('looHideBoot')
external void _looHideBoot();

@JS('looAppReady')
external set _looAppReady(JSBoolean value);

/// Bridges Dart load progress into the HTML splash + in-app status strip.
class BootStatus {
  BootStatus._();

  static void set({
    required String step,
    required String detail,
    required double percent,
    required double etaSec,
  }) {
    if (!kIsWeb) return;
    try {
      _looSetBootStatus(
        step.toJS,
        detail.toJS,
        percent.toJS,
        etaSec.toJS,
      );
    } catch (_) {}
  }

  static void hideSplash() {
    if (!kIsWeb) return;
    try {
      _looAppReady = true.toJS;
      _looHideBoot();
    } catch (_) {}
  }
}
