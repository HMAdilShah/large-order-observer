import 'dart:async';
import 'dart:js_interop';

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
            'Browser blocked alerts — enable Notifications for this site in the address bar.';
        return false;
      }
      // 'default' — ask (short timeout so desk never hangs).
      if (!forcePrompt && permission != 'default') {
        _allowed = false;
        return false;
      }
      final result = await web.Notification
          .requestPermission()
          .toDart
          .timeout(const Duration(seconds: 6));
      _allowed = result.toDart == 'granted';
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
    _push(
      title: '${order.pair} ${order.isBuy ? 'BUY' : 'SELL'}',
      body:
          '${MoneyFormat.usd(order.displayUsd)} · ${MoneyFormat.price(order.price)} · ${order.exchange}',
      tag: order.id,
      urgent: false,
    );
  }

  void showAction({
    required String side,
    required String pair,
    required String grade,
    required int confidence,
  }) {
    _push(
      title: 'TAKE $side · $pair',
      body: 'Grade $grade · $confidence% conviction · action to do now',
      tag: 'take-$side-$pair-${DateTime.now().millisecondsSinceEpoch ~/ 60000}',
      urgent: true,
    );
  }

  void showAPlus({
    required String side,
    required String pair,
    required int confidence,
    required double buyUsd,
    required double sellUsd,
  }) {
    _push(
      title: 'A+ $side · $pair',
      body:
          '$confidence% · buy ${MoneyFormat.usd(buyUsd)} / sell ${MoneyFormat.usd(sellUsd)}',
      tag: 'aplus-$pair-$side-${DateTime.now().millisecondsSinceEpoch ~/ 600000}',
      urgent: true,
    );
  }

  void _push({
    required String title,
    required String body,
    required String tag,
    required bool urgent,
  }) {
    if (!kIsWeb) return;
    // Re-check live permission in case user granted mid-session.
    try {
      if (web.Notification.permission == 'granted') {
        _allowed = true;
      }
    } catch (_) {}
    if (!_allowed) return;
    try {
      web.Notification(
        title,
        web.NotificationOptions(
          body: body,
          tag: tag,
          requireInteraction: urgent,
        ),
      );
    } catch (_) {
      try {
        web.Notification(
          title,
          web.NotificationOptions(body: body, tag: tag),
        );
      } catch (_) {}
    }
  }
}
