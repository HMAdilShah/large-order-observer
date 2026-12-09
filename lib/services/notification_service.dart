import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import '../models/large_order.dart';
import 'money_format.dart';

class NotificationService {
  bool _allowed = false;
  String? _lastDeniedHint;

  bool get allowed => _allowed;
  String? get deniedHint => _lastDeniedHint;

  Future<bool> requestPermission({bool forcePrompt = false}) async {
    if (!kIsWeb) return false;
    try {
      final permission = web.Notification.permission;
      if (permission == 'granted') {
        _allowed = true;
        _lastDeniedHint = null;
        return true;
      }
      if (permission == 'denied') {
        _allowed = false;
        _lastDeniedHint =
            'Browser blocked alerts — click the lock icon → allow Notifications.';
        return false;
      }
      if (!forcePrompt && permission != 'default') {
        _allowed = false;
        return false;
      }
      // Prefer JS bridge — more reliable with user-gesture timing on web.
      try {
        final raw = globalContext.callMethod('looRequestNotifyPermission'.toJS);
        final status = raw == null
            ? 'denied'
            : '${await (raw as JSPromise).toDart}';
        _allowed = status == 'granted';
      } catch (_) {
        final result = await web.Notification
            .requestPermission()
            .toDart
            .timeout(const Duration(seconds: 6));
        _allowed = result.toDart == 'granted';
      }
      if (!_allowed) {
        _lastDeniedHint =
            'Allow notifications when prompted — A+/TAKE alerts need them.';
      } else {
        _lastDeniedHint = null;
      }
      return _allowed;
    } catch (_) {
      _allowed = false;
      _lastDeniedHint = 'Could not open notification permission prompt.';
      return false;
    }
  }

  void showOrder(LargeOrder order) {
    final when = MoneyFormat.signalTime(order.at);
    _push(
      title: '${order.pair} ${order.isBuy ? 'BUY' : 'SELL'} FILL · $when',
      body:
          '$when · ${MoneyFormat.usd(order.displayUsd)} · ${MoneyFormat.price(order.price)} · ${order.exchange}',
      tag: 'order-${order.id}',
      urgent: false,
      flashTitle: false,
    );
  }

  void showAction({
    required String side,
    required String pair,
    required String grade,
    required int confidence,
  }) {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    _push(
      title: 'TAKE $side · $pair',
      body: 'Grade $grade · $confidence% · do this now',
      tag: 'take-$pair-$side-$stamp',
      urgent: true,
      flashTitle: true,
    );
  }

  void showAPlus({
    required String side,
    required String pair,
    required int confidence,
    required double buyUsd,
    required double sellUsd,
    String grade = 'A+',
  }) {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    _push(
      title: '$grade $side · $pair',
      body:
          '$confidence% · buy ${MoneyFormat.usd(buyUsd)} / sell ${MoneyFormat.usd(sellUsd)}',
      tag: 'apex-$pair-$side-$stamp',
      urgent: true,
      flashTitle: true,
    );
  }

  void flashTitle(String text, {int seconds = 24}) {
    if (!kIsWeb) return;
    try {
      globalContext.callMethod(
        'looFlashTitle'.toJS,
        text.toJS,
        seconds.toJS,
      );
    } catch (_) {}
  }

  void _push({
    required String title,
    required String body,
    required String tag,
    required bool urgent,
    required bool flashTitle,
  }) {
    if (!kIsWeb) return;
    try {
      if (web.Notification.permission == 'granted') {
        _allowed = true;
      }
    } catch (_) {}

    var sent = false;
    try {
      final result = globalContext.callMethod(
        'looNotify'.toJS,
        title.toJS,
        body.toJS,
        tag.toJS,
        urgent.toJS,
      );
      sent = result.dartify() == true;
    } catch (_) {
      sent = false;
    }

    if (!sent && _allowed) {
      try {
        web.Notification(
          title,
          web.NotificationOptions(
            body: body,
            tag: tag,
            requireInteraction: urgent,
          ),
        );
        sent = true;
      } catch (_) {}
    }

    if (flashTitle && urgent) {
      this.flashTitle(title, seconds: 30);
    }
  }
}
