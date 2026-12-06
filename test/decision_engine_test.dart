import 'package:flutter_test/flutter_test.dart';
import 'package:large_order_observer/models/large_order.dart';
import 'package:large_order_observer/services/decision_engine.dart';

void main() {
  test('ignores thin majority as Neutral', () {
    expect(DecisionEngine.clearSide(120000, 100000), 'Neutral');
    expect(DecisionEngine.clearSide(180000, 100000), 'Buy');
    expect(DecisionEngine.clearSide(100000, 190000), 'Sell');
  });

  test('ignores tiny books', () {
    expect(DecisionEngine.clearSide(70000, 15000), 'Neutral');
  });

  test('grades actionable confidence', () {
    expect(DecisionEngine.gradeFor(85), 'A');
    expect(DecisionEngine.gradeFor(70), 'B');
    expect(DecisionEngine.gradeFor(55), 'C');
    expect(DecisionEngine.gradeFor(40), 'WAIT');
    expect(DecisionEngine.isActionable(68), isTrue);
    expect(DecisionEngine.isActionable(60), isFalse);
  });

  test('ranks agreeing clear pairs ahead of opposing volume', () {
    final weakOppose = PairVolumeStat(
      pair: 'EURUSD',
      buyUsd: 50000,
      sellUsd: 400000,
      dayVolumeUsd: 8e9,
    );
    final strongAgree = PairVolumeStat(
      pair: 'XAUUSD',
      buyUsd: 500000,
      sellUsd: 120000,
      dayVolumeUsd: 2e9,
    );
    final ranked = DecisionEngine.rankForQuality(
      [weakOppose, strongAgree],
      preferSide: 'Buy',
    );
    expect(ranked.first.pair, 'XAUUSD');
  });

  test('book side stays Neutral when size-weighted votes disagree', () {
    final side = DecisionEngine.bookSide(
      buyUsd: 900000,
      sellUsd: 400000,
      buyFlowVotes: 100000,
      sellFlowVotes: 800000,
      buyPairVotes: 3,
      sellPairVotes: 1,
    );
    expect(side, 'Neutral');
  });

  test('evaluate requires top-pair consensus for TAKE', () {
    final rows = [
      PairVolumeStat(pair: 'XAUUSD', buyUsd: 550000, sellUsd: 150000, dayVolumeUsd: 2e9),
      PairVolumeStat(pair: 'EURUSD', buyUsd: 80000, sellUsd: 700000, dayVolumeUsd: 6e9),
      PairVolumeStat(pair: 'GBPUSD', buyUsd: 70000, sellUsd: 650000, dayVolumeUsd: 5e9),
      PairVolumeStat(pair: 'USDJPY', buyUsd: 60000, sellUsd: 500000, dayVolumeUsd: 4e9),
    ];
    final held = {
      for (final row in rows)
        row.pair: DecisionEngine.clearSide(row.buyUsd, row.sellUsd),
    };
    final decision = DecisionEngine.evaluate(
      buyUsd: 900000,
      sellUsd: 500000,
      rows: rows,
      held: held,
    );
    // One buy metal vs many strong sell FX — do not TAKE.
    expect(decision.actionable, isFalse);
  });

  test('evaluate takes clean aligned market', () {
    final rows = [
      PairVolumeStat(pair: 'XAUUSD', buyUsd: 700000, sellUsd: 150000, dayVolumeUsd: 3e9),
      PairVolumeStat(pair: 'XAGUSD', buyUsd: 450000, sellUsd: 100000, dayVolumeUsd: 1e9),
      PairVolumeStat(pair: 'XPTUSD', buyUsd: 300000, sellUsd: 80000, dayVolumeUsd: 5e8),
    ];
    final held = {
      for (final row in rows)
        row.pair: DecisionEngine.clearSide(row.buyUsd, row.sellUsd),
    };
    final decision = DecisionEngine.evaluate(
      buyUsd: 1600000,
      sellUsd: 350000,
      rows: rows,
      held: held,
    );
    expect(decision.side, 'Buy');
    expect(decision.actionable, isTrue);
    expect(decision.grade == 'A' || decision.grade == 'B', isTrue);
    expect(decision.pair, isNotNull);
  });
}
