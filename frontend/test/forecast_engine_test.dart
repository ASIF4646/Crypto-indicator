import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:marketpilot_ai/services/forecast_engine.dart';

void main() {
  test('forecast horizons cover intraday, daily, monthly and yearly ranges', () {
    expect(
      ForecastHorizon.all.map((item) => item.label).toList(),
      [
        '10 minutes',
        '15 minutes',
        '20 minutes',
        '1 hour',
        '2 hours',
        '4 hours',
        '6 hours',
        '12 hours',
        '1 day',
        '2 days',
        '3 days',
        '4 days',
        '6 days',
        '7 days',
        '1 month',
        '3 months',
        '6 months',
        '1 year',
      ],
    );
    expect(
      ForecastHorizon.all
          .where((item) => item.label == '1 hour' || item.label == '2 hours')
          .every((item) => item.interval == '5m'),
      isTrue,
    );
    expect(
      ForecastHorizon.all
          .firstWhere((item) => item.label == '4 hours')
          .interval,
      '15m',
    );
  });

  test('engine refuses an estimate when training history is insufficient', () {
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

  test('intraday estimate returns bounded probabilities and test metrics', () {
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
    expect(result.hasEstimate, isTrue);
    expect(result.upProbability!, inInclusiveRange(0.0, 1.0));
    expect(result.downProbability!, inInclusiveRange(0.0, 1.0));
    expect(result.brierScore, isNotNull);
    expect(result.baselineBrierScore, isNotNull);
    expect(result.baselineAccuracy, isNotNull);
    expect(result.modelVariant, anyOf('compact-9', 'extended-18'));
    final restored = ForecastResult.fromJson(result.toJson());
    expect(restored.modelVariant, result.modelVariant);
    expect(result.testSamples, greaterThanOrEqualTo(30));
    expect(result.independentTestBlocks, greaterThan(0));
  });

  test('long horizon keeps an unvalidated estimate when independent windows are few', () {
    const engine = OnDeviceForecastEngine();
    final random = Random(84);
    var price = 100.0;
    final candles = <ForecastCandle>[];
    for (var index = 0; index < 5000; index++) {
      final drift = index % 240 < 120 ? 0.0004 : -0.00025;
      final noise = (random.nextDouble() - 0.5) * 0.018;
      final next = price * (1 + drift + noise);
      candles.add(ForecastCandle(
        open: price,
        high: max(price, next) * 1.004,
        low: min(price, next) * 0.996,
        close: next,
        volume: 5000 + random.nextDouble() * 1500,
      ));
      price = next;
    }

    final yearly = ForecastHorizon.all.firstWhere((item) => item.label == '1 year');
    final result = engine.forecast(candles: candles, horizon: yearly);

    expect(result.status, ForecastStatus.lowReliability);
    expect(result.hasEstimate, isTrue);
    expect(result.independentTestBlocks, lessThan(10));
    expect(result.brierScore, isNotNull);
    expect(() => jsonEncode(result.toJson()), returnsNormally);
  });

  test('young markets retain a clearly uncalibrated yearly scenario', () {
    const engine = OnDeviceForecastEngine();
    final random = Random(31);
    var price = 80.0;
    final candles = <ForecastCandle>[];
    for (var index = 0; index < 3000; index++) {
      final next = price * (1 + (random.nextDouble() - 0.49) * 0.025);
      candles.add(ForecastCandle(
        open: price,
        high: max(price, next) * 1.003,
        low: min(price, next) * 0.997,
        close: next,
        volume: 1500 + random.nextDouble() * 500,
      ));
      price = next;
    }

    final yearly = ForecastHorizon.all.firstWhere((item) => item.label == '1 year');
    final result = engine.forecast(candles: candles, horizon: yearly);

    expect(result.hasEstimate, isTrue);
    expect(result.status, ForecastStatus.lowReliability);
    expect(result.validationSamples, lessThan(30));
    expect(result.independentTestBlocks, lessThan(10));
  });

  test('weekly swing horizon can calculate an estimate from hourly candles', () {
    const engine = OnDeviceForecastEngine();
    final random = Random(7);
    var price = 250.0;
    final candles = <ForecastCandle>[];
    for (var index = 0; index < 3000; index++) {
      final drift = index % 160 < 80 ? 0.0005 : -0.0003;
      final noise = (random.nextDouble() - 0.5) * 0.012;
      final next = price * (1 + drift + noise);
      candles.add(ForecastCandle(
        open: price,
        high: max(price, next) * 1.002,
        low: min(price, next) * 0.998,
        close: next,
        volume: 2000 + random.nextDouble() * 600,
      ));
      price = next;
    }

    final weekly = ForecastHorizon.all.firstWhere((item) => item.label == '7 days');
    final result = engine.forecast(candles: candles, horizon: weekly);

    expect(result.hasEstimate, isTrue);
    expect(result.upProbability!, inInclusiveRange(0.0, 1.0));
    expect(result.independentTestBlocks, greaterThan(0));
  });
}
