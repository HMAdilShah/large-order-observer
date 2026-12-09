import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/exness_pairs.dart';
import '../data/hyperliquid_client.dart';
import '../models/large_order.dart';
import '../services/apex_signal_log.dart';
import '../services/boot_status.dart';
import '../services/decision_engine.dart';
import '../services/money_format.dart';
import '../services/notification_service.dart';
import '../services/pair_memory.dart';
import '../services/pending_magnet_log.dart';
import '../services/sound_service.dart';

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

class LiveAlert {
  const LiveAlert({
    required this.id,
    required this.title,
    required this.detail,
    required this.side,
    required this.pair,
    required this.grade,
    required this.confidence,
    required this.at,
    required this.kind,
  });

  final String id;
  final String title;
  final String detail;
  final String side;
  final String pair;
  final String grade;
  final int confidence;
  final DateTime at;
  final String kind; // take | order | apex

  bool get isTake => kind == 'take';
  bool get isOrder => kind == 'order';
}

class ObserverController extends ChangeNotifier {
  ObserverController({
    HyperliquidClient? client,
    NotificationService? notifications,
    SoundService? sounds,
  })  : _client = client ?? HyperliquidClient(),
        _notifications = notifications ?? NotificationService(),
        _sounds = sounds ?? SoundService();

  static const _holdMs = DecisionEngine.holdMs;

  final HyperliquidClient _client;
  final NotificationService _notifications;
  final SoundService _sounds;
  final PairMemoryStore _memory = PairMemoryStore();
  final ApexSignalLog _apexLog = ApexSignalLog();
  final PendingMagnetLog _pendingMagnets = PendingMagnetLog();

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
  Timer? _fastTimer;
  bool _primed = false;
  bool _printsPrimed = false;
  bool _fastScanning = false;
  final Set<String> _announcedOrderIds = {};
  bool _refreshing = false;
  bool _catalogRefreshing = false;
  int _lastFullCatalogMs = 0;
  int _lastFillRefreshMs = 0;

  double minUsd = 50000;
  bool notificationsOn = true;
  bool soundsOn = true;
  bool watching = false;
  bool loading = false;
  String? error;
  DateTime? lastSync;
  int coveredPairs = 0;
  bool _wasSetupReady = false;
  String _lastActionAlertKey = '';
  String? urgentBanner;
  Timer? _bannerTimer;
  Timer? _nagTimer;
  final List<LiveAlert> _liveAlerts = [];
  final Map<String, int> _lastNotifyMs = {};
  final Map<String, int> _lastNotifyConf = {};

  String _focusSide = 'Neutral';
  String _focusPair = '';
  int _focusSince = 0;
  double _focusBuy = 0;
  double _focusSell = 0;
  int _focusConfidence = 0;
  String _focusGrade = 'WAIT';
  String _pendingSide = '';
  int _pendingCount = 0;
  String _entryPendingSide = '';
  int _entryPendingCount = 0;
  int _flipCooldownUntil = 0;
  bool _setupReady = false;
  String _decisionReason = 'Connecting to markets…';
  String _instruction = 'Connecting to markets…';
  List<MarketCoin> _markets = [];
  String loadStep = 'Starting';
  String loadDetail = 'Preparing desk…';
  double loadPercent = 0;
  int loadEtaSec = 20;
  int loadElapsedSec = 0;
  bool loadActive = false;
  DateTime? _loadStartedAt;
  Timer? _loadTicker;
  int _topAgree = 0;
  int _groupAgree = 0;
  int _sessionQuality = 0;
  bool _battle = false;

  String get focusSide => _focusSide;
  String get focusPair => _focusPair;
  int get focusConfidence => _focusConfidence;
  List<ApexSignal> get apexSignalsSoFar => _apexLog.items;
  List<LiveAlert> get liveAlerts => List.unmodifiable(_liveAlerts);

  /// Newest large-order print (wall or fill), separate from a confirmed TAKE.
  LiveAlert? get latestOrderAlert {
    for (final alert in _liveAlerts) {
      if (alert.isOrder) return alert;
    }
    return null;
  }
  bool get notificationsAllowed => _notifications.allowed;
  String? get notificationHint => _notifications.deniedHint;
  int get unreadAlertCount => _liveAlerts.length;
  String get focusGrade => _focusGrade;
  String get decisionReason => _decisionReason;
  String get instruction => _instruction;
  int get topAgree => _topAgree;
  int get groupAgree => _groupAgree;
  int get sessionQuality => _sessionQuality;
  bool get battle => _battle;
  bool get focusActionable =>
      _setupReady &&
      DecisionEngine.isTradeGrade(_focusGrade) &&
      DecisionEngine.isActionable(_focusConfidence) &&
      (_focusSide == 'Buy' || _focusSide == 'Sell');
  DateTime? get focusSince =>
      _focusSince > 0 ? DateTime.fromMillisecondsSinceEpoch(_focusSince) : null;
  int get holdMinutes => (_holdMs / 60000).round();

  /// True while a TAKE side is counting consecutive confirms.
  bool get isConfirming =>
      !focusActionable &&
      _entryPendingSide.isNotEmpty &&
      _entryPendingCount > 0;

  String get confirmingSide => _entryPendingSide;
  int get confirmingCount => _entryPendingCount;
  int get confirmingNeeded =>
      DecisionEngine.entryConfirmsFor(_focusConfidence == 0 ? 72 : _focusConfidence);

  /// Only confirmed, trade-grade pairs aligned with the live TAKE side.
  List<FocusAlert> get confirmedSetups {
    if (!focusActionable) return const [];
    return focusAlerts
        .where(
          (a) =>
              DecisionEngine.isTradeGrade(a.grade) &&
              (a.direction == _focusSide) &&
              (_focusSide == 'Buy' || _focusSide == 'Sell'),
        )
        .toList();
  }

  /// Confirmed TAKEs still inside the short ready-window (auto-clears).
  List<ApexSignal> get confirmedTakesSoFar => _apexLog.confirmedTakes;

  /// Resting price magnets ranked for decisions (large + long-lived + far).
  List<PendingMagnet> get hiddenPendingOrders => _pendingMagnets.items;

  /// All large still-waiting pending walls (loose list for the pending page).
  List<PendingMagnet> get listablePendingOrders => _pendingMagnets.listable;

  /// Aged / parked magnets for nav badges.
  List<PendingMagnet> get intentionalPendingOrders =>
      _pendingMagnets.intentional;

  /// Magnets price is closing in on.
  List<PendingMagnet> get approachingPendingOrders =>
      _pendingMagnets.approaching;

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
    final alerts = keys.map((pair) {
      final row = byPair[pair];
      final buy = row?.buyUsd ?? 0;
      final sell = row?.sellUsd ?? 0;
      final day = row?.dayVolumeUsd ?? 0;
      final direction = row?.heldSide ?? DecisionEngine.clearSide(buy, sell);
      final confidence = DecisionEngine.pairConviction(
        buyUsd: buy,
        sellUsd: sell,
        dayVolumeUsd: day,
        preferSide: _focusSide == 'Neutral' ? null : _focusSide,
        pair: pair,
        learnedSide: _memory.learnedSideOf(pair),
        learnedHours: _memory.learnedHoursOf(pair),
      );
      final grade = DecisionEngine.gradeFor(confidence);
      final aligned = direction == _focusSide &&
          (_focusSide == 'Buy' || _focusSide == 'Sell');
      final reason = !DecisionEngine.isTradeGrade(grade)
          ? 'Skip — edge too thin'
          : !aligned && _focusSide != 'Neutral'
              ? 'Against today focus — skip'
              : direction == 'Buy'
                  ? 'Follow big-buy edge'
                  : direction == 'Sell'
                      ? 'Follow big-sell edge'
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

    // Best aligned A+/A/B setups first so the top cards are tradeable.
    alerts.sort((a, b) {
      final aOk = DecisionEngine.isTradeGrade(a.grade) ? 1 : 0;
      final bOk = DecisionEngine.isTradeGrade(b.grade) ? 1 : 0;
      if (bOk != aOk) return bOk.compareTo(aOk);
      final aAlign =
          a.direction == _focusSide && _focusSide != 'Neutral' ? 1 : 0;
      final bAlign =
          b.direction == _focusSide && _focusSide != 'Neutral' ? 1 : 0;
      if (bAlign != aAlign) return bAlign.compareTo(aAlign);
      return b.confidence.compareTo(a.confidence);
    });

    final tradeable = alerts
        .where(
          (a) =>
              DecisionEngine.isTradeGrade(a.grade) &&
              (a.direction == _focusSide || _focusSide == 'Neutral'),
        )
        .toList();
    if (tradeable.isNotEmpty) {
      final rest = alerts.where((a) => !tradeable.contains(a)).toList();
      return [...tradeable, ...rest];
    }
    return alerts;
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

  /// Side used for trading badge — Neutral unless conviction is strong enough.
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
        '$_focusSide on $_focusPair$held · $_decisionReason · '
        'Big buy ${Moneyish.usd(_focusBuy)} / Big sell ${Moneyish.usd(_focusSell)}';
  }

  void _updateHeldRank(List<PairVolumeStat> active) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final prefer = _focusSide == 'Buy' || _focusSide == 'Sell' ? _focusSide : null;
    final learned = _memory.learnedSides;
    final learnedHours = <String, int>{
      for (final pair in learned.keys) pair: _memory.learnedHoursOf(pair),
    };
    final fresh = DecisionEngine.rankForQuality(
      active,
      preferSide: prefer,
      held: _pairSideHold,
      learned: learned,
      learnedHours: learnedHours,
    );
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
        pair: pair,
        learnedSide: _memory.learnedSideOf(pair),
        learnedHours: _memory.learnedHoursOf(pair),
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

    final heldMs = _focusSince > 0 ? now - _focusSince : 0;
    final learned = _memory.learnedSides;
    final learnedHours = <String, int>{
      for (final pair in learned.keys) pair: _memory.learnedHoursOf(pair),
    };
    // Weight recent fills more heavily — executed size leads direction.
    var filledBuy = 0.0;
    var filledSell = 0.0;
    for (final order in _orders.values) {
      if (order.status != OrderStatus.filled &&
          order.source != 'fill' &&
          order.source != 'whalefill') {
        continue;
      }
      final ageMs = now - order.at.millisecondsSinceEpoch;
      if (ageMs < 0 || ageMs > 45 * 60 * 1000) continue;
      // Fresh fills count more than older ones in the window.
      final weight = ageMs < 10 * 60 * 1000
          ? 1.35
          : ageMs < 20 * 60 * 1000
              ? 1.15
              : 1.0;
      final usd = order.displayUsd * weight;
      if (order.isBuy) {
        filledBuy += usd;
      } else {
        filledSell += usd;
      }
    }
    final decision = DecisionEngine.evaluate(
      buyUsd: buy,
      sellUsd: sell,
      rows: ranked,
      held: _pairSideHold,
      latchedSide: _focusSide,
      heldMs: heldMs,
      learned: learned,
      learnedHours: learnedHours,
      filledBuyUsd: filledBuy,
      filledSellUsd: filledSell,
    );

    _focusConfidence = decision.confidence;
    _focusGrade = decision.grade;
    _focusBuy = decision.buyUsd;
    _focusSell = decision.sellUsd;
    _decisionReason = decision.reason;
    _topAgree = decision.topAgree;
    _groupAgree = decision.groupAgree;
    _sessionQuality = decision.sessionQuality;
    _battle = decision.battle;

    // Entry confirmation: need 2 consecutive actionable polls before TAKE.
    if (decision.actionable &&
        decision.side != 'Neutral' &&
        decision.pair != null) {
      if (_entryPendingSide == decision.side) {
        _entryPendingCount += 1;
      } else {
        _entryPendingSide = decision.side;
        _entryPendingCount = 1;
      }
    } else {
      _entryPendingSide = '';
      _entryPendingCount = 0;
    }
    final neededConfirms = DecisionEngine.entryConfirmsFor(decision.confidence);
    final entryConfirmed = _entryPendingCount >= neededConfirms;

    if (_heldRank.isEmpty && decision.rankedPairs.isNotEmpty) {
      _heldRank = decision.rankedPairs;
      _heldRankSince = now;
    }

    if (_focusSide == 'Neutral' || _focusPair.isEmpty) {
      if (entryConfirmed && decision.pair != null) {
        _focusSide = decision.side;
        _focusPair = decision.pair!;
        _focusSince = now;
        _setupReady = true;
        _pendingSide = '';
        _pendingCount = 0;
        _instruction = DecisionEngine.buildInstruction(
          actionable: true,
          side: _focusSide,
          pair: _focusPair,
          grade: _focusGrade,
          reason: _decisionReason,
        );
      } else {
        _setupReady = false;
        _instruction = entryConfirmed
            ? decision.instruction
            : decision.actionable
                ? 'Almost ready — confirming ${decision.side} once more'
                : decision.instruction;
      }
      _maybeAlertAction();
      return;
    }

    // Keep TAKE only while live setup remains strong on the latched side.
    _setupReady = decision.actionable &&
        decision.side == _focusSide &&
        !_battle &&
        now >= _flipCooldownUntil;
    if (_setupReady) {
      _instruction = DecisionEngine.buildInstruction(
        actionable: true,
        side: _focusSide,
        pair: _focusPair,
        grade: _focusGrade,
        reason: _decisionReason,
      );
    } else if (decision.battle) {
      _instruction = 'Do nothing now — two-sided battle';
    } else if (decision.side == _focusSide) {
      _instruction = 'Hold idea, but wait — $_decisionReason';
    } else {
      _instruction = decision.instruction;
    }

    // Upgrade focus pair only after hold + clearly better same-side quality.
    if (decision.pair != null &&
        decision.pair != _focusPair &&
        decision.side == _focusSide &&
        now - _focusSince >= _holdMs) {
      final current = ranked.where((r) => r.pair == _focusPair).firstOrNull;
      final currentScore = current == null
          ? 0
          : DecisionEngine.pairConviction(
              buyUsd: current.buyUsd,
              sellUsd: current.sellUsd,
              dayVolumeUsd: current.dayVolumeUsd,
              preferSide: _focusSide,
              pair: current.pair,
              learnedSide: _memory.learnedSideOf(current.pair),
              learnedHours: _memory.learnedHoursOf(current.pair),
            );
      final bestRow = ranked.where((r) => r.pair == decision.pair).firstOrNull;
      final bestScore = bestRow == null
          ? 0
          : DecisionEngine.pairConviction(
              buyUsd: bestRow.buyUsd,
              sellUsd: bestRow.sellUsd,
              dayVolumeUsd: bestRow.dayVolumeUsd,
              preferSide: _focusSide,
              pair: bestRow.pair,
              learnedSide: _memory.learnedSideOf(bestRow.pair),
              learnedHours: _memory.learnedHoursOf(bestRow.pair),
            );
      if (bestScore >= currentScore + 12) {
        _focusPair = decision.pair!;
      }
    }

    final opposite = _focusSide == 'Buy' ? 'Sell' : 'Buy';
    final oppositeClear = DecisionEngine.clearSide(
      buy,
      sell,
      margin: DecisionEngine.flipMargin,
    );
    final heldLongEnough = now - _focusSince >= _holdMs;
    final cooledDown = now >= _flipCooldownUntil;
    final oppositeDecisionOk =
        decision.side == opposite && decision.actionable && entryConfirmed;
    if (oppositeClear == opposite &&
        heldLongEnough &&
        cooledDown &&
        oppositeDecisionOk) {
      if (_pendingSide == opposite) {
        _pendingCount += 1;
      } else {
        _pendingSide = opposite;
        _pendingCount = 1;
      }
      if (_pendingCount >= DecisionEngine.flipConfirmsNeeded) {
        _focusSide = opposite;
        _focusSince = now;
        _flipCooldownUntil = now + DecisionEngine.flipCooldownMs;
        _pendingSide = '';
        _pendingCount = 0;
        _setupReady = true;
        if (decision.pair != null) _focusPair = decision.pair!;
        _instruction = DecisionEngine.buildInstruction(
          actionable: true,
          side: _focusSide,
          pair: _focusPair,
          grade: _focusGrade,
          reason: _decisionReason,
        );
      }
    } else {
      _pendingSide = '';
      _pendingCount = 0;
    }
    _maybeAlertAction();
  }

  void _maybeAlertAction() {
    final ready = focusActionable;
    final key = '$_focusSide|$_focusPair|$_focusGrade';
    final isNewAction =
        ready && (!_wasSetupReady || key != _lastActionAlertKey);
    if (isNewAction) {
      _lastActionAlertKey = key;
      unawaited(_fireTakeAlert());
      _recordApex(
        pair: _focusPair,
        side: _focusSide,
        confidence: _focusConfidence,
        grade: _focusGrade,
        source: 'take',
      );
    }
    if (!ready) {
      _lastActionAlertKey = '';
      _stopNagIfIdle();
    } else {
      _armNagTimer();
    }
    _wasSetupReady = ready;
  }

  Future<void> _fireTakeAlert() async {
    await _ensureAlertPermission();
    // Triple burst so a ready TAKE is hard to ignore.
    unawaited(_sounds.playActionAlert(isBuy: _focusSide == 'Buy'));
    unawaited(Future<void>.delayed(const Duration(milliseconds: 900), () {
      unawaited(_sounds.playActionAlert(isBuy: _focusSide == 'Buy'));
    }));
    unawaited(Future<void>.delayed(const Duration(milliseconds: 1800), () {
      unawaited(_sounds.playNag(isBuy: _focusSide == 'Buy'));
    }));
    _notifications.showAction(
      side: _focusSide,
      pair: _focusPair,
      grade: _focusGrade,
      confidence: _focusConfidence,
    );
    _notifications.flashTitle(
      '⚠ TAKE NOW · $_focusSide $_focusPair',
      seconds: 30,
    );
    _pushLiveAlert(
      LiveAlert(
        id: 'take-$_focusPair-$_focusSide-${DateTime.now().millisecondsSinceEpoch}',
        title: 'TAKE $_focusSide · $_focusPair',
        detail: '$_focusGrade · $_focusConfidence% · do this now',
        side: _focusSide,
        pair: _focusPair,
        grade: _focusGrade,
        confidence: _focusConfidence,
        at: DateTime.now(),
        kind: 'take',
      ),
    );
    _markNotified('take|$_focusPair|$_focusSide', _focusConfidence);
  }

  void _pushLiveAlert(LiveAlert alert) {
    if (!alert.isTake && !alert.isOrder) return;
    _liveAlerts.removeWhere(
      (a) => a.pair == alert.pair && a.side == alert.side && a.kind == alert.kind,
    );
    _liveAlerts.insert(0, alert);
    if (_liveAlerts.length > 8) {
      _liveAlerts.removeRange(8, _liveAlerts.length);
    }
    urgentBanner = alert.title;
    _bannerTimer?.cancel();
    // Keep sticky until dismissed — only clear the single-line echo after 3 min.
    _bannerTimer = Timer(const Duration(minutes: 3), () {
      if (urgentBanner == alert.title) {
        urgentBanner = _liveAlerts.isEmpty ? null : _liveAlerts.first.title;
        notifyListeners();
      }
    });
    if (alert.isTake) _armNagTimer();
    notifyListeners();
  }

  /// Speak a new large wall or a fill that just printed. The first book is
  /// remembered only, so opening the desk does not replay the whole ladder.
  void _announcePrints(Iterable<LargeOrder> orders, {required bool allowWalls}) {
    final fresh = <LargeOrder>[];
    for (final order in orders) {
      if (_announcedOrderIds.contains(order.id)) continue;
      _announcedOrderIds.add(order.id);
      if (!_printsPrimed) continue;
      final usd = order.displayUsd;
      final isFill = order.source == 'fill' ||
          order.source == 'whalefill' ||
          order.status == OrderStatus.filled;
      if (isFill) {
        if (usd < 75000) continue;
        final age = DateTime.now().difference(order.at);
        if (age > const Duration(seconds: 90) || age.isNegative) continue;
        fresh.add(order);
      } else if (allowWalls) {
        final metal = order.pair == 'XAUUSD' || order.pair == 'XAGUSD';
        if (usd < (metal ? 100000 : 250000)) continue;
        fresh.add(order);
      }
    }
    if (_announcedOrderIds.length > 5000) {
      _announcedOrderIds.removeWhere((id) => !_orders.containsKey(id));
    }
    // Cap a burst so one scan cannot stack a dozen sounds.
    for (final order in fresh.take(3)) {
      unawaited(_fireOrderAlert(order));
    }
  }

  Future<void> _fireOrderAlert(LargeOrder order) async {
    final side = order.isBuy ? 'BUY' : 'SELL';
    final isFill = order.source == 'fill' ||
        order.source == 'whalefill' ||
        order.status == OrderStatus.filled;
    final kind = isFill ? 'FILL' : 'WALL';
    final money = Moneyish.usd(order.displayUsd);
    final title = '$kind $side · ${order.pair}';
    await _ensureAlertPermission();
    unawaited(_sounds.playActionAlert(isBuy: order.isBuy));
    _notifications.showOrder(order);
    _notifications.flashTitle('$title · $money', seconds: 18);
    _pushLiveAlert(
      LiveAlert(
        id: 'order-${order.id}',
        title: title,
        detail: '$money · ${Moneyish.price(order.price)} · ${order.exchange}',
        side: side == 'BUY' ? 'Buy' : 'Sell',
        pair: order.pair,
        grade: kind,
        confidence: 0,
        at: DateTime.now(),
        kind: 'order',
      ),
    );
  }

  void dismissUrgentBanner() {
    if (_liveAlerts.isNotEmpty) {
      dismissLiveAlert(_liveAlerts.first.id);
      return;
    }
    _bannerTimer?.cancel();
    urgentBanner = null;
    notifyListeners();
  }

  void dismissLiveAlert(String id) {
    _liveAlerts.removeWhere((a) => a.id == id);
    urgentBanner = _liveAlerts.isEmpty ? null : _liveAlerts.first.title;
    if (_liveAlerts.isEmpty) _stopNagIfIdle();
    notifyListeners();
  }

  void dismissAllLiveAlerts() {
    _liveAlerts.clear();
    urgentBanner = null;
    _bannerTimer?.cancel();
    _nagTimer?.cancel();
    _nagTimer = null;
    notifyListeners();
  }

  void _armNagTimer() {
    _nagTimer?.cancel();
    // Only nag while a confirmed TAKE is still live — never for setups/A+.
    _nagTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (!watching || !focusActionable) {
        _nagTimer?.cancel();
        _nagTimer = null;
        return;
      }
      unawaited(_sounds.playNag(isBuy: _focusSide == 'Buy'));
      unawaited(_sounds.playActionAlert(isBuy: _focusSide == 'Buy'));
      _notifications.showAction(
        side: _focusSide,
        pair: _focusPair,
        grade: _focusGrade,
        confidence: _focusConfidence,
      );
      _notifications.flashTitle(
        '⚠ TAKE NOW · $_focusSide $_focusPair',
        seconds: 22,
      );
      notifyListeners();
    });
  }

  void _stopNagIfIdle() {
    if (focusActionable) return;
    _nagTimer?.cancel();
    _nagTimer = null;
  }

  Future<void> _ensureAlertPermission() async {
    notificationsOn = true;
    soundsOn = true;
    await _notifications.requestPermission(forcePrompt: true);
    await _sounds.unlock();
  }

  Future<void> ensureAlertsInevitable() => _ensureAlertPermission();

  void _markNotified(String key, int confidence) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _lastNotifyMs[key] = now;
    _lastNotifyConf[key] = confidence;
  }

  void _recordApex({
    required String pair,
    required String side,
    required int confidence,
    required String grade,
    required String source,
    double buyUsd = 0,
    double sellUsd = 0,
    double dayVolumeUsd = 0,
  }) {
    if (pair.isEmpty) return;
    if (buyUsd <= 0 && sellUsd <= 0) {
      for (final row in pairStats) {
        if (row.pair == pair) {
          buyUsd = row.buyUsd;
          sellUsd = row.sellUsd;
          dayVolumeUsd = row.dayVolumeUsd;
          break;
        }
      }
    }
    final isHigh = grade == 'A+' || grade == 'A' || source == 'take';
    if (!isHigh) return;

    final isNew = _apexLog.record(
      ApexSignal(
        pair: pair,
        side: side,
        confidence: confidence,
        grade: grade.isEmpty ? 'A+' : grade,
        buyUsd: buyUsd,
        sellUsd: sellUsd,
        dayVolumeUsd: dayVolumeUsd,
        atMs: DateTime.now().millisecondsSinceEpoch,
        source: source,
      ),
    );
    // Sound/browser alerts fire only from _fireTakeAlert (confirmed TAKE).
    // Setup/A+ rows are logged silently for history/learning — never ping.
    if (isNew) {
      unawaited(_apexLog.save());
      notifyListeners();
    }
  }

  void _captureAPlusSetups() {
    // Intentionally silent: unconfirmed A+/A setups must not alert.
    // Confirmed TAKEs are recorded via _maybeAlertAction → _recordApex(source: take).
  }

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    minUsd = prefs.getDouble('minUsd') ?? 50000;
    // Alerts are inevitable — always on.
    notificationsOn = true;
    soundsOn = prefs.getBool('soundsOn') ?? true;
    if (!soundsOn) soundsOn = true;
    await prefs.setBool('notificationsOn', true);
    await prefs.setBool('soundsOn', true);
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
    await _memory.load();
    await _apexLog.load();
    await _pendingMagnets.load();
    notifyListeners();
  }

  List<String> searchPairs(String query) => _memory.searchPairs(query);

  PairInsight? insightFor(String pair) {
    final q = pair.trim().toUpperCase();
    if (q.isEmpty) return null;
    final match = _memory.searchPairs(q, limit: 1);
    final normalized = match.isNotEmpty
        ? match.first
        : (ExnessPairs.allPairs.contains(q) ? q : null);
    if (normalized == null) return null;
    PairVolumeStat? live;
    for (final row in pairStats) {
      if (row.pair == normalized) {
        live = row;
        break;
      }
    }
    return _memory.insight(
      pair: normalized,
      live: live,
      heldSide: _pairSideHold[normalized],
    );
  }

  /// Filter board rows by search text (pair / label / group).
  List<PairVolumeStat> filteredPairStats(String query) {
    final q = query.trim().toUpperCase();
    if (q.isEmpty) return pairStats;
    return pairStats.where((row) {
      final label = ExnessPairs.label(row.pair).toUpperCase();
      final group = ExnessPairs.groupOf(row.pair).toUpperCase();
      return row.pair.contains(q) || label.contains(q) || group.contains(q);
    }).toList();
  }

  Future<void> _persistFocus() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('focusSide', _focusSide);
    await prefs.setString('focusPair', _focusPair);
    await prefs.setInt('focusSince', _focusSince);
    await prefs.setStringList('heldRank', _heldRank);
    await prefs.setInt('heldRankSince', _heldRankSince);
  }

  Future<void> saveSettings({
    double? minimumUsd,
    bool? notify,
    bool? sounds,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (minimumUsd != null) {
      minUsd = minimumUsd;
      await prefs.setDouble('minUsd', minUsd);
    }
    // Notifications stay inevitable; toggle only re-requests permission.
    if (notify != null) {
      notificationsOn = true;
      await prefs.setBool('notificationsOn', true);
      await _notifications.requestPermission(forcePrompt: true);
    }
    if (sounds != null) {
      // Critical alerts always sound; toggle only unlocks audio context.
      soundsOn = true;
      await prefs.setBool('soundsOn', true);
      await _sounds.unlock();
    }
    notifyListeners();
  }

  Future<void> unlockAudio() => _sounds.unlock();

  Future<void> start() async {
    if (watching) return;
    watching = true;
    // Never await permission/audio before the feed — browsers can hang on
    // Notification.requestPermission / AudioContext.resume with no UI prompt.
    _instruction = 'Connecting to markets…';
    _decisionReason = 'Connecting to markets…';
    _startLoadTicker(plannedSec: 30);
    _setProgress('Connecting', 'Starting market feed (permissions in background)', 2);
    notifyListeners();
    BootStatus.hideSplash();
    _timer?.cancel();
    // Poller starts immediately so a slow first load cannot freeze the desk.
    _timer = Timer.periodic(const Duration(seconds: 12), (_) {
      // Drop expired ready decisions even between TAKEs.
      if (_apexLog.prune()) {
        unawaited(_apexLog.save());
        notifyListeners();
      }
      if (!_refreshing) refresh();
    });
    _fastTimer?.cancel();
    _fastTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (_markets.isEmpty || _fastScanning) return;
      unawaited(_scanPriorityPrints());
    });
    unawaited(refresh(force: true));
    unawaited(_ensureAlertPermission());
  }

  void stop() {
    watching = false;
    _timer?.cancel();
    _timer = null;
    _fastTimer?.cancel();
    _fastTimer = null;
    _bannerTimer?.cancel();
    _nagTimer?.cancel();
    _nagTimer = null;
    _stopLoadTicker();
    notifyListeners();
  }

  void _startLoadTicker({required int plannedSec}) {
    _loadStartedAt = DateTime.now();
    loadActive = true;
    loadElapsedSec = 0;
    loadEtaSec = plannedSec;
    _loadTicker?.cancel();
    _loadTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      final started = _loadStartedAt;
      if (started == null) return;
      loadElapsedSec = DateTime.now().difference(started).inSeconds;
      loadEtaSec = (plannedSec - loadElapsedSec).clamp(0, plannedSec);
      BootStatus.set(
        step: loadStep,
        detail: '$loadDetail · elapsed ${loadElapsedSec}s',
        percent: loadPercent,
        etaSec: loadEtaSec.toDouble(),
      );
      notifyListeners();
    });
  }

  void _stopLoadTicker() {
    _loadTicker?.cancel();
    _loadTicker = null;
    loadActive = false;
    loadEtaSec = 0;
  }

  void _setProgress(String step, String detail, double percent) {
    loadStep = step;
    loadDetail = detail;
    loadPercent = percent.clamp(0, 100);
    final started = _loadStartedAt;
    if (started != null) {
      loadElapsedSec = DateTime.now().difference(started).inSeconds;
    }
    BootStatus.set(
      step: step,
      detail: '$detail · elapsed ${loadElapsedSec}s',
      percent: loadPercent,
      etaSec: loadEtaSec.toDouble(),
    );
    notifyListeners();
  }

  void _applySnapshot({
    required List<PairVolumeStat> volumes,
    required Iterable<LargeOrder> orders,
    bool replaceOrders = true,
  }) {
    _marketVolumes = volumes;
    if (replaceOrders) {
      // Never wipe a live desk with an empty timeout/partial response.
      if (orders.isEmpty && _orders.isNotEmpty) {
        // keep existing walls/fills
      } else {
        final live = <String>{};
        for (final order in orders) {
          live.add(order.id);
          final isNew = !_seenIds.contains(order.id);
          _orders[order.id] = order;
          if (isNew) {
            _seenIds.add(order.id);
          }
        }
        // Keep recent fills when replacing with a walls-only snapshot.
        _orders.removeWhere((id, order) {
          if (live.contains(id)) return false;
          final isFill =
              order.source == 'fill' || order.source == 'whalefill';
          if (isFill) {
            final age =
                DateTime.now().difference(order.at).inMinutes.abs();
            return age > 45;
          }
          return true;
        });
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
    coveredPairs = active.length;
    _updateHeldRank(active);
    _updateHeldOrderRank();
    _updateFocusLatch(active);
    lastSync = DateTime.now();
    if (active.isNotEmpty) {
      _memory.ingest(active);
      unawaited(_memory.save());
    }
    final marks = <String, double>{};
    for (final market in _markets) {
      if (market.markPx > 0) {
        final prior = marks[market.pair] ?? 0;
        if (market.markPx > prior) marks[market.pair] = market.markPx;
      }
    }
    if (replaceOrders) {
      _pendingMagnets.ingest(_orders.values, marks: marks);
      unawaited(_pendingMagnets.save());
    } else if (marks.isNotEmpty) {
      _pendingMagnets.refreshMarks(marks);
      unawaited(_pendingMagnets.save());
    }
    _captureAPlusSetups();
    if (replaceOrders && orders.isNotEmpty) {
      _announcePrints(orders, allowWalls: _printsPrimed);
    }
  }

  Future<void> refresh({bool force = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    final showSpinner = force || !_primed;
    if (showSpinner) {
      loading = true;
      error = null;
      _instruction = 'Loading Exness pair volumes…';
      _decisionReason = 'Loading volumes';
      _startLoadTicker(plannedSec: 25);
      _setProgress('Loading volumes', 'Fetching Exness market catalog', 4);
      notifyListeners();
    }
    try {
      // Phase 1a: priority dexes only for a fast first paint. Once the full
      // catalog has loaded, keep it for book scans instead of replacing it
      // with this smaller list on every poll.
      final fastSnap = await _client
          .fetchMarketSnapshot(
            priorityOnly: true,
            onProgress: (detail, pct) =>
                _setProgress('Loading volumes', detail, pct),
          )
          .timeout(const Duration(seconds: 12));
      if (_markets.isEmpty) _markets = fastSnap.markets;
      _applySnapshot(
        volumes: fastSnap.volumes,
        orders: const <LargeOrder>[],
        replaceOrders: false,
      );
      _primed = true;
      loading = false;
      error = null;
      _instruction = 'Volumes live · scanning big buy/sell books…';
      _decisionReason = 'Scanning books';
      _setProgress(
        'Scanning books',
        '$coveredPairs live pairs · fetching large orders',
        38,
      );
      _viewFingerprint = _buildViewFingerprint();
      notifyListeners();
      BootStatus.hideSplash();

      // Phase 1b: remaining catalogs in background (non-blocking for books).
      unawaited(_expandCatalogInBackground());

      // Phase 2: resting walls first (must succeed — this is the desk).
      List<LargeOrder> orders = const [];
      try {
        final scanMarkets = _markets.isEmpty ? fastSnap.markets : _markets;
        orders = await _client
            .fetchOrderSnapshot(
              scanMarkets,
              minUsd: minUsd,
              maxMarkets: HyperliquidClient.defaultWallMarkets,
              onProgress: (detail, pct) =>
                  _setProgress('Scanning books', detail, pct),
            )
            .timeout(const Duration(seconds: 35));
      } on TimeoutException {
        _setProgress(
          'Partial data',
          'Book scan timed out · keeping prior walls',
          90,
        );
      }

      _applySnapshot(
        volumes: _marketVolumes.isEmpty ? fastSnap.volumes : _marketVolumes,
        orders: orders,
      );
      if (orders.isNotEmpty) _printsPrimed = true;
      await _persistFocus();
      error = null;
      _setProgress(
        'Ready',
        '$coveredPairs/${ExnessPairs.allPairs.length} pairs · ${_orders.length} large orders',
        100,
      );
      // Phase 3: recent large fills in background — never block/empty the desk.
      unawaited(_refreshFillsInBackground());
      _instruction = focusActionable
          ? _instruction
          : (_decisionReason.isEmpty
              ? 'Desk ready · waiting for a clear TAKE setup'
              : DecisionEngine.buildInstruction(
                  actionable: false,
                  side: 'Neutral',
                  pair: null,
                  grade: _focusGrade,
                  reason: _decisionReason,
                ));

      final fingerprint = _buildViewFingerprint();
      final changed = force || fingerprint != _viewFingerprint;
      if (changed) {
        _viewFingerprint = fingerprint;
        notifyListeners();
      } else {
        notifyListeners();
      }
    } catch (err) {
      error = 'Could not refresh market feed · ${err.runtimeType}';
      _instruction = 'Feed error — tap refresh to retry';
      _setProgress('Error', '$error', loadPercent);
      loading = false;
      BootStatus.hideSplash();
      notifyListeners();
    } finally {
      _refreshing = false;
      loading = false;
      _stopLoadTicker();
      notifyListeners();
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
      ..write('$_decisionReason|$_instruction|$_topAgree|$_groupAgree|')
      ..write('$_sessionQuality|$_battle|$_setupReady|')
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
      markPx: order.markPx,
    );
    final isNew = !_seenIds.contains(next.id);
    _orders[next.id] = next;
    if (isNew) {
      _seenIds.add(next.id);
      // No per-order pings — alerts only on confirmed TAKE.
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

  Future<void> _expandCatalogInBackground() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    // metaAndAssetCtxs is a relatively expensive info request. Refresh the
    // full catalog periodically, not on every 12-second desk poll.
    if (_catalogRefreshing || now - _lastFullCatalogMs < 5 * 60 * 1000) {
      return;
    }
    _catalogRefreshing = true;
    _lastFullCatalogMs = now;
    try {
      final full = await _client.fetchMarketSnapshot(priorityOnly: false);
      _markets = full.markets;
      _lastFullCatalogMs = DateTime.now().millisecondsSinceEpoch;
      _applySnapshot(
        volumes: full.volumes,
        orders: const <LargeOrder>[],
        replaceOrders: false,
      );
      notifyListeners();
    } catch (_) {
      // Keep the last good catalog and retry after the cooldown.
    } finally {
      _catalogRefreshing = false;
    }
  }

  Future<void> _refreshFillsInBackground() async {
    if (_markets.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    // Recent-trade history has a higher API cost than book snapshots. Keep
    // it supplementary and avoid launching duplicate scans in one minute.
    if (now - _lastFillRefreshMs < 20 * 1000) return;
    _lastFillRefreshMs = now;
    try {
      final fills = await _client
          .fetchFillSnapshot(
            _markets,
            minUsd: minUsd,
          )
          .timeout(const Duration(seconds: 18));
      if (fills.isEmpty) return;
      for (final order in fills) {
        _orders[order.id] = order;
        _seenIds.add(order.id);
      }
      _announcePrints(fills, allowWalls: false);
      final cutoff = DateTime.now().subtract(const Duration(minutes: 45));
      _orders.removeWhere((id, order) {
        if (order.source != 'fill' && order.source != 'whalefill') {
          return false;
        }
        return order.at.isBefore(cutoff);
      });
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
      _updateHeldOrderRank();
      _updateFocusLatch(active);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _scanPriorityPrints() async {
    if (_fastScanning || _markets.isEmpty || !watching) return;
    _fastScanning = true;
    try {
      final prints = await _client
          .fetchPriorityPrints(_markets, minUsd: minUsd)
          .timeout(const Duration(seconds: 8));
      if (prints.isEmpty || !watching) return;
      for (final order in prints) {
        _orders[order.id] = order;
        _seenIds.add(order.id);
      }
      _announcePrints(prints, allowWalls: _printsPrimed);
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
      lastSync = DateTime.now();
      notifyListeners();
    } catch (_) {
      // The 12s full scan still owns the desk if this lane times out.
    } finally {
      _fastScanning = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _fastTimer?.cancel();
    _bannerTimer?.cancel();
    _nagTimer?.cancel();
    _stopLoadTicker();
    _client.close();
    super.dispose();
  }
}
