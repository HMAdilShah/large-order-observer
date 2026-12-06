import 'package:flutter_test/flutter_test.dart';
import 'package:large_order_observer/models/large_order.dart';
import 'package:large_order_observer/services/decision_engine.dart';

void main() {
  test('ignores thin majority as Neutral', () {
    expect(DecisionEngine.clearSide(110000, 100000), 'Neutral');
    expect(DecisionEngine.clearSide(160000, 100000), 'Buy');
    expect(DecisionEngine.clearSide(100000, 170000), 'Sell');
  });

  test('ignores tiny books', () {
    expect(DecisionEngine.clearSide(40000, 10000), 'Neutral');
  });

  test('grades actionable confidence', () {
    expect(DecisionEngine.gradeFor(80), 'A');
    expect(DecisionEngine.gradeFor(66), 'B');
    expect(DecisionEngine.gradeFor(52), 'C');
    expect(DecisionEngine.gradeFor(40), 'WAIT');
    expect(DecisionEngine.isActionable(64), isTrue);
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

  test('book side stays Neutral when pair votes disagree', () {
    final side = DecisionEngine.bookSide(
      buyUsd: 900000,
      sellUsd: 400000,
      buyPairVotes: 1,
      sellPairVotes: 5,
    );
    expect(side, 'Neutral');
  });
}
