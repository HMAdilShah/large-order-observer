import 'package:flutter_test/flutter_test.dart';
import 'package:large_order_observer/data/exness_pairs.dart';

void main() {
  test('maps Hyperliquid coins to Exness pairs', () {
    expect(ExnessPairs.of('XAU'), 'XAUUSD');
    expect(ExnessPairs.of('@gold'), 'XAUUSD');
    expect(ExnessPairs.of('@silver'), 'XAGUSD');
    expect(ExnessPairs.of('xyz:GOLD'), 'XAUUSD');
    expect(ExnessPairs.of('BTC'), 'BTCUSD');
    expect(ExnessPairs.of('SOL'), 'SOLUSD');
    expect(ExnessPairs.of('USTECH'), 'USTEC');
    expect(ExnessPairs.of('USA100'), 'USTEC');
    expect(ExnessPairs.of('BRENTOIL'), 'UKOIL');
    expect(ExnessPairs.of('@702'), isNull);
    expect(ExnessPairs.of('NVDA'), 'NVDA');
    expect(ExnessPairs.allPairs.length, greaterThan(80));
  });
}
