import 'package:flutter_test/flutter_test.dart';
import 'package:marketpilot_ai/main.dart';

void main() {
  test('candle model keeps OHLC values', () {
    const candle = Candle(10, 12, 9, 11, 100);
    expect(candle.open, 10);
    expect(candle.high, 12);
    expect(candle.low, 9);
    expect(candle.close, 11);
    expect(candle.volume, 100);
  });
}
