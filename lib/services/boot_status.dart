import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';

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
      globalContext.callMethod(
        'looSetBootStatus'.toJS,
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
      globalContext.setProperty('looAppReady'.toJS, true.toJS);
      globalContext.callMethod('looHideBoot'.toJS);
    } catch (_) {}
  }
}
