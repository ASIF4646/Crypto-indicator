import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:marketpilot_ai/services/forecast_engine.dart';

void main() {
  test('forecast horizons include all requested time windows', () {
    expect(
      ForecastHorizon.all.map((item) => item.label).toList(),
      ['10 minutes', '15 minutes', '20 minutes', '1 hour', '2 hours', '1 day', '3 days'],
    );
  });

  test('engine refuses to invent a forecast when history is insufficient', () {
    const engine = OnDeviceForecastEngine();
    final result = engine.forecast(
      candles: List<ForecastCandle>.generate(
        100,
        (index) => ForecastCandle(
          open: 100.0 + index,
          high: 101.0 + index,
          low: 99.0 + index,
          close: 100.0 + index,
          volume: 1000,
        ),
      ),
      horizon: ForecastHorizon.all.first,
    );

    expect(result.status, ForecastStatus.insufficientHistory);
    expect(result.upProbability, isNull);
    expect(result.expectedMovePct, isNull);
  });

  test('engine returns bounded probabilities and out-of-sample metrics', () {
    const engine = OnDeviceForecastEngine();
    final random = Random(42);
    var price = 100.0;
    final candles = <ForecastCandle>[];
    for (var index = 0; index < 1200; index++) {
      final drift = index % 90 < 45 ? 0.0008 : -0.0005;
      final noise = (random.nextDouble() - 0.5) * 0.006;
      final next = price * (1 + drift + noise);
      candles.add(ForecastCandle(
        open: price,
        high: max(price, next) * 1.001,
        low: min(price, next) * 0.999,
        close: next,
        volume: 1000 + random.nextDouble() * 500,
      ));
      price = next;
    }

    final result = engine.forecast(
      candles: candles,
      horizon: ForecastHorizon.all.first,
    );

    expect(result.status, isNot(ForecastStatus.insufficientHistory));
    expect(result.upProbability, isNotNull);
    expect(result.downProbability, isNotNull);
    expect(result.upProbability!, inInclusiveRange(0.0, 1.0));
    expect(result.downProbability!, inInclusiveRange(0.0, 1.0));
    expect(result.brierScore, isNotNull);
    expect(result.baselineBrierScore, isNotNull);
    expect(result.testSamples, greaterThanOrEqualTo(30));
    expect(result.independentTestBlocks, greaterThan(0));
  });
}
