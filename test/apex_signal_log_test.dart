import 'package:flutter_test/flutter_test.dart';
import 'package:large_order_observer/services/apex_signal_log.dart';

ApexSignal _take({required int atMs, String pair = 'XAUUSD'}) {
  return ApexSignal(
    pair: pair,
    side: 'Buy',
    confidence: 80,
    grade: 'A',
    buyUsd: 1,
    sellUsd: 0,
    dayVolumeUsd: 1,
    atMs: atMs,
    source: 'take',
  );
}

void main() {
  test('rejects and clears takes older than 3 hours', () {
    final log = ApexSignalLog();
    final now = DateTime.now().millisecondsSinceEpoch;

    expect(
      log.record(
        _take(atMs: now - ApexSignalLog.takeRetentionMs - 60 * 1000),
      ),
      isFalse,
    );
    expect(log.confirmedTakes, isEmpty);

    expect(log.record(_take(atMs: now - 20 * 60 * 1000)), isTrue);
    expect(log.confirmedTakes, hasLength(1));

    expect(ApexSignalLog.takeRetentionMs, 3 * 60 * 60 * 1000);
  });
}
