import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/exness_pairs.dart';
import '../data/hyperliquid_client.dart';
import '../models/large_order.dart';
import '../services/decision_engine.dart';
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
    required this.confidence,
    required this.grade,
  });

  final String pair;
  final String direction;
  final double dayVolumeUsd;
  final double flowUsd;
  final String reason;
  final int confidence;
  final String grade;
}

class ObserverController extends ChangeNotifier {
  ObserverController({
    HyperliquidClient? client,
    NotificationService? notifications,
  })  : _client = client ?? HyperliquidClient(),
        _notifications = notifications ?? NotificationService();

  static const _holdMs = DecisionEngine.holdMs;

  final HyperliquidClient _client;
  final NotificationService _notifications;

  final Map<String, LargeOrder> _orders = {};
  final Set<String> _seenIds = {};
  final Map<String, String> _pairSideHold = {};
  final Map<String, int> _pairSideSince = {};
  List<PairVolumeStat> _marketVolumes = [];
  List<String> _heldRank = [];
  int _heldRankSince = 0;
  List<String> _heldOrderRank = [];
  int _heldOrderRankSince = 0;
  String _viewFingerprint = '';
  Timer? _timer;
  bool _primed = false;
  bool _refreshing = false;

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
  int _focusConfidence = 0;
  String _focusGrade = 'WAIT';
  String _pendingSide = '';
  int _pendingCount = 0;

  String get focusSide => _focusSide;
  String get focusPair => _focusPair;
  int get focusConfidence => _focusConfidence;
  String get focusGrade => _focusGrade;
  bool get focusActionable => DecisionEngine.isActionable(_focusConfidence);
  DateTime? get focusSince =>
      _focusSince > 0 ? DateTime.fromMillisecondsSinceEpoch(_focusSince) : null;
  int get holdMinutes => (_holdMs / 60000).round();

  List<LargeOrder> get orders {
    final byId = {for (final order in _orders.values) order.id: order};
    final fresh = _orders.values.toList()
      ..sort((a, b) => b.displayUsd.compareTo(a.displayUsd));
    if (_heldOrderRank.isEmpty) return fresh;
    final out = <LargeOrder>[];
    final seen = <String>{};
    for (final id in _heldOrderRank) {
      final order = byId[id];
      if (order == null) continue;
      out.add(order);
      seen.add(id);
    }
    for (final order in fresh) {
      if (seen.add(order.id)) out.add(order);
    }
    return out;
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
        final ai = _heldRank.indexOf(a.pair);
        final bi = _heldRank.indexOf(b.pair);
        if (ai >= 0 || bi >= 0) {
          if (ai < 0) return 1;
          if (bi < 0) return -1;
          if (ai != bi) return ai.compareTo(bi);
        }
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
    final byPair = {for (final row in pairStats) row.pair: row};
    final keys = _heldRank.isNotEmpty
        ? _heldRank
        : activePairStats.take(8).map((row) => row.pair).toList();
    if (keys.isEmpty) {
      return ExnessPairs.allPairs.take(8).map((pair) {
        return FocusAlert(
          pair: pair,
          direction: 'Neutral',
          dayVolumeUsd: 0,
          flowUsd: 0,
          reason: 'Waiting for clear edge',
          confidence: 0,
          grade: 'WAIT',
        );
      }).toList();
    }
    return keys.map((pair) {
      final row = byPair[pair];
      final buy = row?.buyUsd ?? 0;
      final sell = row?.sellUsd ?? 0;
      final day = row?.dayVolumeUsd ?? 0;
      final direction = row?.heldSide ??
          DecisionEngine.clearSide(buy, sell);
      final confidence = DecisionEngine.pairConviction(
        buyUsd: buy,
        sellUsd: sell,
        dayVolumeUsd: day,
        preferSide: _focusSide == 'Neutral' ? null : _focusSide,
      );
      final grade = DecisionEngine.gradeFor(confidence);
      final reason = grade == 'WAIT'
          ? 'Edge too thin — skip'
          : direction == 'Buy'
              ? 'Clear big-buy edge'
              : direction == 'Sell'
                  ? 'Clear big-sell edge'
                  : 'Watch only';
      return FocusAlert(
        pair: pair,
        direction: direction,
        dayVolumeUsd: day,
        flowUsd: row?.totalFlow ?? 0,
        reason: reason,
        confidence: confidence,
        grade: grade,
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

  /// Side used for trading badge — Neutral/WAIT unless conviction is strong enough.
  String get overallDirection => focusActionable ? _focusSide : 'Neutral';

  /// Underlying latched side even when grade is WAIT (for context text).
  String get latchedSide => _focusSide;

  String get situationLine {
    final when = lastSync;
    final stamp = when == null ? '—' : Moneyish.asOf(when);
    final held =
        focusSince == null ? '' : ' · held since ${Moneyish.clock(focusSince!)}';
    if (_focusPair.isEmpty) return 'As of $stamp · scanning Exness books';
    return 'As of $stamp · Grade $_focusGrade ($_focusConfidence%) · '
        '$_focusSide on $_focusPair$held · '
        'Big buy ${Moneyish.usd(_focusBuy)} / Big sell ${Moneyish.usd(_focusSell)} · '
        'keeps ~$holdMinutes min · $coveredPairs live';
  }

  void _updateHeldRank(List<PairVolumeStat> active) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final prefer = _focusSide == 'Buy' || _focusSide == 'Sell' ? _focusSide : null;
    final fresh = DecisionEngine.rankForQuality(active, preferSide: prefer);
    final next = fresh.take(8).map((row) => row.pair).toList();
    if (_heldRank.isEmpty) {
      _heldRank = next;
      _heldRankSince = now;
      return;
    }
    if (now - _heldRankSince < _holdMs) {
      _heldRank =
          _heldRank.where((pair) => ExnessPairs.of(pair) != null).toList();
      for (final pair in next) {
        if (_heldRank.length >= 8) break;
        if (!_heldRank.contains(pair)) _heldRank.add(pair);
      }
      return;
    }
    final oldTop = _heldRank.take(3).toList();
    final newTop = next.take(3).toList();
    if (oldTop.join('|') == newTop.join('|')) return;

    int scoreOf(String pair) {
      final row = fresh.where((r) => r.pair == pair).firstOrNull;
      if (row == null) return 0;
      return DecisionEngine.pairConviction(
        buyUsd: row.buyUsd,
        sellUsd: row.sellUsd,
        dayVolumeUsd: row.dayVolumeUsd,
        preferSide: prefer,
      );
    }

    final oldScore = oldTop.fold<int>(0, (sum, pair) => sum + scoreOf(pair));
    final newScore = newTop.fold<int>(0, (sum, pair) => sum + scoreOf(pair));
    if (newScore > oldScore + 18 || oldScore == 0) {
      _heldRank = next;
      _heldRankSince = now;
    }
  }

  void _syncPairHolds(List<PairVolumeStat> rows) {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final row in rows) {
      final buy = row.buyUsd;
      final sell = row.sellUsd;
      if (buy <= 0 && sell <= 0) continue;
      // Only latch on clear edges — thin majorities stay Neutral.
      final raw = DecisionEngine.clearSide(buy, sell);
      final held = _pairSideHold[row.pair];
      final since = _pairSideSince[row.pair] ?? 0;
      if (held == null || held == 'Neutral') {
        if (raw != 'Neutral') {
          _pairSideHold[row.pair] = raw;
          _pairSideSince[row.pair] = now;
        } else {
          _pairSideHold[row.pair] = 'Neutral';
        }
        continue;
      }
      if (raw == held) continue;
      if (raw == 'Neutral') continue;
      final oppositeClear = DecisionEngine.clearSide(
        buy,
        sell,
        margin: DecisionEngine.flipMargin,
      );
      if (oppositeClear == raw && now - since >= _holdMs) {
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

    var buyVotes = 0;
    var sellVotes = 0;
    for (final row in ranked) {
      final side = _pairSideHold[row.pair] ??
          DecisionEngine.clearSide(row.buyUsd, row.sellUsd);
      if (side == 'Buy') buyVotes += 1;
      if (side == 'Sell') sellVotes += 1;
    }

    final rawSide = DecisionEngine.bookSide(
      buyUsd: buy,
      sellUsd: sell,
      buyPairVotes: buyVotes,
      sellPairVotes: sellVotes,
    );

    final prefer = rawSide == 'Neutral'
        ? (_focusSide == 'Buy' || _focusSide == 'Sell' ? _focusSide : null)
        : rawSide;
    final quality = DecisionEngine.rankForQuality(ranked, preferSide: prefer);
    final best = quality.where((row) {
      final side = _pairSideHold[row.pair] ??
          DecisionEngine.clearSide(row.buyUsd, row.sellUsd);
      if (prefer == null) return row.totalFlow > 0;
      return side == prefer;
    }).firstOrNull ??
        quality.firstOrNull;

    final leadSide = best == null
        ? null
        : (_pairSideHold[best.pair] ??
            DecisionEngine.clearSide(best.buyUsd, best.sellUsd));
    final livePairs = buyVotes + sellVotes;
    final agreePairs = rawSide == 'Buy'
        ? buyVotes
        : rawSide == 'Sell'
            ? sellVotes
            : 0;

    // Confidence tracks the live clear edge only — faded books become WAIT.
    final confidence = DecisionEngine.overallConfidence(
      buyUsd: buy,
      sellUsd: sell,
      side: rawSide,
      leadSide: leadSide,
      agreePairs: agreePairs,
      livePairs: livePairs == 0 ? 1 : livePairs,
    );
    _focusConfidence = confidence;
    _focusGrade = DecisionEngine.gradeFor(confidence);
    _focusBuy = buy;
    _focusSell = sell;

    if (_focusSide == 'Neutral' || _focusPair.isEmpty) {
      if (rawSide != 'Neutral' &&
          best != null &&
          DecisionEngine.isActionable(confidence)) {
        _focusSide = rawSide;
        _focusPair = best.pair;
        _focusSince = now;
        _pendingSide = '';
        _pendingCount = 0;
      }
      return;
    }

    // Upgrade focus pair only after hold + clearly better same-side quality.
    if (best != null &&
        best.pair != _focusPair &&
        now - _focusSince >= _holdMs) {
      final current = ranked.where((r) => r.pair == _focusPair).firstOrNull;
      final currentScore = current == null
          ? 0
          : DecisionEngine.pairConviction(
              buyUsd: current.buyUsd,
              sellUsd: current.sellUsd,
              dayVolumeUsd: current.dayVolumeUsd,
              preferSide: _focusSide,
            );
      final bestScore = DecisionEngine.pairConviction(
        buyUsd: best.buyUsd,
        sellUsd: best.sellUsd,
        dayVolumeUsd: best.dayVolumeUsd,
        preferSide: _focusSide,
      );
      if (bestScore >= currentScore + 12) {
        _focusPair = best.pair;
        _focusSince = now;
      }
    }

    final opposite = _focusSide == 'Buy' ? 'Sell' : 'Buy';
    final oppositeClear = DecisionEngine.clearSide(
      buy,
      sell,
      margin: DecisionEngine.flipMargin,
    );
    final heldLongEnough = now - _focusSince >= _holdMs;
    if (oppositeClear == opposite && heldLongEnough) {
      if (_pendingSide == opposite) {
        _pendingCount += 1;
      } else {
        _pendingSide = opposite;
        _pendingCount = 1;
      }
      if (_pendingCount >= DecisionEngine.flipConfirmsNeeded) {
        _focusSide = opposite;
        _focusSince = now;
        _pendingSide = '';
        _pendingCount = 0;
        if (best != null) _focusPair = best.pair;
      }
    } else {
      _pendingSide = '';
      _pendingCount = 0;
    }
  }

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    minUsd = prefs.getDouble('minUsd') ?? 50000;
    notificationsOn = prefs.getBool('notificationsOn') ?? true;
    _focusSide = prefs.getString('focusSide') ?? 'Neutral';
    _focusPair = prefs.getString('focusPair') ?? '';
    _focusSince = prefs.getInt('focusSince') ?? 0;
    _heldRank = prefs.getStringList('heldRank') ?? [];
    _heldRankSince = prefs.getInt('heldRankSince') ?? 0;
    _heldRank = _heldRank.where((pair) => ExnessPairs.of(pair) != null).toList();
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
    await prefs.setStringList('heldRank', _heldRank);
    await prefs.setInt('heldRankSince', _heldRankSince);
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
    await refresh(force: true);
    _timer?.cancel();
    // Quiet background poll — UI only repaints when displayed values change.
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => refresh());
  }

  void stop() {
    watching = false;
    _timer?.cancel();
    _timer = null;
    notifyListeners();
  }

  Future<void> refresh({bool force = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    final showSpinner = force || !_primed;
    if (showSpinner) {
      loading = true;
      error = null;
      notifyListeners();
    }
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
      _updateHeldRank(active);
      _updateHeldOrderRank();
      _updateFocusLatch(active);
      await _persistFocus();
      _primed = true;
      lastSync = DateTime.now();
      error = null;

      final fingerprint = _buildViewFingerprint();
      final changed = force || fingerprint != _viewFingerprint;
      if (changed) _viewFingerprint = fingerprint;
      if (changed || showSpinner) {
        loading = false;
        notifyListeners();
      }
    } catch (err) {
      error = 'Could not refresh market feed';
      loading = false;
      notifyListeners();
    } finally {
      _refreshing = false;
      loading = false;
    }
  }

  void _updateHeldOrderRank() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final fresh = _orders.values.toList()
      ..sort((a, b) => b.displayUsd.compareTo(a.displayUsd));
    final next = fresh.take(24).map((order) => order.id).toList();
    if (_heldOrderRank.isEmpty) {
      _heldOrderRank = next;
      _heldOrderRankSince = now;
      return;
    }
    if (now - _heldOrderRankSince < _holdMs) {
      _heldOrderRank =
          _heldOrderRank.where((id) => _orders.containsKey(id)).toList();
      for (final id in next) {
        if (_heldOrderRank.length >= 24) break;
        if (!_heldOrderRank.contains(id)) _heldOrderRank.add(id);
      }
      return;
    }
    final oldTop = _heldOrderRank.take(5).join('|');
    final newTop = next.take(5).join('|');
    if (oldTop != newTop) {
      _heldOrderRank = next;
      _heldOrderRankSince = now;
    }
  }

  String _buildViewFingerprint() {
    final buf = StringBuffer()
      ..write('$_focusSide|$_focusPair|$_focusGrade|$_focusConfidence|')
      ..write('${_heldRank.join(",")}|')
      ..write('$coveredPairs|')
      ..write('${Moneyish.usd(_focusBuy)}|${Moneyish.usd(_focusSell)}|');
    for (final pair in _heldRank) {
      final side = _pairSideHold[pair] ?? '';
      buf.write('$pair:$side,');
    }
    for (final row in pairStats.take(40)) {
      final side = row.heldSide ?? row.directionLabel;
      buf.write(
        '${row.pair}:$side:${Moneyish.usd(row.buyUsd)}:${Moneyish.usd(row.sellUsd)}:${Moneyish.usd(row.dayVolumeUsd)};',
      );
    }
    for (final order in orders.take(24)) {
      buf.write(
        '${order.id}:${order.pair}:${order.side}:${Moneyish.usd(order.displayUsd)}:${Moneyish.price(order.price)};',
      );
    }
    return buf.toString();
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
    final active = ranked
        .where((row) => row.dayVolumeUsd > 0 || row.totalFlow > 0)
        .toList();
    _updateHeldRank(active);
    _updateFocusLatch(active);
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _client.close();
    super.dispose();
  }
}
