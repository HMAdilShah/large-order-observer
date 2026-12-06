import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import '../models/large_order.dart';
import 'money_format.dart';

class NotificationService {
  bool _allowed = false;

  bool get allowed => _allowed;

  Future<bool> requestPermission() async {
    if (!kIsWeb) return false;
    try {
      final permission = web.Notification.permission;
      if (permission == 'granted') {
        _allowed = true;
        return true;
      }
      final result = await web.Notification.requestPermission().toDart;
      _allowed = result.toDart == 'granted';
      return _allowed;
    } catch (_) {
      _allowed = false;
      return false;
    }
  }

  void showOrder(LargeOrder order) {
    if (!_allowed || !kIsWeb) return;
    final side = order.isBuy ? 'BUY' : 'SELL';
    final title = '${order.pair} $side';
    final body =
        '${MoneyFormat.usd(order.displayUsd)} · ${MoneyFormat.price(order.price)} · ${order.exchange}';
    try {
      web.Notification(
        title,
        web.NotificationOptions(body: body, tag: order.id),
      );
    } catch (_) {}
  }

  void showAction({
    required String side,
    required String pair,
    required String grade,
    required int confidence,
  }) {
    if (!_allowed || !kIsWeb) return;
    try {
      web.Notification(
        'TAKE $side · $pair',
        web.NotificationOptions(
          body: 'Grade $grade · $confidence% conviction · action to do now',
          tag: 'take-$side-$pair',
        ),
      );
    } catch (_) {}
  }
}
