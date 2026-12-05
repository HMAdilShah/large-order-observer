import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/exness_pairs.dart';
import '../data/hyperliquid_client.dart';
import '../models/large_order.dart';
import '../services/notification_service.dart';

class FocusAlert {
  const FocusAlert({
    required this.pair,
    required this.direction,
    required this.dayVolumeUsd,
    required this.flowUsd,
    required this.reason,
  });

  final String pair;
  final String direction;
  final double dayVolumeUsd;
  final double flowUsd;
  final String reason;
}

class ObserverController extends ChangeNotifier {
  ObserverController({
    HyperliquidClient? client,
    NotificationService? notifications,
  })  : _client = client ?? HyperliquidClient(),
        _notifications = notifications ?? NotificationService();

  final HyperliquidClient _client;
  final NotificationService _notifications;

  final Map<String, LargeOrder> _orders = {};
  final Set<String> _seenIds = {};
  List<PairVolumeStat> _marketVolumes = [];
  Timer? _timer;
  bool _primed = false;

  double minUsd = 100000;
  bool notificationsOn = true;
  bool watching = false;
  bool loading = false;
  String? error;
  DateTime? lastSync;

  List<LargeOrder> get orders {
    final list = _orders.values.toList()
      ..sort((a, b) => b.displayUsd.compareTo(a.displayUsd));
    return list;
  }

  List<PairVolumeStat> get pairStats {
    final flow = <String, PairVolumeStat>{};
    for (final order in _orders.values) {
      final prior = flow[order.pair];
      final buy = (prior?.buyUsd ?? 0) + (order.isBuy ? order.displayUsd : 0);
      final sell =
          (prior?.sellUsd ?? 0) + (!order.isBuy ? order.displayUsd : 0);
      final day = prior?.dayVolumeUsd ??
          _marketVolumes
              .where((m) => m.pair == order.pair)
              .map((m) => m.dayVolumeUsd)
              .firstOrNull ??
          0;
      flow[order.pair] = PairVolumeStat(
        pair: order.pair,
        buyUsd: buy,
        sellUsd: sell,
        dayVolumeUsd: day,
      );
    }
    for (final market in _marketVolumes) {
      flow.putIfAbsent(
        market.pair,
        () => PairVolumeStat(
          pair: market.pair,
          buyUsd: 0,
          sellUsd: 0,
          dayVolumeUsd: market.dayVolumeUsd,
        ),
      );
    }
    final list = flow.values.toList()
      ..sort((a, b) {
        final ta = a.dayVolumeUsd + a.totalFlow;
        final tb = b.dayVolumeUsd + b.totalFlow;
        return tb.compareTo(ta);
      });
    return list;
  }

  List<FocusAlert> get focusAlerts {
    final rows = pairStats.take(8).toList();
    return rows.map((row) {
      final direction = row.directionLabel;
      final reason = row.totalFlow > 0
          ? 'Large ${direction.toLowerCase()} walls ${row.totalFlow >= row.dayVolumeUsd ? 'lead the book' : 'with heavy day volume'}'
          : 'Highest Exness day volume right now';
      return FocusAlert(
        pair: row.pair,
        direction: direction,
        dayVolumeUsd: row.dayVolumeUsd,
        flowUsd: row.totalFlow,
        reason: reason,
      );
    }).toList();
  }

  PairVolumeStat? get topPair => pairStats.isEmpty ? null : pairStats.first;

  String get overallDirection {
    var buy = 0.0;
    var sell = 0.0;
    for (final row in pairStats) {
      buy += row.buyUsd;
      sell += row.sellUsd;
    }
    if (buy <= 0 && sell <= 0) {
      // Fall back to top volume pair's book if present.
      final top = topPair;
      if (top == null) return 'Neutral';
      return top.directionLabel;
    }
    if (buy > sell) return 'Buy';
    if (sell > buy) return 'Sell';
    return 'Neutral';
  }

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    minUsd = prefs.getDouble('minUsd') ?? 100000;
    notificationsOn = prefs.getBool('notificationsOn') ?? true;
    notifyListeners();
  }

  Future<void> saveSettings({double? minimumUsd, bool? notify}) async {
    final prefs = await SharedPreferences.getInstance();
    if (minimumUsd != null) {
      minUsd = minimumUsd;
      await prefs.setDouble('minUsd', minUsd);
    }
    if (notify != null) {
      notificationsOn = notify;
      await prefs.setBool('notificationsOn', notificationsOn);
      if (notificationsOn) await _notifications.requestPermission();
    }
    notifyListeners();
  }

  Future<void> start() async {
    if (watching) return;
    watching = true;
    if (notificationsOn) await _notifications.requestPermission();
    notifyListeners();
    await refresh();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 25), (_) => refresh());
  }

  void stop() {
    watching = false;
    _timer?.cancel();
    _timer = null;
    notifyListeners();
  }

  Future<void> refresh() async {
    if (loading) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final snap = await _client.fetchAutonomousFeed(minUsd: minUsd);
      _marketVolumes = snap.volumes;

      final live = <String>{};
      for (final order in snap.orders) {
        live.add(order.id);
        final isNew = !_seenIds.contains(order.id);
        _orders[order.id] = order;
        if (isNew) {
          _seenIds.add(order.id);
          if (_primed && watching && notificationsOn) {
            _notifications.showOrder(order);
          }
        }
      }
      _orders.removeWhere((id, _) => !live.contains(id));
      _primed = true;
      lastSync = DateTime.now();
    } catch (err) {
      error = 'Could not refresh market feed';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void ingestExternal(LargeOrder order) {
    final pair = ExnessPairs.of(order.pair) ?? ExnessPairs.of(order.sourceCoin);
    if (pair == null) return;
    final next = LargeOrder(
      id: order.id,
      pair: pair,
      sourceCoin: order.sourceCoin,
      side: order.side,
      price: order.price,
      sizeUsd: order.sizeUsd,
      filledUsd: order.filledUsd,
      at: order.at,
      exchange: order.exchange,
      status: order.status,
      source: order.source,
    );
    final isNew = !_seenIds.contains(next.id);
    _orders[next.id] = next;
    if (isNew) {
      _seenIds.add(next.id);
      if (notificationsOn && next.displayUsd >= minUsd) {
        _notifications.showOrder(next);
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _client.close();
    super.dispose();
  }
}
