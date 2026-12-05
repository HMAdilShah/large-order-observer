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

  static const _holdMs = 3 * 60 * 1000;
  static const _flipMargin = 1.2;

  final HyperliquidClient _client;
  final NotificationService _notifications;

  final Map<String, LargeOrder> _orders = {};
  final Set<String> _seenIds = {};
  final Map<String, String> _pairSideHold = {};
  final Map<String, int> _pairSideSince = {};
  List<PairVolumeStat> _marketVolumes = [];
  Timer? _timer;
  bool _primed = false;

  double minUsd = 50000;
  bool notificationsOn = true;
  bool watching = false;
  bool loading = false;
  String? error;
  DateTime? lastSync;
  int coveredPairs = 0;

  String _focusSide = 'Neutral';
  String _focusPair = '';
  int _focusSince = 0;
  double _focusBuy = 0;
  double _focusSell = 0;
  Set<String> _focusOrderKeys = {};

  String get focusSide => _focusSide;
  String get focusPair => _focusPair;
  DateTime? get focusSince =>
      _focusSince > 0 ? DateTime.fromMillisecondsSinceEpoch(_focusSince) : null;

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
    final list = flow.values.map((row) {
      return PairVolumeStat(
        pair: row.pair,
        buyUsd: row.buyUsd,
        sellUsd: row.sellUsd,
        dayVolumeUsd: row.dayVolumeUsd,
        heldSide: _pairSideHold[row.pair] ?? row.directionLabel,
      );
    }).toList()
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
    final ranked = [...activePairStats]..sort((a, b) {
      final aScore = a.dayVolumeUsd + a.totalFlow * 1.4;
      final bScore = b.dayVolumeUsd + b.totalFlow * 1.4;
      return bScore.compareTo(aScore);
    });
    final rows = ranked.take(12).toList();
    if (rows.isEmpty) {
      return ExnessPairs.allPairs.take(12).map((pair) {
        return FocusAlert(
          pair: pair,
          direction: 'Neutral',
          dayVolumeUsd: 0,
          flowUsd: 0,
          reason: 'Waiting',
        );
      }).toList();
    }
    return rows.map((row) {
      return FocusAlert(
        pair: row.pair,
        direction: row.heldSide ?? row.directionLabel,
        dayVolumeUsd: row.dayVolumeUsd,
        flowUsd: row.totalFlow,
        reason: 'Large buy/sell orders',
      );
    }).toList();
  }

  PairVolumeStat? get topPair {
    if (_focusPair.isNotEmpty) {
      for (final row in pairStats) {
        if (row.pair == _focusPair) return row;
      }
    }
    final active = activePairStats;
    return active.isEmpty ? null : active.first;
  }

  String get overallDirection => _focusSide;

  String get situationLine {
    final when = lastSync;
    final stamp = when == null ? '—' : Moneyish.asOf(when);
    final held =
        focusSince == null ? '' : ' · held since ${Moneyish.clock(focusSince!)}';
    if (_focusPair.isEmpty) return 'As of $stamp · scanning Exness books';
    return 'As of $stamp · Focus $_focusSide on $_focusPair$held · '
        'Buy ${Moneyish.usd(_focusBuy)} / Sell ${Moneyish.usd(_focusSell)} · '
        '$coveredPairs live';
  }

  void _syncPairHolds(List<PairVolumeStat> rows) {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final row in rows) {
      final buy = row.buyUsd;
      final sell = row.sellUsd;
      if (buy <= 0 && sell <= 0) continue;
      final clearBuy = buy > sell * _flipMargin;
      final clearSell = sell > buy * _flipMargin;
      final raw = clearBuy
          ? 'Buy'
          : clearSell
              ? 'Sell'
              : buy > sell
                  ? 'Buy'
                  : sell > buy
                      ? 'Sell'
                      : 'Neutral';
      final held = _pairSideHold[row.pair];
      final since = _pairSideSince[row.pair] ?? 0;
      if (held == null || held == 'Neutral') {
        if (raw != 'Neutral') {
          _pairSideHold[row.pair] = raw;
          _pairSideSince[row.pair] = now;
        }
        continue;
      }
      if (raw == held || raw == 'Neutral') continue;
      final otherStronger =
          held == 'Buy' ? sell > buy * _flipMargin : buy > sell * _flipMargin;
      if (otherStronger && now - since >= _holdMs) {
        _pairSideHold[row.pair] = raw;
        _pairSideSince[row.pair] = now;
      }
    }
  }

  void _updateFocusLatch(List<PairVolumeStat> ranked) {
    final now = DateTime.now().millisecondsSinceEpoch;
    var buy = 0.0;
    var sell = 0.0;
    for (final order in _orders.values) {
      if (order.isBuy) {
        buy += order.displayUsd;
      } else {
        sell += order.displayUsd;
      }
    }
    final keys = _orders.keys.toSet();
    final freshKeys = keys.difference(_focusOrderKeys);
    final lead = ranked.isEmpty ? null : ranked.first;
    final rawSide = buy > sell
        ? 'Buy'
        : sell > buy
            ? 'Sell'
            : 'Neutral';

    if (_focusSide == 'Neutral' || _focusPair.isEmpty) {
      if (rawSide != 'Neutral' && lead != null) {
        _focusSide = rawSide;
        _focusPair = lead.pair;
        _focusSince = now;
      }
      _focusBuy = buy;
      _focusSell = sell;
      _focusOrderKeys = keys;
      return;
    }

    if (lead != null && lead.pair != _focusPair) {
      final current = ranked.where((r) => r.pair == _focusPair).firstOrNull;
      final currentScore =
          (current?.dayVolumeUsd ?? 0) + (current?.totalFlow ?? 0);
      final leadScore = lead.dayVolumeUsd + lead.totalFlow;
      if (leadScore > currentScore * _flipMargin && now - _focusSince >= _holdMs) {
        _focusPair = lead.pair;
        _focusSince = now;
      }
    }

    final opposite = _focusSide == 'Buy' ? 'Sell' : 'Buy';
    final oppositeUsd = opposite == 'Buy' ? buy : sell;
    final currentUsd = _focusSide == 'Buy' ? buy : sell;
    final canFlip = freshKeys.isNotEmpty &&
        oppositeUsd > currentUsd &&
        oppositeUsd > currentUsd * _flipMargin;
    if (canFlip && now - _focusSince >= _holdMs) {
      _focusSide = opposite;
      _focusSince = now;
    }

    _focusBuy = buy;
    _focusSell = sell;
    _focusOrderKeys = keys;
  }

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    minUsd = prefs.getDouble('minUsd') ?? 50000;
    notificationsOn = prefs.getBool('notificationsOn') ?? true;
    _focusSide = prefs.getString('focusSide') ?? 'Neutral';
    _focusPair = prefs.getString('focusPair') ?? '';
    _focusSince = prefs.getInt('focusSince') ?? 0;
    if (_focusPair.isNotEmpty && ExnessPairs.of(_focusPair) == null) {
      _focusSide = 'Neutral';
      _focusPair = '';
      _focusSince = 0;
    }
    notifyListeners();
  }

  Future<void> _persistFocus() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('focusSide', _focusSide);
    await prefs.setString('focusPair', _focusPair);
    await prefs.setInt('focusSince', _focusSince);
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
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => refresh());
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

      final rawRows = _rawPairStats();
      _syncPairHolds(rawRows);
      final ranked = [...rawRows]..sort((a, b) {
        final ta = a.dayVolumeUsd + a.totalFlow;
        final tb = b.dayVolumeUsd + b.totalFlow;
        return tb.compareTo(ta);
      });
      final active = ranked
          .where((row) => row.dayVolumeUsd > 0 || row.totalFlow > 0)
          .toList();
      coveredPairs = active.length;
      _updateFocusLatch(active);
      await _persistFocus();
      _primed = true;
      lastSync = DateTime.now();
    } catch (err) {
      error = 'Could not refresh market feed';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  List<PairVolumeStat> _rawPairStats() {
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
    return flow.values.toList();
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
    final rawRows = _rawPairStats();
    _syncPairHolds(rawRows);
    final ranked = [...rawRows]..sort((a, b) {
      final ta = a.dayVolumeUsd + a.totalFlow;
      final tb = b.dayVolumeUsd + b.totalFlow;
      return tb.compareTo(ta);
    });
    _updateFocusLatch(
      ranked.where((row) => row.dayVolumeUsd > 0 || row.totalFlow > 0).toList(),
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _client.close();
    super.dispose();
  }
}
