import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/exness_pairs.dart';
import '../data/hyperliquid_client.dart';
import '../models/large_order.dart';
import '../services/money_format.dart';
import '../services/notification_service.dart';

typedef Moneyish = MoneyFormat;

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

  double minUsd = 75000;
  bool notificationsOn = true;
  bool watching = false;
  bool loading = false;
  String? error;
  DateTime? lastSync;
  int coveredPairs = 0;

  List<LargeOrder> get orders {
    final list = _orders.values.toList()
      ..sort((a, b) => b.displayUsd.compareTo(a.displayUsd));
    return list;
  }

  List<PairVolumeStat> get pairStats {
    final flow = <String, PairVolumeStat>{
      for (final pair in ExnessPairs.allPairs)
        pair: PairVolumeStat(pair: pair, buyUsd: 0, sellUsd: 0, dayVolumeUsd: 0),
    };
    for (final market in _marketVolumes) {
      final prior = flow[market.pair];
      flow[market.pair] = PairVolumeStat(
        pair: market.pair,
        buyUsd: prior?.buyUsd ?? 0,
        sellUsd: prior?.sellUsd ?? 0,
        dayVolumeUsd: market.dayVolumeUsd,
      );
    }
    for (final order in _orders.values) {
      final prior = flow[order.pair] ??
          PairVolumeStat(
            pair: order.pair,
            buyUsd: 0,
            sellUsd: 0,
            dayVolumeUsd: 0,
          );
      flow[order.pair] = PairVolumeStat(
        pair: order.pair,
        buyUsd: prior.buyUsd + (order.isBuy ? order.displayUsd : 0),
        sellUsd: prior.sellUsd + (!order.isBuy ? order.displayUsd : 0),
        dayVolumeUsd: prior.dayVolumeUsd,
      );
    }
    final list = flow.values.toList()
      ..sort((a, b) {
        final ta = a.dayVolumeUsd + a.totalFlow;
        final tb = b.dayVolumeUsd + b.totalFlow;
        if (tb != ta) return tb.compareTo(ta);
        return a.pair.compareTo(b.pair);
      });
    return list;
  }

  List<PairVolumeStat> get activePairStats =>
      pairStats.where((row) => row.dayVolumeUsd > 0 || row.totalFlow > 0).toList();

  List<FocusAlert> get focusAlerts {
    final rows = activePairStats.take(12).toList();
    if (rows.isEmpty) {
      return ExnessPairs.allPairs.take(12).map((pair) {
        return FocusAlert(
          pair: pair,
          direction: 'Neutral',
          dayVolumeUsd: 0,
          flowUsd: 0,
          reason: 'Waiting for live Exness volume',
        );
      }).toList();
    }
    return rows.map((row) {
      final direction = row.directionLabel;
      final reason = row.totalFlow > 0
          ? 'Large ${direction.toLowerCase()} walls with ${Moneyish.usd(row.dayVolumeUsd)} day volume'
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

  PairVolumeStat? get topPair {
    final active = activePairStats;
    return active.isEmpty ? null : active.first;
  }

  String get overallDirection {
    var buy = 0.0;
    var sell = 0.0;
    for (final row in activePairStats) {
      buy += row.buyUsd;
      sell += row.sellUsd;
    }
    if (buy <= 0 && sell <= 0) {
      final top = topPair;
      if (top == null) return 'Neutral';
      return top.directionLabel;
    }
    if (buy > sell) return 'Buy';
    if (sell > buy) return 'Sell';
    return 'Neutral';
  }

  String get situationLine {
    final when = lastSync;
    final stamp = when == null ? '—' : Moneyish.asOf(when);
    final top = topPair;
    if (top == null) {
      return 'As of $stamp, scanning all Exness pairs for large orders.';
    }
    final dir = overallDirection;
    return 'As of $stamp, situation is Focus $dir. '
        'Highest volume is ${top.pair} (${ExnessPairs.label(top.pair)}) '
        'at ${Moneyish.usd(top.dayVolumeUsd)} day volume'
        '${top.totalFlow > 0 ? ', large-order side ${top.directionLabel}' : ''}. '
        'Covering $coveredPairs live Exness markets.';
  }

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    minUsd = prefs.getDouble('minUsd') ?? 75000;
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
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => refresh());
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
      coveredPairs = activePairStats.length;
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
