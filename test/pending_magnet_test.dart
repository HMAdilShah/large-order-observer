import 'package:flutter_test/flutter_test.dart';
import 'package:large_order_observer/models/large_order.dart';
import 'package:large_order_observer/services/pending_magnet_log.dart';

void main() {
  test('listable includes fresh large walls without waiting a day', () {
    final log = PendingMagnetLog();
    final now = DateTime.now();

    log.ingest([
      LargeOrder(
        id: 'fresh',
        pair: 'XAUUSD',
        sourceCoin: 'GOLD',
        side: OrderSide.buy,
        price: 2785,
        sizeUsd: 120000,
        filledUsd: 0,
        at: now,
        markPx: 2800,
      ),
      LargeOrder(
        id: 'old',
        pair: 'XAUUSD',
        sourceCoin: 'GOLD',
        side: OrderSide.buy,
        price: 2400,
        sizeUsd: 500000,
        filledUsd: 0,
        at: now.subtract(const Duration(days: 2)),
        markPx: 2800,
      ),
    ]);

    expect(log.listable.length, greaterThanOrEqualTo(2));
    expect(log.oldAndLarge, hasLength(1));
    expect(log.oldAndLarge.single.price, closeTo(2400, 0.01));
  });

  test('preserves earliest first-seen so age can grow', () {
    final log = PendingMagnetLog();
    final old = DateTime.now().subtract(const Duration(days: 3));
    log.ingest([
      LargeOrder(
        id: 'c1',
        pair: 'US500',
        sourceCoin: 'xyz:SPY',
        side: OrderSide.sell,
        price: 6200,
        sizeUsd: 400000,
        filledUsd: 0,
        at: old,
        markPx: 6000,
      ),
    ]);
    final firstAge = log.items.single.ageHours;
    log.ingest(const []);
    log.ingest([
      LargeOrder(
        id: 'c2',
        pair: 'US500',
        sourceCoin: 'xyz:SPY',
        side: OrderSide.sell,
        price: 6200,
        sizeUsd: 420000,
        filledUsd: 0,
        at: DateTime.now(),
        markPx: 6010,
      ),
    ]);
    expect(log.items.single.live, isTrue);
    expect(log.items.single.ageHours, greaterThan(firstAge - 1));
    expect(log.listable, isNotEmpty);
  });
}
