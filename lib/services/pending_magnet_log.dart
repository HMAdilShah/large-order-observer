import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../data/exness_pairs.dart';
import '../models/large_order.dart';
import 'money_format.dart';

enum MagnetUrgency { far, watch, near, hot, hit }

/// Why this wall matters for a fill-magnet decision.
enum MagnetIntent { fresh, watch, parked, hit }

/// A resting buy/sell wall remembered as a price magnet.
class PendingMagnet {
  const PendingMagnet({
    required this.pair,
    required this.side,
    required this.price,
    required this.sizeUsd,
    required this.markPx,
    required this.firstSeenMs,
    required this.lastSeenMs,
    required this.live,
    this.source = 'book',
    this.touched = false,
    this.peakSizeUsd = 0,
  });

  final String pair;
  final String side; // Buy | Sell
  final double price;
  final double sizeUsd;
  final double markPx;
  final int firstSeenMs;
  final int lastSeenMs;
  final bool live;
  final String source;
  /// True once mark has tagged/crossed this level.
  final bool touched;
  final double peakSizeUsd;

  DateTime get firstSeen => DateTime.fromMillisecondsSinceEpoch(firstSeenMs);
  DateTime get lastSeen => DateTime.fromMillisecondsSinceEpoch(lastSeenMs);

  double get effectiveSize =>
      peakSizeUsd > sizeUsd ? peakSizeUsd : sizeUsd;

  double get ageHours {
    final now = DateTime.now().millisecondsSinceEpoch;
    return math.max(0, (now - firstSeenMs) / (3600 * 1000));
  }

  double get ageDays => ageHours / 24;

  String get ageLabel {
    final h = ageHours;
    if (h < 1) return '${(h * 60).round()}m open';
    if (h < 24) return '${h.toStringAsFixed(h < 10 ? 1 : 0)}h open';
    final d = ageDays;
    final remH = (h % 24).round();
    if (remH == 0) return '${d.toStringAsFixed(0)}d open';
    return '${d.floor()}d ${remH}h open';
  }

  /// Rounded key so tiny price noise does not spawn duplicates.
  String get key {
    final rounded = _roundPrice(price);
    return '$pair|$side|$rounded';
  }

  static String _roundPrice(double price) {
    if (price >= 1000) return price.toStringAsFixed(0);
    if (price >= 100) return price.toStringAsFixed(1);
    if (price >= 1) return price.toStringAsFixed(3);
    return price.toStringAsFixed(5);
  }

  double? get distancePct {
    if (!(markPx > 0) || !(price > 0)) return null;
    return ((price - markPx) / markPx) * 100;
  }

  double? get absDistancePct => distancePct?.abs();

  /// Buy wall below / sell wall above = still waiting for price to arrive.
  bool get stillAhead {
    if (!(markPx > 0) || !(price > 0)) return true;
    if (side == 'Buy') return markPx > price; // support below
    return markPx < price; // resistance above
  }

  MagnetUrgency get urgency {
    if (touched || !stillAhead) return MagnetUrgency.hit;
    final abs = absDistancePct;
    if (abs == null) return MagnetUrgency.far;
    if (abs <= 0.25) return MagnetUrgency.hot;
    if (abs <= 0.75) return MagnetUrgency.near;
    if (abs <= 2.0) return MagnetUrgency.watch;
    return MagnetUrgency.far;
  }

  String get urgencyLabel => switch (urgency) {
        MagnetUrgency.hit => 'HIT',
        MagnetUrgency.hot => 'HOT',
        MagnetUrgency.near => 'NEAR',
        MagnetUrgency.watch => 'WATCH',
        MagnetUrgency.far => 'FAR',
      };

  /// Size floor for the pending list (loose so the page is never empty).
  static const largeMinUsd = 50000.0;

  /// Open longer than 1 day.
  bool get isOlderThanOneDay => ageHours >= 24;

  /// Aged enough to matter (half day+).
  bool get isAged => ageHours >= 6 && effectiveSize >= largeMinUsd;

  /// Older than 1 day AND large.
  bool get isOldAndLarge =>
      isOlderThanOneDay && effectiveSize >= largeMinUsd && stillAhead;

  /// Any large still-waiting wall — main pending list.
  bool get isListable =>
      stillAhead && !touched && effectiveSize >= largeMinUsd;

  bool get isParked => isOldAndLarge;

  bool get isIntentional => isOldAndLarge || isAged;

  MagnetIntent get intent {
    if (touched || !stillAhead) return MagnetIntent.hit;
    if (isOldAndLarge) return MagnetIntent.parked;
    if (isAged) return MagnetIntent.watch;
    return MagnetIntent.fresh;
  }

  String get intentLabel => switch (intent) {
        MagnetIntent.hit => 'HIT',
        MagnetIntent.parked => 'PARKED',
        MagnetIntent.watch => 'STAGED',
        MagnetIntent.fresh => 'FRESH',
      };

  /// Human action line for the decision desk.
  String get decisionLine {
    if (intent == MagnetIntent.hit) {
      return 'Level already tagged — ignore unless it reloads larger.';
    }
    final size = MoneyFormat.usd(effectiveSize);
    final age = ageLabel;
    final abs = absDistancePct;
    final farBit = abs == null
        ? ''
        : abs >= 2
            ? ' · ${abs.toStringAsFixed(1)}% away (far magnet)'
            : ' · ${abs.toStringAsFixed(1)}% away';
    if (side == 'Buy') {
      return '$size buy wall · $age$farBit — likely waiting below to be filled.';
    }
    return '$size sell wall · $age$farBit — likely waiting above to be filled.';
  }

  /// Higher = more decision-relevant: large × long-lived × far × still ahead.
  double get decisionScore {
    final sizeScore = math.log(math.max(effectiveSize, 1)) / math.ln10;
    final ageH = ageHours;
    final ageScore = ageH < 3
        ? 0.45
        : ageH < 12
            ? 0.75
            : ageH < 24
                ? 1.15
                : ageH < 48
                    ? 1.7
                    : ageH < 72
                        ? 2.15
                        : 2.55;

    final abs = absDistancePct ?? 3.0;
    // Far intentional magnets beat fleeting near noise.
    final distanceScore = !stillAhead
        ? 0.35
        : abs < 0.4
            ? 0.55
            : abs < 1.0
                ? 0.85
                : abs < 2.5
                    ? 1.25
                    : abs < 6
                        ? 1.75
                        : abs < 15
                            ? 2.05
                            : 1.55;

    final liveBoost = live
        ? 1.25
        : ageH >= 24
            ? 1.05
            : 0.6;
    final aheadBoost = stillAhead ? 1.25 : 0.4;
    final parkedBoost = isIntentional ? 1.35 : 1.0;
    final majorBoost = _majorBoost(pair);
    return sizeScore *
        ageScore *
        distanceScore *
        liveBoost *
        aheadBoost *
        parkedBoost *
        majorBoost;
  }

  static double _majorBoost(String pair) {
    const majors = {
      'XAUUSD',
      'XAGUSD',
      'USOIL',
      'UKOIL',
      'US30',
      'US500',
      'USTEC',
      'US2000',
      'DE30',
      'UK100',
      'JP225',
      'EURUSD',
      'GBPUSD',
      'USDJPY',
      'AUDUSD',
      'USDCAD',
      'USDCHF',
      'NZDUSD',
      'EURJPY',
      'GBPJPY',
    };
    if (majors.contains(pair)) return 1.35;
    if (pair.startsWith('XAU') || pair.startsWith('XAG')) return 1.25;
    return 1.0;
  }

  PendingMagnet copyWith({
    double? sizeUsd,
    double? markPx,
    int? firstSeenMs,
    int? lastSeenMs,
    bool? live,
    bool? touched,
    double? peakSizeUsd,
  }) {
    return PendingMagnet(
      pair: pair,
      side: side,
      price: price,
      sizeUsd: sizeUsd ?? this.sizeUsd,
      markPx: markPx ?? this.markPx,
      firstSeenMs: firstSeenMs ?? this.firstSeenMs,
      lastSeenMs: lastSeenMs ?? this.lastSeenMs,
      live: live ?? this.live,
      source: source,
      touched: touched ?? this.touched,
      peakSizeUsd: peakSizeUsd ?? this.peakSizeUsd,
    );
  }

  Map<String, dynamic> toJson() => {
        'p': pair,
        's': side,
        'px': price,
        'sz': sizeUsd,
        'm': markPx,
        'f': firstSeenMs,
        'l': lastSeenMs,
        'v': live,
        'src': source,
        'hit': touched,
        'peak': peakSizeUsd,
      };

  factory PendingMagnet.fromJson(Map<String, dynamic> json) {
    final size = (json['sz'] as num?)?.toDouble() ?? 0;
    return PendingMagnet(
      pair: '${json['p'] ?? ''}',
      side: '${json['s'] ?? 'Buy'}',
      price: (json['px'] as num?)?.toDouble() ?? 0,
      sizeUsd: size,
      markPx: (json['m'] as num?)?.toDouble() ?? 0,
      firstSeenMs: (json['f'] as num?)?.toInt() ?? 0,
      lastSeenMs: (json['l'] as num?)?.toInt() ?? 0,
      live: json['v'] == true,
      source: '${json['src'] ?? 'book'}',
      touched: json['hit'] == true,
      peakSizeUsd: (json['peak'] as num?)?.toDouble() ?? size,
    );
  }

  factory PendingMagnet.fromOrder(LargeOrder order, {required bool live}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final orderAt = order.at.millisecondsSinceEpoch;
    final first = orderAt > 0 && orderAt < now ? orderAt : now;
    final size = order.displayUsd;
    return PendingMagnet(
      pair: order.pair,
      side: order.isBuy ? 'Buy' : 'Sell',
      price: order.price,
      sizeUsd: size,
      markPx: order.markPx,
      firstSeenMs: first,
      lastSeenMs: now,
      live: live,
      source: order.source,
      peakSizeUsd: size,
    );
  }
}

/// Remembers large resting walls for many days so intentional magnets stay visible.
class PendingMagnetLog {
  PendingMagnetLog();

  static const prefsKey = 'pendingMagnetsV4';
  /// Keep walls for a week so age can accumulate.
  static const retentionMs = 7 * 24 * 60 * 60 * 1000;
  static const maxItems = 80;
  static const minUsd = 50000.0;

  final List<PendingMagnet> _items = [];
  bool _dirty = false;

  List<PendingMagnet> get items {
    final out = [..._items]..sort(_byDecision);
    return List.unmodifiable(out);
  }

  /// Main pending list: large walls still waiting (no day gate).
  List<PendingMagnet> get listable {
    return items.where((m) => m.isListable).toList();
  }

  /// Aged / parked subset for badges and nav counts.
  List<PendingMagnet> get intentional {
    return items.where((m) => m.isIntentional && m.stillAhead).toList();
  }

  List<PendingMagnet> get oldAndLarge =>
      items.where((m) => m.isOldAndLarge).toList();

  /// Magnets price is closing in on (secondary cue).
  List<PendingMagnet> get approaching {
    return items
        .where(
          (m) =>
              m.stillAhead &&
              (m.urgency == MagnetUrgency.hot ||
                  m.urgency == MagnetUrgency.near ||
                  m.urgency == MagnetUrgency.watch),
        )
        .toList();
  }

  static int _byDecision(PendingMagnet a, PendingMagnet b) {
    final score = b.decisionScore.compareTo(a.decisionScore);
    if (score != 0) return score;
    final age = b.ageHours.compareTo(a.ageHours);
    if (age != 0) return age;
    return b.effectiveSize.compareTo(a.effectiveSize);
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    var raw = prefs.getString(prefsKey);
    raw ??= prefs.getString('pendingMagnetsV3');
    raw ??= prefs.getString('pendingMagnetsV2');
    raw ??= prefs.getString('pendingMagnetsV1');
    _items.clear();
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw);
      if (list is! List) return;
      final cutoff = DateTime.now().millisecondsSinceEpoch - retentionMs;
      for (final row in list) {
        if (row is! Map) continue;
        final item = PendingMagnet.fromJson(Map<String, dynamic>.from(row));
        if (item.lastSeenMs < cutoff && item.firstSeenMs < cutoff) continue;
        if (!ExnessPairs.allPairs.contains(item.pair)) continue;
        if (item.effectiveSize < minUsd) continue;
        _items.add(item);
      }
      _prune();
    } catch (_) {
      _items.clear();
    }
  }

  Future<void> save() async {
    if (!_dirty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      prefsKey,
      jsonEncode(_items.map((e) => e.toJson()).toList()),
    );
    _dirty = false;
  }

  /// Keep magnet distances honest using latest marks even if the wall is gone.
  void refreshMarks(Map<String, double> markByPair) {
    if (markByPair.isEmpty) return;
    var changed = false;
    for (var i = 0; i < _items.length; i++) {
      final mark = markByPair[_items[i].pair] ?? 0;
      if (!(mark > 0)) continue;
      final prior = _items[i];
      final hit = prior.touched || _didTouch(prior.side, prior.price, mark);
      if ((prior.markPx - mark).abs() < 1e-9 && hit == prior.touched) continue;
      _items[i] = prior.copyWith(markPx: mark, touched: hit);
      changed = true;
    }
    if (changed) {
      _dirty = true;
      _prune();
    }
  }

  /// Merge current open walls. Keeps peak size + earliest first-seen age.
  void ingest(Iterable<LargeOrder> orders, {Map<String, double>? marks}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final liveKeys = <String>{};
    if (marks != null && marks.isNotEmpty) {
      refreshMarks(marks);
    }

    for (final order in orders) {
      if (order.status != OrderStatus.open &&
          order.status != OrderStatus.partial) {
        continue;
      }
      if (!(order.displayUsd >= minUsd)) continue;
      if (!ExnessPairs.allPairs.contains(order.pair)) continue;
      if (!(order.price > 0)) continue;

      final mark = order.markPx > 0
          ? order.markPx
          : (marks?[order.pair] ?? 0);
      final next = PendingMagnet.fromOrder(
        order.copyWith(markPx: mark),
        live: true,
      );
      liveKeys.add(next.key);
      final idx = _items.indexWhere((m) => m.key == next.key);
      if (idx < 0) {
        _items.add(
          next.copyWith(
            touched: _didTouch(next.side, next.price, mark),
            peakSizeUsd: next.sizeUsd,
          ),
        );
      } else {
        final prior = _items[idx];
        final peak = math.max(prior.peakSizeUsd, order.displayUsd);
        final peakOrSize = math.max(prior.sizeUsd, order.displayUsd);
        final earlierFirst = math.min(prior.firstSeenMs, next.firstSeenMs);
        _items[idx] = prior.copyWith(
          sizeUsd: peakOrSize,
          peakSizeUsd: peak,
          markPx: mark > 0 ? mark : prior.markPx,
          firstSeenMs: earlierFirst,
          lastSeenMs: now,
          live: true,
          touched: prior.touched ||
              _didTouch(prior.side, prior.price, mark > 0 ? mark : prior.markPx),
        );
      }
    }

    for (var i = 0; i < _items.length; i++) {
      if (!liveKeys.contains(_items[i].key) && _items[i].live) {
        // Stay remembered; only flip live flag — keep age clock.
        _items[i] = _items[i].copyWith(live: false, lastSeenMs: now);
      }
    }

    _dedupePerPairSide();
    _prune();
    _dirty = true;
  }

  static bool _didTouch(String side, double price, double mark) {
    if (!(mark > 0) || !(price > 0)) return false;
    if (side == 'Buy') return mark <= price * 1.0005;
    return mark >= price * 0.9995;
  }

  /// Keep farthest large + longest + highest decision score per pair+side.
  void _dedupePerPairSide() {
    final groups = <String, List<PendingMagnet>>{};
    for (final item in _items) {
      final g = '${item.pair}|${item.side}';
      (groups[g] ??= []).add(item);
    }
    final kept = <PendingMagnet>[];
    for (final list in groups.values) {
      if (list.length <= 3) {
        kept.addAll(list);
        continue;
      }
      final pick = <String, PendingMagnet>{};
      final byScore = [...list]..sort(_byDecision);
      pick[byScore.first.key] = byScore.first;

      final farthest = [...list]..sort((a, b) {
        final aa = a.absDistancePct ?? 0;
        final bb = b.absDistancePct ?? 0;
        return bb.compareTo(aa);
      });
      pick[farthest.first.key] = farthest.first;

      final oldest = [...list]..sort((a, b) => b.ageHours.compareTo(a.ageHours));
      pick[oldest.first.key] = oldest.first;

      final biggest = [...list]
        ..sort((a, b) => b.effectiveSize.compareTo(a.effectiveSize));
      pick[biggest.first.key] = biggest.first;

      for (final m in list) {
        if (m.isIntentional || m.isParked) pick[m.key] = m;
      }
      kept.addAll(pick.values);
    }
    _items
      ..clear()
      ..addAll(kept);
  }

  void _prune() {
    final cutoff = DateTime.now().millisecondsSinceEpoch - retentionMs;
    _items.removeWhere((m) {
      if (m.effectiveSize < minUsd) return true;
      // Drop only if both first/last are outside retention.
      if (m.lastSeenMs < cutoff && m.firstSeenMs < cutoff) return true;
      // Drop short-lived ghosts that are no longer live.
      if (!m.live && m.ageHours < 6 && m.lastSeenMs < cutoff ~/ 2) return true;
      return false;
    });
    _items.sort(_byDecision);
    if (_items.length > maxItems) {
      _items.removeRange(maxItems, _items.length);
    }
  }
}
