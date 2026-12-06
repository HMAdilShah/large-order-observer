import 'package:flutter_test/flutter_test.dart';
import 'package:large_order_observer/services/apex_signal_log.dart';

void main() {
  test('records new A+ and dedupes same lean inside window', () {
    final log = ApexSignalLog();
    final first = ApexSignal(
      pair: 'XAUUSD',
      side: 'Sell',
      confidence: 90,
      grade: 'A+',
      buyUsd: 1e5,
      sellUsd: 6e5,
      dayVolumeUsd: 1e9,
      atMs: DateTime.now().millisecondsSinceEpoch,
      source: 'setup',
    );
    expect(log.record(first), isTrue);
    expect(log.record(first), isFalse);
    expect(log.items.length, 1);
    expect(log.items.first.pair, 'XAUUSD');
  });
}
