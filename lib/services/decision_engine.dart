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
    required this.instruction,
    required this.buyUsd,
    required this.sellUsd,
    required this.topAgree,
    required this.groupAgree,
    required this.sessionQuality,
    required this.battle,
    required this.rankedPairs,
  });

  final String side;
  final String? pair;
  final int confidence;
  final String grade;
  final bool actionable;
  final String reason;
  final String instruction;
  final double buyUsd;
  final double sellUsd;
  final int topAgree;
  final int groupAgree;
  final int sessionQuality;
  final bool battle;
  final List<String> rankedPairs;
}

/// Higher-conviction order-flow scoring — biased to fewer, cleaner TAKEs.
class DecisionEngine {
  DecisionEngine._();

  /// ~20 min latch.
  static const holdMs = 20 * 60 * 1000;

  /// Clear edge: side A at least 40% larger than side B.
  static const clearMargin = 1.40;

  /// Flips need a still clearer opposite edge.
  static const flipMargin = 1.65;

  /// Ignore tiny books for direction.
  static const minBookUsd = 75000.0;

  /// Lead pair must have meaningful today volume.
  static const minLeadDayVolume = 2e7;

  /// Entry needs lead pair conviction at least this high.
  static const minLeadConviction = 62;

  /// Overall TAKE threshold.
  static const actionableScore = 64;

  /// Opposite confirms before flip.
  static const flipConfirmsNeeded = 3;

  /// Fresh TAKE needs this many consecutive actionable polls.
  static const entryConfirmsNeeded = 2;

  /// Very strong setups can TAKE after two confirms.
  static const fastEntryScore = 80;
  static const fastEntryConfirms = 2;

  /// After a flip, block new opposite flips for this long.
  static const flipCooldownMs = 12 * 60 * 1000;

  /// At least this many of top-3 quality pairs must agree with the side.
  static const minTopAgree = 2;

  /// Both sides this large with weak dominance = battle/chop.
  static const battleSideUsd = 280000.0;

  /// Max share one pair may contribute to book flow before concentration penalty.
  static const maxPairConcentration = 0.72;

  /// Lead pair opposite wall must stay under this fraction of the own side.
  static const maxOppWallShare = 0.42;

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

  static double dominanceShare(double buyUsd, double sellUsd) {
    final total = buyUsd + sellUsd;
    if (total <= 0) return 0.5;
    final hi = buyUsd > sellUsd ? buyUsd : sellUsd;
    return hi / total;
  }

  /// True when both sides are large and neither dominates cleanly.
  static bool isBattle(double buyUsd, double sellUsd) {
    if (buyUsd < battleSideUsd || sellUsd < battleSideUsd) return false;
    return dominanceShare(buyUsd, sellUsd) < 0.64;
  }

  /// 0–10 session quality from UTC hour (FX liquidity windows).
  static int sessionQuality([DateTime? now]) {
    final hour = (now ?? DateTime.now().toUtc()).hour;
    // London/NY overlap ~12–16 UTC is best; Asia morning quieter for many FX.
    if (hour >= 12 && hour < 16) return 10;
    if (hour >= 7 && hour < 12) return 8;
    if (hour >= 16 && hour < 20) return 7;
    if (hour >= 0 && hour < 7) return 4;
    return 5;
  }

  static int pairConviction({
    required double buyUsd,
    required double sellUsd,
    required double dayVolumeUsd,
    String? preferSide,
    String? pair,
    String? learnedSide,
    int learnedHours = 0,
  }) {
    final total = buyUsd + sellUsd;
    if (total <= 0) return 0;

    final side = clearSide(buyUsd, sellUsd);
    final ratio = imbalanceRatio(buyUsd, sellUsd);
    final share = dominanceShare(buyUsd, sellUsd);
    final opp = side == 'Buy' ? sellUsd : side == 'Sell' ? buyUsd : 0.0;

    var score = 0.0;

    if (side != 'Neutral') {
      score += 26;
      score += ((ratio - 1) * 14).clamp(0, 22);
      score += ((share - 0.58) * 90).clamp(0, 18);
      // Residual opposite wall on the same pair hurts follow quality.
      if (opp >= ownSide(buyUsd, sellUsd, side) * maxOppWallShare) {
        score -= 14;
      } else if (opp >= 150000) {
        score -= 8;
      } else if (opp >= 80000) {
        score -= 4;
      }
    } else {
      score += (ratio * 3).clamp(0, 8);
      if (share < 0.58) score -= 12;
      if (isBattle(buyUsd, sellUsd)) score -= 14;
    }

    if (total >= 1e6) {
      score += 16;
    } else if (total >= 500000) {
      score += 13;
    } else if (total >= 250000) {
      score += 10;
    } else if (total >= minBookUsd) {
      score += 6;
    } else if (total >= 50000) {
      score += 2;
    }

    if (dayVolumeUsd >= 5e9) {
      score += 12;
    } else if (dayVolumeUsd >= 1e9) {
      score += 9;
    } else if (dayVolumeUsd >= 2e8) {
      score += 6;
    } else if (dayVolumeUsd >= minLeadDayVolume) {
      score += 3;
    } else if (dayVolumeUsd > 0) {
      score += 1;
    } else {
      score -= 6; // no tape confirmation
    }

    if (preferSide == 'Buy' || preferSide == 'Sell') {
      if (side == preferSide) {
        score += 16;
      } else if (side == 'Neutral') {
        score -= 2;
      } else {
        score -= 26;
      }
    }

    // Soft memory from last 1–2 days: reward live lean that matches history.
    if (learnedHours >= 3 &&
        (learnedSide == 'Buy' || learnedSide == 'Sell')) {
      final boost = learnedHours >= 18
          ? 12.0
          : learnedHours >= 10
              ? 9.0
              : learnedHours >= 6
                  ? 6.0
                  : 3.0;
      if (side == learnedSide) {
        score += boost;
      } else if (side != 'Neutral' && side != learnedSide) {
        score -= boost * 0.85;
      }
    }

    return score.round().clamp(0, 100);
  }

  static double ownSide(double buyUsd, double sellUsd, String side) {
    if (side == 'Buy') return buyUsd;
    if (side == 'Sell') return sellUsd;
    return buyUsd > sellUsd ? buyUsd : sellUsd;
  }

  static String gradeFor(int confidence) {
    if (confidence >= 88) return 'A+';
    if (confidence >= 80) return 'A';
    if (confidence >= actionableScore) return 'B';
    if (confidence >= 55) return 'C';
    return 'WAIT';
  }

  static int entryConfirmsFor(int confidence) =>
      confidence >= fastEntryScore ? fastEntryConfirms : entryConfirmsNeeded;

  static bool isActionable(int confidence) => confidence >= actionableScore;

  static bool isTradeGrade(String grade) =>
      grade == 'A+' || grade == 'A' || grade == 'B';

  static String sideOf(PairVolumeStat row, Map<String, String> held) {
    return held[row.pair] ?? clearSide(row.buyUsd, row.sellUsd);
  }

  static bool _isLiquid(PairVolumeStat row) =>
      row.totalFlow >= minBookUsd || row.dayVolumeUsd >= minLeadDayVolume;

  static List<PairVolumeStat> rankForQuality(
    List<PairVolumeStat> rows, {
    String? preferSide,
    Map<String, String> held = const {},
    Map<String, String> learned = const {},
    Map<String, int> learnedHours = const {},
  }) {
    final scored = [...rows];
    scored.sort((a, b) {
      final sa = pairConviction(
        buyUsd: a.buyUsd,
        sellUsd: a.sellUsd,
        dayVolumeUsd: a.dayVolumeUsd,
        preferSide: preferSide,
        pair: a.pair,
        learnedSide: learned[a.pair],
        learnedHours: learnedHours[a.pair] ?? 0,
      );
      final sb = pairConviction(
        buyUsd: b.buyUsd,
        sellUsd: b.sellUsd,
        dayVolumeUsd: b.dayVolumeUsd,
        preferSide: preferSide,
        pair: b.pair,
        learnedSide: learned[b.pair],
        learnedHours: learnedHours[b.pair] ?? 0,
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
    if (isBattle(buyUsd, sellUsd)) return 'Neutral';

    final clear = clearSide(buyUsd, sellUsd);
    if (clear == 'Neutral') return 'Neutral';

    // Book wall side must not conflict with where pair flow is clustering.
    if (clear == 'Buy' && sellFlowVotes > buyFlowVotes * 1.08) return 'Neutral';
    if (clear == 'Sell' && buyFlowVotes > sellFlowVotes * 1.08) return 'Neutral';

    if (clear == 'Buy' && sellPairVotes > buyPairVotes) return 'Neutral';
    if (clear == 'Sell' && buyPairVotes > sellPairVotes) return 'Neutral';

    // Need a cleaner dominance than a thin majority.
    if (dominanceShare(buyUsd, sellUsd) < 0.62) return 'Neutral';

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
      if (!_isLiquid(row)) continue;
      if (ExnessPairs.groupOf(row.pair) != group) continue;
      if (sideOf(row, held) == side) agree += 1;
    }
    return agree;
  }

  static String buildInstruction({
    required bool actionable,
    required String side,
    required String? pair,
    required String grade,
    required String reason,
  }) {
    if (!actionable || pair == null || side == 'Neutral') {
      return 'Do nothing now — $reason';
    }
    final label = ExnessPairs.label(pair);
    return 'Do this now: $side $pair ($label) · grade $grade only';
  }

  /// Build a full market decision from current books.
  static MarketDecision evaluate({
    required double buyUsd,
    required double sellUsd,
    required List<PairVolumeStat> rows,
    required Map<String, String> held,
    String? latchedSide,
    int heldMs = 0,
    DateTime? now,
    Map<String, String> learned = const {},
    Map<String, int> learnedHours = const {},
    double filledBuyUsd = 0,
    double filledSellUsd = 0,
  }) {
    final battle = isBattle(buyUsd, sellUsd);
    final session = sessionQuality(now);

    var buyPairVotes = 0;
    var sellPairVotes = 0;
    var buyFlowVotes = 0.0;
    var sellFlowVotes = 0.0;
    var liquidPairs = 0;
    for (final row in rows) {
      if (!_isLiquid(row)) continue;
      liquidPairs += 1;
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

    final quality = rankForQuality(
      rows,
      preferSide: prefer,
      held: held,
      learned: learned,
      learnedHours: learnedHours,
    );
    final best = quality.where((row) {
      if (!_isLiquid(row)) return false;
      if (prefer == null) return row.totalFlow > 0;
      return sideOf(row, held) == prefer;
    }).firstOrNull ??
        quality.where(_isLiquid).firstOrNull ??
        quality.firstOrNull;

    final leadSide = best == null ? null : sideOf(best, held);
    final leadConviction = best == null
        ? 0
        : pairConviction(
            buyUsd: best.buyUsd,
            sellUsd: best.sellUsd,
            dayVolumeUsd: best.dayVolumeUsd,
            preferSide: rawSide == 'Neutral' ? null : rawSide,
            pair: best.pair,
            learnedSide: learned[best.pair],
            learnedHours: learnedHours[best.pair] ?? 0,
          );

    final top3 = quality.where(_isLiquid).take(3).toList();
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

    final directedPairs = buyPairVotes + sellPairVotes;
    final agreePairs =
        rawSide == 'Buy' ? buyPairVotes : rawSide == 'Sell' ? sellPairVotes : 0;

    // Market memory lean across liquid pairs with history.
    var learnedBuy = 0;
    var learnedSell = 0;
    learned.forEach((pair, side) {
      final hours = learnedHours[pair] ?? 0;
      if (hours < 4) return;
      if (side == 'Buy') learnedBuy += 1;
      if (side == 'Sell') learnedSell += 1;
    });
    final marketLearned = learnedBuy >= learnedSell + 2
        ? 'Buy'
        : learnedSell >= learnedBuy + 2
            ? 'Sell'
            : 'Neutral';

    var confidence = 0;
    var reason = 'Edge too thin — wait';
    var leadOppOk = true;
    var leadLiquidityOk = true;
    var consensusOk = false;
    var concentrationOk = true;

    if (battle) {
      confidence = 24;
      reason = 'Two-sided battle — skip until one side wins';
    } else if (rawSide == 'Neutral') {
      confidence = pairConviction(
        buyUsd: buyUsd,
        sellUsd: sellUsd,
        dayVolumeUsd: 0,
      ).clamp(0, 40);
      reason = dominanceShare(buyUsd, sellUsd) < 0.62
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
        confidence -= 20;
        reason = 'Lead pair fights the book';
      }

      if (leadConviction >= minLeadConviction) {
        confidence += 9;
      } else {
        confidence -= 18;
        reason = 'Lead pair edge too weak';
      }

      // Lead liquidity: thin tape = skip even if walls look big.
      if (best != null && best.dayVolumeUsd < minLeadDayVolume) {
        leadLiquidityOk = false;
        confidence -= 14;
        reason = 'Lead pair today volume too thin';
      }

      // Lead pair must not still have a heavy opposite wall.
      if (best != null) {
        final opp = rawSide == 'Buy' ? best.sellUsd : best.buyUsd;
        final own = rawSide == 'Buy' ? best.buyUsd : best.sellUsd;
        if (own <= 0 || opp > own * maxOppWallShare) {
          leadOppOk = false;
          confidence -= 14;
          reason = 'Lead pair still has a heavy opposite wall';
        }
      }

      // Consensus: top-3 agree, or top-2 + same-group confirmation.
      consensusOk = topAgree >= 3 ||
          (topAgree >= minTopAgree && groupAgree >= 2);
      if (topAgree >= 3) {
        confidence += 12;
      } else if (topAgree >= minTopAgree && groupAgree >= 2) {
        confidence += 10;
      } else if (topAgree >= minTopAgree) {
        confidence += 4;
        confidence -= 8;
        reason = 'Need group confirmation or full top-3 agree';
      } else {
        confidence -= 18;
        reason = 'Top pairs disagree — wait for consensus';
      }

      if (directedPairs > 0) {
        final breadth = agreePairs / directedPairs;
        if (breadth >= 0.67) {
          confidence += 10;
        } else if (breadth >= 0.55) {
          confidence += 5;
        } else {
          confidence -= 10;
          reason = 'Breadth too weak across liquid pairs';
        }
      }

      final flowAgree = rawSide == 'Buy' ? buyFlowVotes : sellFlowVotes;
      final flowOpp = rawSide == 'Buy' ? sellFlowVotes : buyFlowVotes;
      if (flowAgree > flowOpp * 1.55) {
        confidence += 9;
      } else if (flowAgree > flowOpp * 1.25) {
        confidence += 5;
      } else if (flowOpp > flowAgree) {
        confidence -= 14;
        reason = 'Pair flow fights the book side';
      }

      if (groupAgree >= 3) {
        confidence += 10;
      } else if (groupAgree >= 2) {
        confidence += 6;
      }

      // Single-name concentration: one pair owning the book is fragile.
      if (best != null) {
        final bookTotal = buyUsd + sellUsd;
        final leadFlow = best.totalFlow;
        if (bookTotal > 0 && leadFlow / bookTotal > maxPairConcentration) {
          concentrationOk = false;
          confidence -= 10;
          reason = 'Too concentrated in one pair — wait for breadth';
        }
      }

      // Market memory lean: soft but meaningful after enough hours.
      if (marketLearned == rawSide) {
        confidence += 7;
      } else if (marketLearned != 'Neutral' && marketLearned != rawSide) {
        confidence -= 9;
        reason = 'Live side fights 48h learned lean';
      }

      // Recent filled large orders: market often continues that way.
      final filledSide = clearSide(
        filledBuyUsd,
        filledSellUsd,
        margin: 1.25,
      );
      final filledTotal = filledBuyUsd + filledSellUsd;
      if (filledTotal >= minBookUsd) {
        if (filledSide == rawSide) {
          confidence += filledTotal >= 400000 ? 14 : 10;
          reason = 'Recent large fills agree with $rawSide';
        } else if (filledSide != 'Neutral' && filledSide != rawSide) {
          confidence -= 12;
          reason = 'Recent large fills fight the resting book';
        }
      }

      // Session quality: soft boost/penalty, never invents a side alone.
      confidence += (session - 6).clamp(-4, 3);
      if (session <= 4) {
        confidence -= 3;
      }

      if (latchedSide == rawSide && heldMs >= 5 * 60 * 1000) {
        confidence += 4;
      }
      if (latchedSide == rawSide && heldMs >= 12 * 60 * 1000) {
        confidence += 4;
      }

      // Require a minimum liquid universe so noise books don't TAKE.
      if (liquidPairs < 3) {
        confidence -= 10;
        reason = 'Too few liquid pairs online';
      }

      confidence = confidence.clamp(0, 100);
      if (confidence >= actionableScore &&
          leadConviction >= minLeadConviction &&
          consensusOk &&
          leadOppOk &&
          leadLiquidityOk &&
          concentrationOk &&
          leadSide == rawSide) {
        reason = filledSide == rawSide && filledTotal >= minBookUsd
            ? 'Clean ${rawSide.toLowerCase()} · recent large fills + book agree'
            : groupAgree >= 2
                ? 'Clean ${rawSide.toLowerCase()} · group + top pairs agree'
                : 'Clean ${rawSide.toLowerCase()} · book, breadth, and lead agree';
      } else if (reason == 'Edge too thin — wait') {
        reason = 'Setup forming — need cleaner agreement';
      }
    }

    final grade = gradeFor(confidence);
    final actionable = isActionable(confidence) &&
        !battle &&
        rawSide != 'Neutral' &&
        leadSide == rawSide &&
        leadConviction >= minLeadConviction &&
        consensusOk &&
        leadOppOk &&
        leadLiquidityOk &&
        concentrationOk &&
        liquidPairs >= 3 &&
        dominanceShare(buyUsd, sellUsd) >= 0.58;

    final instruction = buildInstruction(
      actionable: actionable,
      side: rawSide,
      pair: best?.pair,
      grade: grade,
      reason: reason,
    );

    return MarketDecision(
      side: rawSide,
      pair: best?.pair,
      confidence: confidence,
      grade: grade,
      actionable: actionable,
      reason: reason,
      instruction: instruction,
      buyUsd: buyUsd,
      sellUsd: sellUsd,
      topAgree: topAgree,
      groupAgree: groupAgree,
      sessionQuality: session,
      battle: battle,
      rankedPairs: quality.take(8).map((row) => row.pair).toList(),
    );
  }
}
