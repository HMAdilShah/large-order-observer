import '../data/exness_pairs.dart';
import '../models/large_order.dart';

class MarketDecision {
  const MarketDecision({
    required this.side,
    required this.pair,
    required this.confidence,
    required this.grade,
    required this.actionable,
    required this.reason,
    required this.buyUsd,
    required this.sellUsd,
    required this.topAgree,
    required this.groupAgree,
    required this.rankedPairs,
  });

  final String side;
  final String? pair;
  final int confidence;
  final String grade;
  final bool actionable;
  final String reason;
  final double buyUsd;
  final double sellUsd;
  final int topAgree;
  final int groupAgree;
  final List<String> rankedPairs;
}

/// Higher-conviction order-flow scoring for steadier, higher-quality follows.
class DecisionEngine {
  DecisionEngine._();

  /// ~20 min latch.
  static const holdMs = 20 * 60 * 1000;

  /// Clear edge: side A at least 55% larger than side B.
  static const clearMargin = 1.55;

  /// Flips need a still clearer opposite edge.
  static const flipMargin = 1.75;

  /// Ignore tiny books for direction.
  static const minBookUsd = 100000.0;

  /// Entry needs lead pair conviction at least this high.
  static const minLeadConviction = 64;

  /// Overall TAKE threshold (grade B+).
  static const actionableScore = 68;

  /// Opposite confirms before flip.
  static const flipConfirmsNeeded = 3;

  /// At least this many of top-3 quality pairs must agree with the side.
  static const minTopAgree = 2;

  static String clearSide(
    double buyUsd,
    double sellUsd, {
    double margin = clearMargin,
  }) {
    final total = buyUsd + sellUsd;
    if (total < minBookUsd) return 'Neutral';
    if (buyUsd > sellUsd * margin) return 'Buy';
    if (sellUsd > buyUsd * margin) return 'Sell';
    return 'Neutral';
  }

  static double imbalanceRatio(double buyUsd, double sellUsd) {
    final hi = buyUsd > sellUsd ? buyUsd : sellUsd;
    final lo = buyUsd > sellUsd ? sellUsd : buyUsd;
    if (hi <= 0) return 0;
    if (lo <= 0) return 4;
    return hi / lo;
  }

  /// Share of the dominant side in the book (0.5 = flat, 1.0 = one-sided).
  static double dominanceShare(double buyUsd, double sellUsd) {
    final total = buyUsd + sellUsd;
    if (total <= 0) return 0.5;
    final hi = buyUsd > sellUsd ? buyUsd : sellUsd;
    return hi / total;
  }

  static int pairConviction({
    required double buyUsd,
    required double sellUsd,
    required double dayVolumeUsd,
    String? preferSide,
    String? pair,
  }) {
    final total = buyUsd + sellUsd;
    if (total <= 0) return 0;

    final side = clearSide(buyUsd, sellUsd);
    final ratio = imbalanceRatio(buyUsd, sellUsd);
    final share = dominanceShare(buyUsd, sellUsd);

    var score = 0.0;

    if (side != 'Neutral') {
      score += 30;
      score += ((ratio - 1) * 16).clamp(0, 26);
      score += ((share - 0.55) * 80).clamp(0, 16);
    } else {
      // Chop / thin edge — keep score low.
      score += (ratio * 4).clamp(0, 10);
      if (share < 0.58) score -= 8;
    }

    if (total >= 750000) {
      score += 18;
    } else if (total >= 300000) {
      score += 14;
    } else if (total >= minBookUsd) {
      score += 10;
    } else if (total >= 40000) {
      score += 3;
    }

    if (dayVolumeUsd >= 5e9) {
      score += 12;
    } else if (dayVolumeUsd >= 1e9) {
      score += 9;
    } else if (dayVolumeUsd >= 2e8) {
      score += 6;
    } else if (dayVolumeUsd > 0) {
      score += 2;
    }

    if (preferSide == 'Buy' || preferSide == 'Sell') {
      if (side == preferSide) {
        score += 18;
      } else if (side == 'Neutral') {
        score += 1;
      } else {
        score -= 22;
      }
    }

    return score.round().clamp(0, 100);
  }

  static String gradeFor(int confidence) {
    if (confidence >= 82) return 'A';
    if (confidence >= actionableScore) return 'B';
    if (confidence >= 52) return 'C';
    return 'WAIT';
  }

  static bool isActionable(int confidence) => confidence >= actionableScore;

  static String sideOf(PairVolumeStat row, Map<String, String> held) {
    return held[row.pair] ?? clearSide(row.buyUsd, row.sellUsd);
  }

  static List<PairVolumeStat> rankForQuality(
    List<PairVolumeStat> rows, {
    String? preferSide,
    Map<String, String> held = const {},
  }) {
    final scored = [...rows];
    scored.sort((a, b) {
      final sa = pairConviction(
        buyUsd: a.buyUsd,
        sellUsd: a.sellUsd,
        dayVolumeUsd: a.dayVolumeUsd,
        preferSide: preferSide,
        pair: a.pair,
      );
      final sb = pairConviction(
        buyUsd: b.buyUsd,
        sellUsd: b.sellUsd,
        dayVolumeUsd: b.dayVolumeUsd,
        preferSide: preferSide,
        pair: b.pair,
      );
      if (sb != sa) return sb.compareTo(sa);
      final ta = a.totalFlow * 2 + a.dayVolumeUsd * 0.05;
      final tb = b.totalFlow * 2 + b.dayVolumeUsd * 0.05;
      return tb.compareTo(ta);
    });
    return scored;
  }

  static String bookSide({
    required double buyUsd,
    required double sellUsd,
    required double buyFlowVotes,
    required double sellFlowVotes,
    required int buyPairVotes,
    required int sellPairVotes,
  }) {
    final clear = clearSide(buyUsd, sellUsd);
    if (clear == 'Neutral') return 'Neutral';

    // Size-weighted disagreement blocks the call.
    if (clear == 'Buy' && sellFlowVotes > buyFlowVotes * 1.05) return 'Neutral';
    if (clear == 'Sell' && buyFlowVotes > sellFlowVotes * 1.05) return 'Neutral';

    // Pair-count disagreement also blocks.
    if (clear == 'Buy' && sellPairVotes > buyPairVotes + 1) return 'Neutral';
    if (clear == 'Sell' && buyPairVotes > sellPairVotes + 1) return 'Neutral';

    // Dominance must be decisive (not 52/48 dressed up by margin).
    if (dominanceShare(buyUsd, sellUsd) < 0.58) return 'Neutral';

    return clear;
  }

  static int groupAgreement({
    required List<PairVolumeStat> rows,
    required String side,
    required String? focusPair,
    required Map<String, String> held,
  }) {
    if (focusPair == null || focusPair.isEmpty) return 0;
    final group = ExnessPairs.groupOf(focusPair);
    var agree = 0;
    for (final row in rows) {
      if (ExnessPairs.groupOf(row.pair) != group) continue;
      if (sideOf(row, held) == side) agree += 1;
    }
    return agree;
  }

  /// Build a full market decision from current books.
  static MarketDecision evaluate({
    required double buyUsd,
    required double sellUsd,
    required List<PairVolumeStat> rows,
    required Map<String, String> held,
    String? latchedSide,
    int heldMs = 0,
  }) {
    var buyPairVotes = 0;
    var sellPairVotes = 0;
    var buyFlowVotes = 0.0;
    var sellFlowVotes = 0.0;
    for (final row in rows) {
      final side = sideOf(row, held);
      if (side == 'Buy') {
        buyPairVotes += 1;
        buyFlowVotes += row.totalFlow;
      } else if (side == 'Sell') {
        sellPairVotes += 1;
        sellFlowVotes += row.totalFlow;
      }
    }

    final rawSide = bookSide(
      buyUsd: buyUsd,
      sellUsd: sellUsd,
      buyFlowVotes: buyFlowVotes,
      sellFlowVotes: sellFlowVotes,
      buyPairVotes: buyPairVotes,
      sellPairVotes: sellPairVotes,
    );

    final prefer = rawSide != 'Neutral'
        ? rawSide
        : (latchedSide == 'Buy' || latchedSide == 'Sell' ? latchedSide : null);

    final quality = rankForQuality(rows, preferSide: prefer, held: held);
    final best = quality.where((row) {
      if (prefer == null) return row.totalFlow > 0;
      return sideOf(row, held) == prefer;
    }).firstOrNull ??
        quality.firstOrNull;

    final leadSide =
        best == null ? null : sideOf(best, held);
    final leadConviction = best == null
        ? 0
        : pairConviction(
            buyUsd: best.buyUsd,
            sellUsd: best.sellUsd,
            dayVolumeUsd: best.dayVolumeUsd,
            preferSide: rawSide == 'Neutral' ? null : rawSide,
            pair: best.pair,
          );

    final top3 = quality.take(3).toList();
    final topAgree = rawSide == 'Neutral'
        ? 0
        : top3.where((row) => sideOf(row, held) == rawSide).length;

    final groupAgree = rawSide == 'Neutral' || best == null
        ? 0
        : groupAgreement(
            rows: rows,
            side: rawSide,
            focusPair: best.pair,
            held: held,
          );

    final livePairs = buyPairVotes + sellPairVotes;
    final agreePairs =
        rawSide == 'Buy' ? buyPairVotes : rawSide == 'Sell' ? sellPairVotes : 0;

    var confidence = 0;
    var reason = 'Edge too thin — wait';

    if (rawSide == 'Neutral') {
      confidence = pairConviction(
        buyUsd: buyUsd,
        sellUsd: sellUsd,
        dayVolumeUsd: 0,
      ).clamp(0, 42);
      reason = dominanceShare(buyUsd, sellUsd) < 0.58
          ? 'Book is mixed — skip chop'
          : 'No clear big-buy/big-sell edge yet';
    } else {
      confidence = pairConviction(
        buyUsd: buyUsd,
        sellUsd: sellUsd,
        dayVolumeUsd: 0,
        preferSide: rawSide,
      );

      if (leadSide == rawSide) {
        confidence += 10;
      } else if (leadSide != null && leadSide != 'Neutral') {
        confidence -= 18;
      }

      if (leadConviction >= minLeadConviction) {
        confidence += 8;
      } else {
        confidence -= 14;
        reason = 'Lead pair edge too weak';
      }

      if (topAgree >= minTopAgree) {
        confidence += 10;
      } else {
        confidence -= 16;
        reason = 'Top pairs disagree — wait for consensus';
      }

      if (livePairs > 0) {
        confidence += ((agreePairs / livePairs) * 12).round().clamp(0, 12);
      }

      // Size-weighted vote support.
      final flowAgree =
          rawSide == 'Buy' ? buyFlowVotes : sellFlowVotes;
      final flowOpp =
          rawSide == 'Buy' ? sellFlowVotes : buyFlowVotes;
      if (flowAgree > flowOpp * 1.35) {
        confidence += 8;
      } else if (flowOpp > flowAgree) {
        confidence -= 12;
      }

      if (groupAgree >= 2) {
        confidence += 7;
      }

      // Stamina: same latched side still clear earns a small bonus.
      if (latchedSide == rawSide && heldMs >= 5 * 60 * 1000) {
        confidence += 5;
      }
      if (latchedSide == rawSide && heldMs >= 12 * 60 * 1000) {
        confidence += 4;
      }

      confidence = confidence.clamp(0, 100);
      if (confidence >= actionableScore &&
          leadConviction >= minLeadConviction &&
          topAgree >= minTopAgree &&
          leadSide == rawSide) {
        reason = groupAgree >= 2
            ? 'Strong ${rawSide.toLowerCase()} · group + top pairs agree'
            : 'Strong ${rawSide.toLowerCase()} · book and lead pair agree';
      } else if (reason == 'Edge too thin — wait') {
        reason = 'Setup forming — need cleaner agreement';
      }
    }

    final grade = gradeFor(confidence);
    final actionable = isActionable(confidence) &&
        rawSide != 'Neutral' &&
        leadSide == rawSide &&
        leadConviction >= minLeadConviction &&
        topAgree >= minTopAgree;

    return MarketDecision(
      side: rawSide,
      pair: best?.pair,
      confidence: confidence,
      grade: grade,
      actionable: actionable,
      reason: reason,
      buyUsd: buyUsd,
      sellUsd: sellUsd,
      topAgree: topAgree,
      groupAgree: groupAgree,
      rankedPairs: quality.take(8).map((row) => row.pair).toList(),
    );
  }
}
