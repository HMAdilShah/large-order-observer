import '../models/large_order.dart';

/// Higher-conviction order-flow scoring for steadier, higher-quality follows.
///
/// Rules of thumb that raise win rate vs raw volume chasing:
/// - take a side only on clear imbalance (not a thin majority)
/// - prefer pairs whose local side agrees with the book majority
/// - require absolute size so tiny books cannot force a call
/// - keep calls until the opposite side is clearly stronger
class DecisionEngine {
  DecisionEngine._();

  /// ~20 min latch — middle of the 10–20 min follow window.
  static const holdMs = 20 * 60 * 1000;

  /// Side A must be at least 50% larger than side B to count as clear.
  static const clearMargin = 1.50;

  /// Flips need an even clearer opposite edge.
  static const flipMargin = 1.65;

  /// Ignore books smaller than this for direction calls.
  static const minBookUsd = 75000.0;

  /// Consecutive opposite confirmations required before flipping.
  static const flipConfirmsNeeded = 2;

  static String clearSide(double buyUsd, double sellUsd, {double margin = clearMargin}) {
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

  /// 0–100 quality score for a single pair.
  static int pairConviction({
    required double buyUsd,
    required double sellUsd,
    required double dayVolumeUsd,
    String? preferSide,
  }) {
    final total = buyUsd + sellUsd;
    if (total <= 0) return 0;

    final side = clearSide(buyUsd, sellUsd);
    final ratio = imbalanceRatio(buyUsd, sellUsd);

    var score = 0.0;

    // Clear imbalance is the main edge.
    if (side != 'Neutral') {
      score += 34;
      score += ((ratio - 1) * 18).clamp(0, 28);
    } else {
      score += (ratio * 6).clamp(0, 12);
    }

    // Absolute book size — bigger resting money is more trustworthy.
    if (total >= 500000) {
      score += 18;
    } else if (total >= 200000) {
      score += 14;
    } else if (total >= minBookUsd) {
      score += 10;
    } else if (total >= 30000) {
      score += 4;
    }

    // Day volume confirms the pair is actually active.
    if (dayVolumeUsd >= 5e9) {
      score += 14;
    } else if (dayVolumeUsd >= 1e9) {
      score += 11;
    } else if (dayVolumeUsd >= 2e8) {
      score += 7;
    } else if (dayVolumeUsd > 0) {
      score += 3;
    }

    // Agreement with today's focus side boosts follow quality.
    if (preferSide == 'Buy' || preferSide == 'Sell') {
      if (side == preferSide) {
        score += 16;
      } else if (side == 'Neutral') {
        score += 2;
      } else {
        score -= 18;
      }
    }

    return score.round().clamp(0, 100);
  }

  static String gradeFor(int confidence) {
    if (confidence >= 78) return 'A';
    if (confidence >= 64) return 'B';
    if (confidence >= 50) return 'C';
    return 'WAIT';
  }

  static bool isActionable(int confidence) => confidence >= 64;

  /// Rank pairs for follow quality (not raw volume alone).
  static List<PairVolumeStat> rankForQuality(
    List<PairVolumeStat> rows, {
    String? preferSide,
  }) {
    final scored = [...rows];
    scored.sort((a, b) {
      final sa = pairConviction(
        buyUsd: a.buyUsd,
        sellUsd: a.sellUsd,
        dayVolumeUsd: a.dayVolumeUsd,
        preferSide: preferSide,
      );
      final sb = pairConviction(
        buyUsd: b.buyUsd,
        sellUsd: b.sellUsd,
        dayVolumeUsd: b.dayVolumeUsd,
        preferSide: preferSide,
      );
      if (sb != sa) return sb.compareTo(sa);
      final ta = a.dayVolumeUsd + a.totalFlow * 1.5;
      final tb = b.dayVolumeUsd + b.totalFlow * 1.5;
      return tb.compareTo(ta);
    });
    return scored;
  }

  /// Book-wide side from summed big buy / big sell, with optional pair vote.
  static String bookSide({
    required double buyUsd,
    required double sellUsd,
    required int buyPairVotes,
    required int sellPairVotes,
  }) {
    final clear = clearSide(buyUsd, sellUsd);
    if (clear == 'Neutral') return 'Neutral';

    // Soft confirmation: if clear book side disagrees with most pair votes,
    // stay Neutral instead of forcing a low-quality call.
    if (clear == 'Buy' && sellPairVotes > buyPairVotes + 1) return 'Neutral';
    if (clear == 'Sell' && buyPairVotes > sellPairVotes + 1) return 'Neutral';
    return clear;
  }

  static int overallConfidence({
    required double buyUsd,
    required double sellUsd,
    required String side,
    required String? leadSide,
    required int agreePairs,
    required int livePairs,
  }) {
    if (side == 'Neutral') {
      return pairConviction(
        buyUsd: buyUsd,
        sellUsd: sellUsd,
        dayVolumeUsd: 0,
      ).clamp(0, 45);
    }

    var score = pairConviction(
      buyUsd: buyUsd,
      sellUsd: sellUsd,
      dayVolumeUsd: 0,
      preferSide: side,
    ).toDouble();

    if (leadSide == side) {
      score += 12;
    } else if (leadSide != null && leadSide != 'Neutral' && leadSide != side) {
      score -= 20;
    }

    if (livePairs > 0) {
      final agreeRatio = agreePairs / livePairs;
      score += (agreeRatio * 16).clamp(0, 16);
    }

    return score.round().clamp(0, 100);
  }
}
