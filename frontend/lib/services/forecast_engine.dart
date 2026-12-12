import 'dart:math' as math;

/// OHLCV input used by the on-device research model.
class ForecastCandle {
  const ForecastCandle({
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });

  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;
}

class ForecastHorizon {
  const ForecastHorizon({
    required this.label,
    required this.interval,
    required this.forwardBars,
  });

  final String label;
  final String interval;
  final int forwardBars;

  /// Intraday horizons use minute/hour candles. Swing horizons use hourly
  /// candles. Monthly and yearly scenarios use daily candles.
  static const all = <ForecastHorizon>[
    ForecastHorizon(label: '10 minutes', interval: '1m', forwardBars: 10),
    ForecastHorizon(label: '15 minutes', interval: '1m', forwardBars: 15),
    ForecastHorizon(label: '20 minutes', interval: '1m', forwardBars: 20),
    ForecastHorizon(label: '1 hour', interval: '5m', forwardBars: 12),
    ForecastHorizon(label: '2 hours', interval: '5m', forwardBars: 24),
    ForecastHorizon(label: '4 hours', interval: '15m', forwardBars: 16),
    ForecastHorizon(label: '6 hours', interval: '1h', forwardBars: 6),
    ForecastHorizon(label: '12 hours', interval: '1h', forwardBars: 12),
    ForecastHorizon(label: '1 day', interval: '1h', forwardBars: 24),
    ForecastHorizon(label: '2 days', interval: '1h', forwardBars: 48),
    ForecastHorizon(label: '3 days', interval: '1h', forwardBars: 72),
    ForecastHorizon(label: '4 days', interval: '1h', forwardBars: 96),
    ForecastHorizon(label: '6 days', interval: '1h', forwardBars: 144),
    ForecastHorizon(label: '7 days', interval: '1h', forwardBars: 168),
    ForecastHorizon(label: '1 month', interval: '1d', forwardBars: 30),
    ForecastHorizon(label: '3 months', interval: '1d', forwardBars: 90),
    ForecastHorizon(label: '6 months', interval: '1d', forwardBars: 180),
    ForecastHorizon(label: '1 year', interval: '1d', forwardBars: 365),
  ];
}

enum ForecastStatus {
  validatedCandidate,
  lowReliability,
  insufficientHistory,
}

class ForecastResult {
  const ForecastResult({
    required this.horizon,
    required this.status,
    required this.upProbability,
    required this.downProbability,
    required this.expectedMovePct,
    required this.expectedUpsidePct,
    required this.expectedDownsidePct,
    required this.testAccuracy,
    this.baselineAccuracy,
    required this.brierScore,
    required this.baselineBrierScore,
    required this.reliabilityImprovementPct,
    required this.trainingSamples,
    required this.validationSamples,
    required this.testSamples,
    required this.independentTestBlocks,
    required this.generatedAt,
    this.modelVariant = 'compact-9',
  });

  final ForecastHorizon horizon;
  final ForecastStatus status;
  final double? upProbability;
  final double? downProbability;
  final double? expectedMovePct;
  final double? expectedUpsidePct;
  final double? expectedDownsidePct;
  final double? testAccuracy;
  final double? baselineAccuracy;
  final double? brierScore;
  final double? baselineBrierScore;
  final double? reliabilityImprovementPct;
  final int trainingSamples;
  final int validationSamples;
  final int testSamples;
  final int independentTestBlocks;
  final DateTime generatedAt;
  final String modelVariant;

  bool get canDisplaySignal => status == ForecastStatus.validatedCandidate;
  bool get hasEstimate => upProbability != null && downProbability != null;

  Map<String, dynamic> toJson() => {
    'horizon': horizon.label,
    'status': status.name,
    'up_probability': upProbability,
    'down_probability': downProbability,
    'expected_move_pct': expectedMovePct,
    'expected_upside_pct': expectedUpsidePct,
    'expected_downside_pct': expectedDownsidePct,
    'test_accuracy': testAccuracy,
    'baseline_accuracy': baselineAccuracy,
    'brier_score': brierScore,
    'baseline_brier_score': baselineBrierScore,
    'reliability_improvement_pct': reliabilityImprovementPct,
    'training_samples': trainingSamples,
    'validation_samples': validationSamples,
    'test_samples': testSamples,
    'independent_test_blocks': independentTestBlocks,
    'generated_at': generatedAt.toIso8601String(),
    'model_variant': modelVariant,
  };

  factory ForecastResult.fromJson(Map<String, dynamic> json) {
    final horizon = ForecastHorizon.all.firstWhere(
      (item) => item.label == json['horizon'],
    );
    return ForecastResult(
      horizon: horizon,
      status: ForecastStatus.values.firstWhere(
        (item) => item.name == json['status'],
      ),
      upProbability: (json['up_probability'] as num?)?.toDouble(),
      downProbability: (json['down_probability'] as num?)?.toDouble(),
      expectedMovePct: (json['expected_move_pct'] as num?)?.toDouble(),
      expectedUpsidePct: (json['expected_upside_pct'] as num?)?.toDouble(),
      expectedDownsidePct: (json['expected_downside_pct'] as num?)?.toDouble(),
      testAccuracy: (json['test_accuracy'] as num?)?.toDouble(),
      baselineAccuracy: (json['baseline_accuracy'] as num?)?.toDouble(),
      brierScore: (json['brier_score'] as num?)?.toDouble(),
      baselineBrierScore: (json['baseline_brier_score'] as num?)?.toDouble(),
      reliabilityImprovementPct:
          (json['reliability_improvement_pct'] as num?)?.toDouble(),
      trainingSamples: (json['training_samples'] as num?)?.toInt() ?? 0,
      validationSamples: (json['validation_samples'] as num?)?.toInt() ?? 0,
      testSamples: (json['test_samples'] as num?)?.toInt() ?? 0,
      independentTestBlocks:
          (json['independent_test_blocks'] as num?)?.toInt() ?? 0,
      generatedAt: DateTime.parse(json['generated_at'] as String),
      modelVariant: json['model_variant']?.toString() ?? 'compact-9',
    );
  }
}

/// A local research model. It keeps chronological train/calibration/test
/// partitions and purges forward labels at each boundary. Estimates remain
/// visible when validation is weak, but only candidates passing the complete
/// out-of-sample gate are labelled validated.
class OnDeviceForecastEngine {
  const OnDeviceForecastEngine();

  static const int _warmupBars = 1000;
  static const int _featureCount = 18;
  static const int _minimumTrainSamples = 100;
  static const int _minimumValidationSamples = 30;
  static const int _maximumTrainingRows = 1600;
  static const int _maximumCalibrationRows = 1600;
  static const int _minimumIndependentTestBlocks = 10;
  static const double _minimumBrierImprovementPct = 5.0;

  ForecastResult forecast({
    required List<ForecastCandle> candles,
    required ForecastHorizon horizon,
  }) {
    final now = DateTime.now().toUtc();
    final rsiValues = _rsiSeries(candles, 14);
    final emaSeries = <int, List<double?>>{
      for (final period in [12, 20, 26, 50, 200])
        period: _emaSeries(candles, period),
    };
    final firstIndex = _warmupBars;
    final lastExclusive = candles.length - horizon.forwardBars;
    final available = lastExclusive - firstIndex;
    if (available <= 0) return _insufficient(horizon, now);

    final trainBoundary = firstIndex + (available * 0.70).floor();
    final validationBoundary = firstIndex + (available * 0.85).floor();

    final train = <_Example>[];
    final validation = <_Example>[];
    final test = <_Example>[];

    for (var index = firstIndex;
        index < trainBoundary - horizon.forwardBars;
        index++) {
      final example = _makeExample(candles, index, horizon.forwardBars, rsiValues, emaSeries);
      if (example != null) train.add(example);
    }
    for (var index = trainBoundary;
        index < validationBoundary - horizon.forwardBars;
        index++) {
      final example = _makeExample(candles, index, horizon.forwardBars, rsiValues, emaSeries);
      if (example != null) validation.add(example);
    }
    for (var index = validationBoundary; index < lastExclusive; index++) {
      final example = _makeExample(candles, index, horizon.forwardBars, rsiValues, emaSeries);
      if (example != null) test.add(example);
    }

    // A small/empty held-out test set must not suppress an otherwise
    // computable estimate. It simply cannot become a validated candidate.
    if (train.length < _minimumTrainSamples) {
      return _insufficient(
        horizon,
        now,
        training: train.length,
        validation: validation.length,
        testing: test.length,
      );
    }

    final sampledTrain = _sampleEvenly(train, _maximumTrainingRows);
    final sampledValidation =
        _sampleEvenly(validation, _maximumCalibrationRows);
    final hasCalibration =
        sampledValidation.length >= _minimumValidationSamples;

    // Compare the compact nine-feature model with the expanded model using
    // chronological validation data. The final test partition is never used
    // to select the model or tune its parameters.
    final compactTrain = sampledTrain
        .map((item) => _projectExample(item, compact: true))
        .toList();
    final extendedTrain = sampledTrain;
    final compactScaler = _Scaler.fit(
      compactTrain.map((item) => item.features).toList(),
    );
    final extendedScaler = _Scaler.fit(
      extendedTrain.map((item) => item.features).toList(),
    );
    final compactScaledTrain = compactTrain
        .map((item) => _scaleExample(item, compactScaler))
        .toList();
    final extendedScaledTrain = extendedTrain
        .map((item) => _scaleExample(item, extendedScaler))
        .toList();
    final compactClassifier = _LogisticModel.fit(
      compactScaledTrain,
      epochs: 220,
      learningRate: 0.04,
      regularization: 0.003,
    );
    final extendedClassifier = _LogisticModel.fit(
      extendedScaledTrain,
      epochs: 140,
      learningRate: 0.025,
      regularization: 0.012,
    );

    final compactValidation = sampledValidation
        .map((item) => _projectExample(item, compact: true))
        .map((item) => _scaleExample(item, compactScaler))
        .toList();
    final extendedValidation = sampledValidation
        .map((item) => _scaleExample(item, extendedScaler))
        .toList();

    var selectedCompact = true;
    if (hasCalibration && compactValidation.length >= 30) {
      final split = compactValidation.length ~/ 2;
      final compactCalibrationRows = compactValidation.sublist(0, split);
      final extendedCalibrationRows = extendedValidation.sublist(0, split);
      final compactSelectionRows = compactValidation.sublist(split);
      final extendedSelectionRows = extendedValidation.sublist(split);

      final compactSelectionCalibrator = _PlattCalibrator.fit(
        compactCalibrationRows
            .map((item) => compactClassifier.logit(item.features))
            .toList(),
        compactCalibrationRows.map((item) => item.label).toList(),
      );
      final extendedSelectionCalibrator = _PlattCalibrator.fit(
        extendedCalibrationRows
            .map((item) => extendedClassifier.logit(item.features))
            .toList(),
        extendedCalibrationRows.map((item) => item.label).toList(),
      );

      final compactSelectionBrier = _brier(
        compactSelectionRows.map((item) => item.label).toList(),
        compactSelectionRows
            .map((item) => compactSelectionCalibrator
                .predict(compactClassifier.logit(item.features)))
            .toList(),
      );
      final extendedSelectionBrier = _brier(
        extendedSelectionRows.map((item) => item.label).toList(),
        extendedSelectionRows
            .map((item) => extendedSelectionCalibrator
                .predict(extendedClassifier.logit(item.features)))
            .toList(),
      );

      // Prefer the compact model unless the larger feature set wins by a
      // measurable validation margin; this reduces unnecessary complexity.
      selectedCompact = compactSelectionBrier <= extendedSelectionBrier + 0.001;
    }

    final selectedScaler = selectedCompact ? compactScaler : extendedScaler;
    final selectedClassifier =
        selectedCompact ? compactClassifier : extendedClassifier;
    final selectedValidation =
        selectedCompact ? compactValidation : extendedValidation;
    final selectedModelVariant = selectedCompact ? 'compact-9' : 'extended-18';

    // Fit the final calibrator on the complete validation partition after
    // model selection. Held-out test observations remain untouched.
    final calibrator = hasCalibration
        ? _PlattCalibrator.fit(
            selectedValidation
                .map((item) => selectedClassifier.logit(item.features))
                .toList(),
            selectedValidation.map((item) => item.label).toList(),
          )
        : const _PlattCalibrator(1.0, 0.0);

    final selectedTest = test.map((item) {
      final projected = selectedCompact
          ? _projectExample(item, compact: true)
          : item;
      return _scaleExample(projected, selectedScaler);
    }).toList();

    // Only non-overlapping forward windows count as independent evidence.
    final independentTest = <_Example>[];
    for (var index = 0;
        index < selectedTest.length;
        index += horizon.forwardBars) {
      independentTest.add(selectedTest[index]);
    }
    final independentTestBlocks = independentTest.length;
    final testLabels = independentTest.map((item) => item.label).toList();
    final testProbabilities = independentTest
        .map((item) =>
            calibrator.predict(selectedClassifier.logit(item.features)))
        .toList();

    final trainingBaseRate = sampledTrain
            .map((item) => item.label)
            .reduce((a, b) => a + b) /
        sampledTrain.length;
    final regressionTrain = extendedScaledTrain;
    final modelBrier = testLabels.isEmpty
        ? null
        : _brier(testLabels, testProbabilities);
    final baselineBrier = testLabels.isEmpty
        ? null
        : _brier(
            testLabels,
            List<double>.filled(testLabels.length, trainingBaseRate),
          );
    final accuracy = testLabels.isEmpty
        ? null
        : _accuracy(testLabels, testProbabilities);
    final baselineAccuracy = testLabels.isEmpty
        ? null
        : _accuracy(
            testLabels,
            List<double>.filled(testLabels.length, trainingBaseRate),
          );
    final improvement = modelBrier == null ||
            baselineBrier == null ||
            baselineBrier <= 0
        ? null
        : ((baselineBrier - modelBrier) / baselineBrier) * 100.0;

    final pairedImprovements = List<double>.generate(testLabels.length, (index) {
      final label = testLabels[index];
      final modelLoss =
          math.pow(testProbabilities[index] - label, 2).toDouble();
      final baselineLoss =
          math.pow(trainingBaseRate - label, 2).toDouble();
      return baselineLoss - modelLoss;
    });
    final meanPairedImprovement = pairedImprovements.isEmpty
        ? 0.0
        : pairedImprovements.reduce((a, b) => a + b) /
            pairedImprovements.length;
    final pairedVariance = pairedImprovements.length < 2
        ? 0.0
        : pairedImprovements
                .map((value) =>
                    math.pow(value - meanPairedImprovement, 2).toDouble())
                .reduce((a, b) => a + b) /
            (pairedImprovements.length - 1);
    final pairedStandardError = pairedImprovements.length < 2
        ? double.infinity
        : math.sqrt(pairedVariance / pairedImprovements.length);
    final lowerConfidenceBound =
        meanPairedImprovement - (1.96 * pairedStandardError);

    final currentFeatures = _featuresAt(candles, candles.length - 1, rsiValues, emaSeries);
    if (currentFeatures == null) {
      return _insufficient(
        horizon,
        now,
        training: train.length,
        validation: validation.length,
        testing: test.length,
      );
    }

    final selectedCurrentFeatures = selectedCompact
        ? _projectFeatures(currentFeatures, compact: true)
        : currentFeatures;
    final currentProbability = calibrator.predict(
      selectedClassifier.logit(selectedScaler.transform(selectedCurrentFeatures)),
    );
    final regressor = _LinearModel.fit(regressionTrain);
    final predictedMove =
        regressor.predict(extendedScaler.transform(currentFeatures));
    final expectedMove =
        predictedMove.isFinite ? predictedMove.clamp(-100.0, 100.0).toDouble() : null;
    final positiveReturns = train
        .where((item) => item.returnPct > 0)
        .map((item) => item.returnPct)
        .toList();
    final negativeReturns = train
        .where((item) => item.returnPct < 0)
        .map((item) => item.returnPct.abs())
        .toList();

    final isCandidate = hasCalibration &&
        independentTestBlocks >= _minimumIndependentTestBlocks &&
        improvement != null &&
        improvement >= _minimumBrierImprovementPct &&
        lowerConfidenceBound > 0.0;

    return ForecastResult(
      horizon: horizon,
      status: isCandidate
          ? ForecastStatus.validatedCandidate
          : ForecastStatus.lowReliability,
      upProbability: currentProbability.isFinite ? currentProbability : null,
      downProbability: currentProbability.isFinite
          ? 1.0 - currentProbability
          : null,
      expectedMovePct: expectedMove,
      expectedUpsidePct: _meanOrNull(positiveReturns),
      expectedDownsidePct: _meanOrNull(negativeReturns),
      testAccuracy: accuracy,
      baselineAccuracy: baselineAccuracy,
      brierScore: modelBrier,
      baselineBrierScore: baselineBrier,
      reliabilityImprovementPct: improvement,
      trainingSamples: sampledTrain.length,
      validationSamples: sampledValidation.length,
      testSamples: test.length,
      independentTestBlocks: independentTestBlocks,
      generatedAt: now,
      modelVariant: selectedModelVariant,
    );
  }

  _Example _scaleExample(_Example item, _Scaler scaler) => _Example(
        scaler.transform(item.features),
        item.label,
        item.returnPct,
      );

  _Example _projectExample(_Example item, {required bool compact}) => _Example(
        _projectFeatures(item.features, compact: compact),
        item.label,
        item.returnPct,
      );

  List<double> _projectFeatures(
    List<double> features, {
    required bool compact,
  }) {
    if (!compact) return features;
    return [
      features[0],
      features[1],
      features[2],
      features[3],
      features[4],
      features[5],
      features[7],
      features[8],
      features[9] + (features[10] * 0.25),
    ];
  }

  List<_Example> _sampleEvenly(List<_Example> rows, int maximum) {
    if (rows.length <= maximum) return rows;
    if (maximum <= 1) return [rows.last];
    return List<_Example>.generate(
      maximum,
      (index) => rows[
          (index * (rows.length - 1) / (maximum - 1)).round()],
    );
  }

  ForecastResult _insufficient(
    ForecastHorizon horizon,
    DateTime now, {
    int training = 0,
    int validation = 0,
    int testing = 0,
  }) =>
      ForecastResult(
        horizon: horizon,
        status: ForecastStatus.insufficientHistory,
        upProbability: null,
        downProbability: null,
        expectedMovePct: null,
        expectedUpsidePct: null,
        expectedDownsidePct: null,
        testAccuracy: null,
        baselineAccuracy: null,
        brierScore: null,
        baselineBrierScore: null,
        reliabilityImprovementPct: null,
        trainingSamples: training,
        validationSamples: validation,
        testSamples: testing,
        independentTestBlocks: 0,
        generatedAt: now,
        modelVariant: 'unavailable',
      );

  _Example? _makeExample(
    List<ForecastCandle> candles,
    int index,
    int horizon,
    List<double?> rsiValues,
    Map<int, List<double?>> emaSeries,
  ) {
    final features = _featuresAt(candles, index, rsiValues, emaSeries);
    if (features == null) return null;
    final current = candles[index].close;
    final future = candles[index + horizon].close;
    if (current <= 0 || !current.isFinite || !future.isFinite) return null;
    final move = ((future / current) - 1.0) * 100.0;
    if (!move.isFinite) return null;
    return _Example(features, future > current ? 1.0 : 0.0, move);
  }

  List<double>? _featuresAt(
    List<ForecastCandle> candles,
    int index,
    List<double?> rsiValues,
    Map<int, List<double?>> emaSeries,
  ) {
    if (index < _warmupBars || index >= candles.length) return null;
    final candle = candles[index];
    final close = candle.close;
    if (close <= 0 || !close.isFinite) return null;

    double pctReturn(int bars) {
      final prior = candles[index - bars].close;
      return prior <= 0 ? 0.0 : ((close / prior) - 1.0) * 100.0;
    }

    final ema20 = emaSeries[20]![index];
    final ema50 = emaSeries[50]![index];
    final ema200 = emaSeries[200]![index];
    final ema12 = emaSeries[12]![index];
    final ema26 = emaSeries[26]![index];
    final rsi = rsiValues[index];
    final volumeStart = index - 20;
    final averageVolume = candles
            .getRange(volumeStart, index)
            .map((item) => item.volume)
            .reduce((a, b) => a + b) /
        20.0;
    final volumeRatio =
        averageVolume <= 0 ? 1.0 : candle.volume / averageVolume;
    final volatility = _volatilityAt(candles, index, 20);
    final macdPct = ema12 == null || ema26 == null
        ? 0.0
        : ((ema12 - ema26) / close) * 100.0;
    final bodyPct = ((candle.close - candle.open) / close) * 100.0;
    final candleRange = math.max(0.0, candle.high - candle.low).toDouble();
    final rangePct = (candleRange / close) * 100.0;
    final closePosition = candleRange <= 0
        ? 0.0
        : (((close - candle.low) / candleRange) * 2.0 - 1.0)
            .clamp(-1.0, 1.0)
            .toDouble();
    final upperWickPct =
        ((candle.high - math.max(candle.open, candle.close).toDouble()) / close) * 100.0;
    final lowerWickPct =
        ((math.min(candle.open, candle.close).toDouble() - candle.low) / close) * 100.0;
    final atrPct = _atrAt(candles, index, 14) / close * 100.0;
    final bollingerZ = _bollingerZAt(candles, index, 20);
    final vwapDeviation = _vwapDeviationAt(candles, index, 20);

    final features = <double>[
      pctReturn(1),
      pctReturn(5),
      pctReturn(20),
      ((rsi ?? 50.0) - 50.0) / 50.0,
      ema20 == null ? 0.0 : ((close / ema20) - 1.0) * 100.0,
      ema50 == null ? 0.0 : ((close / ema50) - 1.0) * 100.0,
      ema200 == null ? 0.0 : ((close / ema200) - 1.0) * 100.0,
      (volumeRatio - 1.0).clamp(-3.0, 5.0).toDouble(),
      volatility,
      macdPct,
      bodyPct,
      rangePct,
      closePosition,
      upperWickPct,
      lowerWickPct,
      atrPct,
      bollingerZ,
      vwapDeviation,
    ];
    if (features.length != _featureCount ||
        features.any((item) => !item.isFinite)) {
      return null;
    }
    return features;
  }

  /// Standard EMA seeded with the first period's SMA, then updated
  /// recursively. Computing the series once avoids inconsistent rolling-window
  /// EMA seeds and repeated O(period) work for every training example.
  List<double?> _emaSeries(List<ForecastCandle> candles, int period) {
    final output = List<double?>.filled(candles.length, null);
    if (candles.length < period) return output;
    var value = 0.0;
    for (var index = 0; index < period; index++) {
      value += candles[index].close;
    }
    value /= period;
    output[period - 1] = value;
    final multiplier = 2.0 / (period + 1.0);
    for (var index = period; index < candles.length; index++) {
      value = (candles[index].close - value) * multiplier + value;
      output[index] = value;
    }
    return output;
  }

  /// Compute Wilder RSI once per candle series. Reusing the array for all
  /// train/validation/test examples avoids recalculating it from the first bar
  /// for every sample.
  List<double?> _rsiSeries(List<ForecastCandle> candles, int period) {
    final output = List<double?>.filled(candles.length, null);
    if (candles.length <= period) return output;
    var averageGain = 0.0;
    var averageLoss = 0.0;
    for (var i = 1; i <= period; i++) {
      final change = candles[i].close - candles[i - 1].close;
      averageGain += math.max(change, 0.0).toDouble();
      averageLoss += math.max(-change, 0.0).toDouble();
    }
    averageGain /= period;
    averageLoss /= period;
    double rsiValue() {
      if (averageLoss == 0) return averageGain == 0 ? 50.0 : 100.0;
      final relativeStrength = averageGain / averageLoss;
      return 100.0 - (100.0 / (1.0 + relativeStrength));
    }
    output[period] = rsiValue();
    for (var i = period + 1; i < candles.length; i++) {
      final change = candles[i].close - candles[i - 1].close;
      averageGain =
          (averageGain * (period - 1) + math.max(change, 0.0).toDouble()) /
              period;
      averageLoss =
          (averageLoss * (period - 1) + math.max(-change, 0.0).toDouble()) /
              period;
      output[i] = rsiValue();
    }
    return output;
  }

  double _volatilityAt(
    List<ForecastCandle> candles,
    int index,
    int period,
  ) {
    final returns = <double>[];
    for (var i = index - period + 1; i <= index; i++) {
      final prior = candles[i - 1].close;
      if (prior > 0) returns.add((candles[i].close / prior) - 1.0);
    }
    if (returns.length < 2) return 0.0;
    final mean = returns.reduce((a, b) => a + b) / returns.length;
    final variance = returns
            .map((item) => math.pow(item - mean, 2).toDouble())
            .reduce((a, b) => a + b) /
        (returns.length - 1);
    return math.sqrt(variance) * 100.0;
  }

  double _atrAt(List<ForecastCandle> candles, int index, int period) {
    if (index < period) return 0.0;
    var total = 0.0;
    for (var i = index - period + 1; i <= index; i++) {
      final previousClose = candles[i - 1].close;
      final trueRange = math.max(
        candles[i].high - candles[i].low,
        math.max(
          (candles[i].high - previousClose).abs(),
          (candles[i].low - previousClose).abs(),
        ),
      ).toDouble();
      total += trueRange;
    }
    return total / period;
  }

  double _bollingerZAt(
    List<ForecastCandle> candles,
    int index,
    int period,
  ) {
    final values = candles
        .getRange(index - period + 1, index + 1)
        .map((item) => item.close)
        .toList();
    final mean = values.reduce((a, b) => a + b) / period;
    final variance = values
            .map((value) => math.pow(value - mean, 2).toDouble())
            .reduce((a, b) => a + b) /
        period;
    final deviation = math.sqrt(variance);
    return deviation <= 0 ? 0.0 : (candles[index].close - mean) / deviation;
  }

  double _vwapDeviationAt(
    List<ForecastCandle> candles,
    int index,
    int period,
  ) {
    var priceVolume = 0.0;
    var volumeTotal = 0.0;
    for (final item in candles.getRange(index - period + 1, index + 1)) {
      final typicalPrice = (item.high + item.low + item.close) / 3.0;
      priceVolume += typicalPrice * item.volume;
      volumeTotal += item.volume;
    }
    if (volumeTotal <= 0) return 0.0;
    final vwap = priceVolume / volumeTotal;
    return ((candles[index].close / vwap) - 1.0) * 100.0;
  }

  double _brier(List<double> labels, List<double> probabilities) {
    var sum = 0.0;
    for (var i = 0; i < labels.length; i++) {
      sum += math.pow(probabilities[i] - labels[i], 2).toDouble();
    }
    return sum / labels.length;
  }

  double _accuracy(List<double> labels, List<double> probabilities) {
    var correct = 0;
    for (var i = 0; i < labels.length; i++) {
      if ((probabilities[i] >= 0.5) == (labels[i] >= 0.5)) correct++;
    }
    return correct / labels.length;
  }

  double? _meanOrNull(List<double> values) {
    if (values.isEmpty) return null;
    final mean = values.reduce((a, b) => a + b) / values.length;
    return mean.isFinite ? mean : null;
  }
}

class _Example {
  const _Example(this.features, this.label, this.returnPct);
  final List<double> features;
  final double label;
  final double returnPct;
}

class _Scaler {
  const _Scaler(this.means, this.scales);
  final List<double> means;
  final List<double> scales;

  factory _Scaler.fit(List<List<double>> rows) {
    final featureCount = rows.first.length;
    final means = List<double>.filled(featureCount, 0.0);
    final scales = List<double>.filled(featureCount, 0.0);
    for (final row in rows) {
      for (var i = 0; i < featureCount; i++) {
        means[i] += row[i];
      }
    }
    for (var i = 0; i < featureCount; i++) {
      means[i] /= rows.length;
    }
    for (final row in rows) {
      for (var i = 0; i < featureCount; i++) {
        scales[i] += math.pow(row[i] - means[i], 2).toDouble();
      }
    }
    for (var i = 0; i < featureCount; i++) {
      scales[i] = math.sqrt(scales[i] / rows.length);
      if (scales[i] < 1e-8) scales[i] = 1.0;
    }
    return _Scaler(means, scales);
  }

  List<double> transform(List<double> values) => List<double>.generate(
        means.length,
        (index) => ((values[index] - means[index]) / scales[index])
            .clamp(-8.0, 8.0)
            .toDouble(),
      );
}

const int _featureCount = 18;

class _LogisticModel {
  _LogisticModel(this.weights);
  final List<double> weights;

  factory _LogisticModel.fit(
    List<_Example> examples, {
    required int epochs,
    required double learningRate,
    required double regularization,
  }) {
    final featureCount = examples.first.features.length;
    final weights = List<double>.filled(featureCount + 1, 0.0);
    for (var epoch = 0; epoch < epochs; epoch++) {
      final gradients = List<double>.filled(weights.length, 0.0);
      for (final example in examples) {
        final error =
            _sigmoid(_dot(weights, example.features)) - example.label;
        gradients[0] += error;
        for (var i = 0; i < featureCount; i++) {
          gradients[i + 1] += error * example.features[i];
        }
      }
      for (var i = 0; i < weights.length; i++) {
        final gradient = gradients[i] / examples.length;
        weights[i] -= learningRate *
            (gradient + (i == 0 ? 0.0 : regularization * weights[i]));
      }
    }
    return _LogisticModel(weights);
  }

  double logit(List<double> features) => _dot(weights, features);
}

class _LinearModel {
  _LinearModel(this.weights);
  final List<double> weights;

  factory _LinearModel.fit(List<_Example> examples) {
    final weights = List<double>.filled(_featureCount + 1, 0.0);
    const learningRate = 0.002;
    const regularization = 0.025;
    for (var epoch = 0; epoch < 100; epoch++) {
      final gradients = List<double>.filled(weights.length, 0.0);
      for (final example in examples) {
        final prediction = _dot(weights, example.features);
        final error =
            (prediction - example.returnPct).clamp(-10.0, 10.0).toDouble();
        gradients[0] += error;
        for (var i = 0; i < _featureCount; i++) {
          gradients[i + 1] += error * example.features[i];
        }
      }
      for (var i = 0; i < weights.length; i++) {
        final gradient = gradients[i] / examples.length;
        weights[i] -= learningRate *
            (gradient + (i == 0 ? 0.0 : regularization * weights[i]));
      }
    }
    return _LinearModel(weights);
  }

  double predict(List<double> features) => _dot(weights, features);
}

class _PlattCalibrator {
  const _PlattCalibrator(this.slope, this.intercept);
  final double slope;
  final double intercept;

  factory _PlattCalibrator.fit(List<double> logits, List<double> labels) {
    var slope = 1.0;
    var intercept = 0.0;
    const learningRate = 0.025;
    for (var epoch = 0; epoch < 120; epoch++) {
      var slopeGradient = 0.0;
      var interceptGradient = 0.0;
      for (var i = 0; i < logits.length; i++) {
        final error = _sigmoid((slope * logits[i]) + intercept) - labels[i];
        slopeGradient += error * logits[i];
        interceptGradient += error;
      }
      slope -= learningRate * (slopeGradient / logits.length);
      intercept -= learningRate * (interceptGradient / logits.length);
      slope = slope.clamp(-10.0, 10.0).toDouble();
      intercept = intercept.clamp(-10.0, 10.0).toDouble();
    }
    return _PlattCalibrator(slope, intercept);
  }

  double predict(double logit) => _sigmoid((slope * logit) + intercept);
}

double _dot(List<double> weights, List<double> features) {
  var result = weights[0];
  for (var i = 0; i < features.length; i++) {
    result += weights[i + 1] * features[i];
  }
  return result;
}

double _sigmoid(double value) {
  final bounded = value.clamp(-35.0, 35.0).toDouble();
  return 1.0 / (1.0 + math.exp(-bounded));
}
