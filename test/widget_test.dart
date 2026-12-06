import 'package:flutter_test/flutter_test.dart';
import 'package:large_order_observer/data/exness_pairs.dart';

void main() {
  test('keeps only Exness-listed non-crypto pairs', () {
    expect(ExnessPairs.of('XAU'), 'XAUUSD');
    expect(ExnessPairs.of('@gold'), 'XAUUSD');
    expect(ExnessPairs.of('@silver'), 'XAGUSD');
    expect(ExnessPairs.of('xyz:GOLD'), 'XAUUSD');
    expect(ExnessPairs.of('USTECH'), 'USTEC');
    expect(ExnessPairs.of('USA100'), 'USTEC');
    expect(ExnessPairs.of('BRENTOIL'), 'UKOIL');
    expect(ExnessPairs.of('ALUMINIUM'), 'XALUSD');
    expect(ExnessPairs.of('DE40'), 'DE30');
    expect(ExnessPairs.of('NVDA'), 'NVDA');
    expect(ExnessPairs.of('AVGO'), 'AVGO');
    expect(ExnessPairs.of('EURUSD'), 'EURUSD');
    expect(ExnessPairs.of('USDMXN'), 'USDMXN');

    expect(ExnessPairs.of('BTC'), isNull);
    expect(ExnessPairs.of('ETH'), isNull);
    expect(ExnessPairs.of('SOL'), isNull);
    expect(ExnessPairs.of('XRP'), isNull);
    expect(ExnessPairs.of('DOGE'), isNull);
    expect(ExnessPairs.of('@702'), isNull);

    expect(ExnessPairs.allPairs.contains('XRPUSD'), isFalse);
    expect(ExnessPairs.allPairs.contains('DOGEUSD'), isFalse);
    expect(ExnessPairs.allPairs.contains('BTCUSD'), isFalse);
    expect(ExnessPairs.allPairs, contains('XAUUSD'));
    expect(ExnessPairs.allPairs, contains('EURUSD'));
    expect(ExnessPairs.allPairs, contains('XALUSD'));
    expect(ExnessPairs.allPairs, contains('DE30'));
    expect(ExnessPairs.allPairs, contains('USDMXN'));
    expect(ExnessPairs.allPairs, contains('AAPL'));
    expect(ExnessPairs.allPairs.toSet().length, ExnessPairs.allPairs.length);
    expect(ExnessPairs.allPairs.length, greaterThanOrEqualTo(200));
  });
}
