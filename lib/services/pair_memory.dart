import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/exness_pairs.dart';
import '../models/large_order.dart';
import 'decision_engine.dart';
import 'money_format.dart';

/// One hour of observed big-buy / big-sell pressure for a pair.
class PairHourSample {
  const PairHourSample({
    required this.hourIndex,
    required this.buyUsd,
    required this.sellUsd,
    required this.dayVolumeUsd,
    required this.buyHits,
    required this.sellHits,
    required this.samples,
  });

  /// Hours since Unix epoch.
  final int hourIndex;
  final double buyUsd;
  final double sellUsd;
  final double dayVolumeUsd;
  final int buyHits;
  final int sellHits;
  final int samples;

  DateTime get at =>
      DateTime.fromMillisecondsSinceEpoch(hourIndex * 3600 * 1000);

  Map<String, dynamic> toJson() => {
        'h': hourIndex,
        'b': buyUsd,
        's': sellUsd,
        'd': dayVolumeUsd,
        'bh': buyHits,
        'sh': sellHits,
        'n': samples,
      };

  factory PairHourSample.fromJson(Map<String, dynamic> json) {
    return PairHourSample(
      hourIndex: (json['h'] as num?)?.toInt() ?? 0,
      buyUsd: (json['b'] as num?)?.toDouble() ?? 0,
      sellUsd: (json['s'] as num?)?.toDouble() ?? 0,
      dayVolumeUsd: (json['d'] as num?)?.toDouble() ?? 0,
      buyHits: (json['bh'] as num?)?.toInt() ?? 0,
      sellHits: (json['sh'] as num?)?.toInt() ?? 0,
      samples: (json['n'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Live + recent + learned view for one Exness pair.
class PairInsight {
  const PairInsight({
    required this.pair,
    required this.liveBuyUsd,
    required this.liveSellUsd,
    required this.liveDayVolumeUsd,
    required this.liveSide,
    required this.liveConfidence,
    required this.liveGrade,
    required this.h6BuyUsd,
    required this.h6SellUsd,
    required this.h24BuyUsd,
    required this.h24SellUsd,
    required this.h48BuyUsd,
    required this.h48SellUsd,
    required this.learnedSide,
    required this.learnedBuyHits,
    required this.learnedSellHits,
    required this.hoursSampled,
    required this.sampleCount,
    required this.firstSample,
    required this.lastSample,
    required this.summary,
  });

  final String pair;
  final double liveBuyUsd;
  final double liveSellUsd;
  final double liveDayVolumeUsd;
  final String liveSide;
  final int liveConfidence;
  final String liveGrade;
  final double h6BuyUsd;
  final double h6SellUsd;
  final double h24BuyUsd;
  final double h24SellUsd;
  final double h48BuyUsd;
  final double h48SellUsd;
  final String learnedSide;
  final int learnedBuyHits;
  final int learnedSellHits;
  final int hoursSampled;
  final int sampleCount;
  final DateTime? firstSample;
  final DateTime? lastSample;
  final String summary;

  double get liveFlow => liveBuyUsd + liveSellUsd;
  bool get hasMemory => hoursSampled > 0;
}

/// Rolling 48h memory of pair pressure so the desk can learn lean over time.
class PairMemoryStore {
  PairMemoryStore();

  static const prefsKey = 'pairMemoryV1';
  static const retentionHours = 48;
  static const _minHoursForLearn = 3;

  final Map<String, List<PairHourSample>> _byPair = {};
  bool _dirty = false;

  Map<String, String> get learnedSides {
    final out = <String, String>{};
    for (final pair in _byPair.keys) {
      final side = learnedSideOf(pair);
      if (side == 'Buy' || side == 'Sell') out[pair] = side;
    }
    return out;
  }

  int learnedHoursOf(String pair) => _hoursInWindow(pair, retentionHours).length;

  String learnedSideOf(String pair) {
    final hours = _hoursInWindow(pair, retentionHours);
    if (hours.length < _minHoursForLearn) return 'Neutral';
    var buyHits = 0;
    var sellHits = 0;
    for (final h in hours) {
      buyHits += h.buyHits;
      sellHits += h.sellHits;
    }
    final total = buyHits + sellHits;
    if (total < 4) return 'Neutral';
    if (buyHits >= sellHits * 1.35) return 'Buy';
    if (sellHits >= buyHits * 1.35) return 'Sell';
    return 'Neutral';
  }

  List<String> searchPairs(String query, {int limit = 12}) {
    final q = query.trim().toUpperCase();
    if (q.isEmpty) return const [];
    final exact = <String>[];
    final starts = <String>[];
    final contains = <String>[];
    for (final pair in ExnessPairs.allPairs) {
      final up = pair.toUpperCase();
      final label = ExnessPairs.label(pair).toUpperCase();
      final group = ExnessPairs.groupOf(pair).toUpperCase();
      if (up == q) {
        exact.add(pair);
      } else if (up.startsWith(q) || label.startsWith(q)) {
        starts.add(pair);
      } else if (up.contains(q) || label.contains(q) || group.contains(q)) {
        contains.add(pair);
      }
    }
    return [...exact, ...starts, ...contains].take(limit).toList();
  }

  PairInsight insight({
    required String pair,
    required PairVolumeStat? live,
    String? heldSide,
  }) {
    final buy = live?.buyUsd ?? 0;
    final sell = live?.sellUsd ?? 0;
    final day = live?.dayVolumeUsd ?? 0;
    final side = heldSide ??
        live?.heldSide ??
        DecisionEngine.clearSide(buy, sell);
    final learned = learnedSideOf(pair);
    final hours = learnedHoursOf(pair);
    final confidence = DecisionEngine.pairConviction(
      buyUsd: buy,
      sellUsd: sell,
      dayVolumeUsd: day,
      pair: pair,
      learnedSide: learned,
      learnedHours: hours,
    );
    final h6 = _windowTotals(pair, 6);
    final h24 = _windowTotals(pair, 24);
    final h48 = _windowTotals(pair, retentionHours);
    final samples = _hoursInWindow(pair, retentionHours);
    var buyHits = 0;
    var sellHits = 0;
    for (final h in samples) {
      buyHits += h.buyHits;
      sellHits += h.sellHits;
    }
    DateTime? first;
    DateTime? last;
    if (samples.isNotEmpty) {
      first = samples.first.at;
      last = samples.last.at;
    }

    final grade = DecisionEngine.gradeFor(confidence);
    final summary = _buildSummary(
      pair: pair,
      liveSide: side,
      liveBuy: buy,
      liveSell: sell,
      liveDay: day,
      learned: learned,
      hours: hours,
      h6Buy: h6.$1,
      h6Sell: h6.$2,
    );

    return PairInsight(
      pair: pair,
      liveBuyUsd: buy,
      liveSellUsd: sell,
      liveDayVolumeUsd: day,
      liveSide: side,
      liveConfidence: confidence,
      liveGrade: grade,
      h6BuyUsd: h6.$1,
      h6SellUsd: h6.$2,
      h24BuyUsd: h24.$1,
      h24SellUsd: h24.$2,
      h48BuyUsd: h48.$1,
      h48SellUsd: h48.$2,
      learnedSide: learned,
      learnedBuyHits: buyHits,
      learnedSellHits: sellHits,
      hoursSampled: hours,
      sampleCount: samples.fold<int>(0, (n, h) => n + h.samples),
      firstSample: first,
      lastSample: last,
      summary: summary,
    );
  }

  void ingest(Iterable<PairVolumeStat> rows, {DateTime? at}) {
    final now = at ?? DateTime.now();
    final hourIndex = now.millisecondsSinceEpoch ~/ (3600 * 1000);
    final cutoff = hourIndex - retentionHours;
    for (final row in rows) {
      if (row.buyUsd <= 0 && row.sellUsd <= 0 && row.dayVolumeUsd <= 0) {
        continue;
      }
      final side = DecisionEngine.clearSide(row.buyUsd, row.sellUsd);
      final list = _byPair.putIfAbsent(row.pair, () => <PairHourSample>[]);
      list.removeWhere((h) => h.hourIndex < cutoff);
      final idx = list.indexWhere((h) => h.hourIndex == hourIndex);
      if (idx < 0) {
        list.add(
          PairHourSample(
            hourIndex: hourIndex,
            buyUsd: row.buyUsd,
            sellUsd: row.sellUsd,
            dayVolumeUsd: row.dayVolumeUsd,
            buyHits: side == 'Buy' ? 1 : 0,
            sellHits: side == 'Sell' ? 1 : 0,
            samples: 1,
          ),
        );
        list.sort((a, b) => a.hourIndex.compareTo(b.hourIndex));
      } else {
        final prior = list[idx];
        list[idx] = PairHourSample(
          hourIndex: hourIndex,
          buyUsd: row.buyUsd > prior.buyUsd ? row.buyUsd : prior.buyUsd,
          sellUsd: row.sellUsd > prior.sellUsd ? row.sellUsd : prior.sellUsd,
          dayVolumeUsd: row.dayVolumeUsd > prior.dayVolumeUsd
              ? row.dayVolumeUsd
              : prior.dayVolumeUsd,
          buyHits: prior.buyHits + (side == 'Buy' ? 1 : 0),
          sellHits: prior.sellHits + (side == 'Sell' ? 1 : 0),
          samples: prior.samples + 1,
        );
      }
    }
    _dirty = true;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(prefsKey);
    _byPair.clear();
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final cutoff =
          DateTime.now().millisecondsSinceEpoch ~/ (3600 * 1000) - retentionHours;
      decoded.forEach((key, value) {
        if (value is! List) return;
        final pair = '$key';
        if (ExnessPairs.of(pair) == null) return;
        final hours = <PairHourSample>[];
        for (final row in value) {
          if (row is! Map) continue;
          final sample = PairHourSample.fromJson(
            row.map((k, v) => MapEntry('$k', v)),
          );
          if (sample.hourIndex >= cutoff) hours.add(sample);
        }
        if (hours.isNotEmpty) {
          hours.sort((a, b) => a.hourIndex.compareTo(b.hourIndex));
          _byPair[pair] = hours;
        }
      });
    } catch (_) {
      _byPair.clear();
    }
  }

  Future<void> save({bool force = false}) async {
    if (!_dirty && !force) return;
    final prefs = await SharedPreferences.getInstance();
    final payload = <String, dynamic>{};
    _byPair.forEach((pair, hours) {
      if (hours.isEmpty) return;
      payload[pair] = hours.map((h) => h.toJson()).toList();
    });
    await prefs.setString(prefsKey, jsonEncode(payload));
    _dirty = false;
  }

  List<PairHourSample> _hoursInWindow(String pair, int hoursBack) {
    final list = _byPair[pair];
    if (list == null || list.isEmpty) return const [];
    final cutoff =
        DateTime.now().millisecondsSinceEpoch ~/ (3600 * 1000) - hoursBack;
    return list.where((h) => h.hourIndex >= cutoff).toList();
  }

  (double, double) _windowTotals(String pair, int hoursBack) {
    var buy = 0.0;
    var sell = 0.0;
    for (final h in _hoursInWindow(pair, hoursBack)) {
      buy += h.buyUsd;
      sell += h.sellUsd;
    }
    return (buy, sell);
  }

  static String _buildSummary({
    required String pair,
    required String liveSide,
    required double liveBuy,
    required double liveSell,
    required double liveDay,
    required String learned,
    required int hours,
    required double h6Buy,
    required double h6Sell,
  }) {
    final nowBit = liveBuy <= 0 && liveSell <= 0 && liveDay <= 0
        ? 'No live walls yet'
        : 'Now $liveSide · buy ${MoneyFormat.usd(liveBuy)} / sell ${MoneyFormat.usd(liveSell)} · today ${MoneyFormat.usd(liveDay)}';
    final recentSide = DecisionEngine.clearSide(h6Buy, h6Sell);
    final recentBit = h6Buy <= 0 && h6Sell <= 0
        ? 'Last 6h: no stored pressure yet'
        : 'Last 6h lean $recentSide · buy ${MoneyFormat.usd(h6Buy)} / sell ${MoneyFormat.usd(h6Sell)}';
    final learnBit = hours < _minHoursForLearn
        ? 'Learning… need a few more hours of samples'
        : learned == 'Neutral'
            ? '48h memory mixed ($hours h)'
            : '48h learned $learned bias ($hours h)';
    return '$pair · $nowBit · $recentBit · $learnBit';
  }
}
