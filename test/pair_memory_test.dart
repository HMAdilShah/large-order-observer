import 'package:flutter_test/flutter_test.dart';
import 'package:large_order_observer/models/large_order.dart';
import 'package:large_order_observer/services/pair_memory.dart';

void main() {
  test('search finds pairs by symbol and label fragment', () {
    final memory = PairMemoryStore();
    expect(memory.searchPairs('xau'), contains('XAUUSD'));
    expect(memory.searchPairs('USDJPY').first, 'USDJPY');
  });

  test('ingesting samples builds a learned lean over hours', () {
    final memory = PairMemoryStore();
    final base = DateTime.utc(2026, 12, 5, 10);
    for (var i = 0; i < 8; i++) {
      memory.ingest(
        [
          const PairVolumeStat(
            pair: 'XAUUSD',
            buyUsd: 80000,
            sellUsd: 420000,
            dayVolumeUsd: 5e8,
          ),
        ],
        at: base.add(Duration(hours: i)),
      );
    }
    expect(memory.learnedSideOf('XAUUSD'), 'Sell');
    expect(memory.learnedHoursOf('XAUUSD'), greaterThanOrEqualTo(3));

    final insight = memory.insight(
      pair: 'XAUUSD',
      live: const PairVolumeStat(
        pair: 'XAUUSD',
        buyUsd: 90000,
        sellUsd: 500000,
        dayVolumeUsd: 6e8,
      ),
    );
    expect(insight.learnedSide, 'Sell');
    expect(insight.liveSide, 'Sell');
    expect(insight.hoursSampled, greaterThanOrEqualTo(3));
    expect(insight.summary, contains('XAUUSD'));
  });
}
