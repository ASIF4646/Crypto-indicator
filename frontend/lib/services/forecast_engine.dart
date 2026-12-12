import 'dart:math' as math;

/// A minimal OHLCV candle used by the on-device forecasting engine.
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

  static const all = <ForecastHorizon>[
    ForecastHorizon(label: '10 minutes', interval: '1m', forwardBars: 10),
    ForecastHorizon(label: '15 minutes', interval: '1m', forwardBars: 15),
    ForecastHorizon(label: '20 minutes', interval: '1m', forwardBars: 20),
    ForecastHorizon(label: '1 hour', interval: '5m', forwardBars: 12),
    ForecastHorizon(label: '2 hours', interval: '5m', forwardBars: 24),
    ForecastHorizon(label: '1 day', interval: '1h', forwardBars: 24),
    ForecastHorizon(label: '3 days', interval: '1h', forwardBars: 72),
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
    required this.brierScore,
    required this.baselineBrierScore,
    required this.reliabilityImprovementPct,
    required this.trainingSamples,
    required this.validationSamples,
    required this.testSamples,
    required this.independentTestBlocks,
    required this.generatedAt,
  });

  final ForecastHorizon horizon;
  final ForecastStatus status;
  final double? upProbability;
  final double? downProbability;
  final double? expectedMovePct;
  final double? expectedUpsidePct;
  final double? expectedDownsidePct;
  final double? testAccuracy;
  final double? brierScore;
  final double? baselineBrierScore;
  final double? reliabilityImprovementPct;
  final int trainingSamples;
  final int validationSamples;
  final int testSamples;
  final int independentTestBlocks;
  final DateTime generatedAt;

  bool get canDisplaySignal => status == ForecastStatus.validatedCandidate;

  Map<String, dynamic> toJson() => {
    'horizon': horizon.label,
    'status': status.name,
    'up_probability': upProbability,
    'down_probability': downProbability,
    'expected_move_pct': expectedMovePct,
    'expected_upside_pct': expectedUpsidePct,
    'expected_downside_pct': expectedDownsidePct,
    'test_accuracy': testAccuracy,
    'brier_score': brierScore,
    'baseline_brier_score': baselineBrierScore,
    'reliability_improvement_pct': reliabilityImprovementPct,
    'training_samples': trainingSamples,
    'validation_samples': validationSamples,
    'test_samples': testSamples,
    'independent_test_blocks': independentTestBlocks,
    'generated_at': generatedAt.toIso8601String(),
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
      brierScore: (json['brier_score'] as num?)?.toDouble(),
      baselineBrierScore: (json['baseline_brier_score'] as num?)?.toDouble(),
      reliabilityImprovementPct: (json['reliability_improvement_pct'] as num?)?.toDouble(),
      trainingSamples: (json['training_samples'] as num).toInt(),
      validationSamples: (json['validation_samples'] as num).toInt(),
      testSamples: (json['test_samples'] as num).toInt(),
      independentTestBlocks: (json['independent_test_blocks'] as num?)?.toInt() ?? 0,
      generatedAt: DateTime.parse(json['generated_at'] as String),
    );
  }
}

/// A lightweight, on-device research model.
///
/// It uses chronological train/calibration/test partitions, purges forward
/// labels at split boundaries, and only marks a result as a candidate when
/// the out-of-sample Brier score beats the constant-probability baseline.
/// This is a research signal, not a guarantee or trading instruction.
class OnDeviceForecastEngine {
  const OnDeviceForecastEngine();

  static const int _warmupBars = 60;
  static const int _featureCount = 9;
  static const int _minimumTrainSamples = 100;
  static const int _minimumValidationSamples = 30;
  static const int _minimumTestSamples = 30;
  static const int _minimumIndependentTestBlocks = 10;
  static const double _minimumBrierImprovementPct = 5.0;

  ForecastResult forecast({
    required List<ForecastCandle> candles,
    required ForecastHorizon horizon,
  }) {
    final now = DateTime.now().toUtc();
    final firstIndex = _warmupBars;
    final lastExclusive = candles.length - horizon.forwardBars;
    final available = lastExclusive - firstIndex;

    if (available <= 0) {
      return _insufficient(horizon, now);
    }

    final trainBoundary = firstIndex + (available * 0.70).floor();
    final validationBoundary = firstIndex + (available * 0.85).floor();

    final train = <_Example>[];
    final validation = <_Example>[];
    final test = <_Example>[];

    for (var index = firstIndex; index < trainBoundary - horizon.forwardBars; index++) {
      final example = _makeExample(candles, index, horizon.forwardBars);
      if (example != null) train.add(example);
    }
    for (var index = trainBoundary; index < validationBoundary - horizon.forwardBars; index++) {
      final example = _makeExample(candles, index, horizon.forwardBars);
      if (example != null) validation.add(example);
    }
    for (var index = validationBoundary; index < lastExclusive; index++) {
      final example = _makeExample(candles, index, horizon.forwardBars);
      if (example != null) test.add(example);
    }

    if (train.length < _minimumTrainSamples ||
        validation.length < _minimumValidationSamples ||
        test.length < _minimumTestSamples) {
      return _insufficient(
        horizon,
        now,
        training: train.length,
        validation: validation.length,
        testing: test.length,
      );
    }

    final scaler = _Scaler.fit(train.map((item) => item.features).toList());
    final scaledTrain = train.map((item) => _Example(
      scaler.transform(item.features),
      item.label,
      item.returnPct,
    )).toList();
    final scaledValidation = validation.map((item) => _Example(
      scaler.transform(item.features),
      item.label,
      item.returnPct,
    )).toList();
    final scaledTest = test.map((item) => _Example(
      scaler.transform(item.features),
      item.label,
      item.returnPct,
    )).toList();

    final classifier = _LogisticModel.fit(scaledTrain);
    final calibrator = _PlattCalibrator.fit(
      scaledValidation.map((item) => classifier.logit(item.features)).toList(),
      scaledValidation.map((item) => item.label).toList(),
    );

    // Evaluate only non-overlapping forward-return windows. Evaluating every
    // candle would count highly overlapping labels as independent evidence and
    // make the reported confidence look much stronger than it really is.
    final independentTest = <_Example>[];
    for (var index = 0; index < scaledTest.length; index += horizon.forwardBars) {
      independentTest.add(scaledTest[index]);
    }
    final independentTestBlocks = independentTest.length;
    final testLabels = independentTest.map((item) => item.label).toList();
    final testProbabilities = independentTest
        .map((item) => calibrator.predict(classifier.logit(item.features)))
        .toList();

    // The constant baseline is estimated from training labels only. It must
    // never use the held-out test labels to choose its probability.
    final trainingBaseRate = scaledTrain
        .map((item) => item.label)
        .reduce((a, b) => a + b) / scaledTrain.length;
    final modelBrier = _brier(testLabels, testProbabilities);
    final baselineBrier = _brier(
      testLabels,
      List<double>.filled(testLabels.length, trainingBaseRate),
    );
    final accuracy = _accuracy(testLabels, testProbabilities);
    final improvement = baselineBrier <= 0
        ? 0.0
        : ((baselineBrier - modelBrier) / baselineBrier) * 100.0;

    // Paired loss differences are calculated on the non-overlapping windows.
    // A candidate needs a positive 95% lower confidence bound, at least 10
    // independent windows, and at least 5% improvement over the train-only
    // constant baseline.
    final pairedImprovements = List<double>.generate(testLabels.length, (index) {
      final label = testLabels[index];
      final modelLoss = math.pow(testProbabilities[index] - label, 2).toDouble();
      final baselineLoss = math.pow(trainingBaseRate - label, 2).toDouble();
      return baselineLoss - modelLoss;
    });
    final meanPairedImprovement = pairedImprovements.isEmpty
        ? 0.0
        : pairedImprovements.reduce((a, b) => a + b) / pairedImprovements.length;
    final pairedVariance = pairedImprovements.length < 2
        ? 0.0
        : pairedImprovements
            .map((value) => math.pow(value - meanPairedImprovement, 2).toDouble())
            .reduce((a, b) => a + b) / (pairedImprovements.length - 1);
    final pairedStandardError = pairedImprovements.isEmpty
        ? double.infinity
        : math.sqrt(pairedVariance / pairedImprovements.length);
    final lowerConfidenceBound = meanPairedImprovement - (1.96 * pairedStandardError);

    final currentFeatures = _featuresAt(candles, candles.length - 1);
    if (currentFeatures == null) {
      return _insufficient(
        horizon,
        now,
        training: train.length,
        validation: validation.length,
        testing: test.length,
      );
    }

    final currentProbability = calibrator.predict(
      classifier.logit(scaler.transform(currentFeatures)),
    );
    final regressor = _LinearModel.fit(scaledTrain);
    final expectedMove = regressor.predict(scaler.transform(currentFeatures));
    final positiveReturns = train
        .where((item) => item.returnPct > 0)
        .map((item) => item.returnPct)
        .toList();
    final negativeReturns = train
        .where((item) => item.returnPct < 0)
        .map((item) => item.returnPct.abs())
        .toList();

    final isCandidate = independentTestBlocks >= _minimumIndependentTestBlocks &&
        improvement >= _minimumBrierImprovementPct &&
        lowerConfidenceBound > 0.0;
    return ForecastResult(
      horizon: horizon,
      status: isCandidate ? ForecastStatus.validatedCandidate : ForecastStatus.lowReliability,
      upProbability: currentProbability,
      downProbability: 1.0 - currentProbability,
      expectedMovePct: expectedMove,
      expectedUpsidePct: _meanOrNull(positiveReturns),
      expectedDownsidePct: _meanOrNull(negativeReturns),
      testAccuracy: accuracy,
      brierScore: modelBrier,
      baselineBrierScore: baselineBrier,
      reliabilityImprovementPct: improvement,
      trainingSamples: train.length,
      validationSamples: validation.length,
      testSamples: test.length,
      independentTestBlocks: independentTestBlocks,
      generatedAt: now,
    );
  }

  ForecastResult _insufficient(
    ForecastHorizon horizon,
    DateTime now, {
    int training = 0,
    int validation = 0,
    int testing = 0,
  }) => ForecastResult(
    horizon: horizon,
    status: ForecastStatus.insufficientHistory,
    upProbability: null,
    downProbability: null,
    expectedMovePct: null,
    expectedUpsidePct: null,
    expectedDownsidePct: null,
    testAccuracy: null,
    brierScore: null,
    baselineBrierScore: null,
    reliabilityImprovementPct: null,
    trainingSamples: training,
    validationSamples: validation,
    testSamples: testing,
    independentTestBlocks: 0,
    generatedAt: now,
  );

  _Example? _makeExample(List<ForecastCandle> candles, int index, int horizon) {
    final features = _featuresAt(candles, index);
    if (features == null) return null;
    final current = candles[index].close;
    final future = candles[index + horizon].close;
    if (current <= 0 || !current.isFinite || !future.isFinite) return null;
    final move = ((future / current) - 1.0) * 100.0;
    if (!move.isFinite) return null;
    return _Example(features, future > current ? 1.0 : 0.0, move);
  }

  List<double>? _featuresAt(List<ForecastCandle> candles, int index) {
    if (index < _warmupBars || index >= candles.length) return null;
    final close = candles[index].close;
    if (close <= 0 || !close.isFinite) return null;

    double pctReturn(int bars) {
      final prior = candles[index - bars].close;
      return prior <= 0 ? 0.0 : ((close / prior) - 1.0) * 100.0;
    }

    final ema20 = _emaAt(candles, index, 20);
    final ema50 = _emaAt(candles, index, 50);
    final ema12 = _emaAt(candles, index, 12);
    final ema26 = _emaAt(candles, index, 26);
    final rsi = _rsiAt(candles, index, 14);
    final volumeStart = index - 19;
    final averageVolume = candles
        .getRange(volumeStart, index + 1)
        .map((item) => item.volume)
        .reduce((a, b) => a + b) / 20.0;
    final volumeRatio = averageVolume <= 0 ? 1.0 : candles[index].volume / averageVolume;
    final volatility = _volatilityAt(candles, index, 20);
    final macdPct = ema12 == null || ema26 == null
        ? 0.0
        : ((ema12 - ema26) / close) * 100.0;
    final bodyPct = ((candles[index].close - candles[index].open) / close) * 100.0;

    final features = <double>[
      pctReturn(1),
      pctReturn(5),
      pctReturn(20),
      ((rsi ?? 50.0) - 50.0) / 50.0,
      ema20 == null ? 0.0 : ((close / ema20) - 1.0) * 100.0,
      ema50 == null ? 0.0 : ((close / ema50) - 1.0) * 100.0,
      (volumeRatio - 1.0).clamp(-3.0, 5.0).toDouble(),
      volatility,
      macdPct + bodyPct * 0.25,
    ];
    if (features.length != _featureCount || features.any((item) => !item.isFinite)) {
      return null;
    }
    return features;
  }

  double? _emaAt(List<ForecastCandle> candles, int index, int period) {
    if (index + 1 < period) return null;
    var value = candles[index - period + 1].close;
    final multiplier = 2.0 / (period + 1.0);
    for (var i = index - period + 2; i <= index; i++) {
      value = (candles[i].close - value) * multiplier + value;
    }
    return value;
  }

  double? _rsiAt(List<ForecastCandle> candles, int index, int period) {
    if (index < period) return null;
    var gain = 0.0;
    var loss = 0.0;
    for (var i = index - period + 1; i <= index; i++) {
      final change = candles[i].close - candles[i - 1].close;
      if (change > 0) {
        gain += change;
      } else {
        loss -= change;
      }
    }
    if (loss == 0) return gain == 0 ? 50.0 : 100.0;
    final relativeStrength = gain / loss;
    return 100.0 - (100.0 / (1.0 + relativeStrength));
  }

  double _volatilityAt(List<ForecastCandle> candles, int index, int period) {
    final returns = <double>[];
    for (var i = index - period + 1; i <= index; i++) {
      final prior = candles[i - 1].close;
      if (prior > 0) returns.add((candles[i].close / prior) - 1.0);
    }
    if (returns.length < 2) return 0.0;
    final mean = returns.reduce((a, b) => a + b) / returns.length;
    final variance = returns.map((item) => math.pow(item - mean, 2).toDouble())
        .reduce((a, b) => a + b) / (returns.length - 1);
    return math.sqrt(variance) * 100.0;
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
    return values.reduce((a, b) => a + b) / values.length;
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
    final means = List<double>.filled(_featureCount, 0.0);
    final scales = List<double>.filled(_featureCount, 0.0);
    for (final row in rows) {
      for (var i = 0; i < _featureCount; i++) {
        means[i] += row[i];
      }
    }
    for (var i = 0; i < _featureCount; i++) {
      means[i] /= rows.length;
    }
    for (final row in rows) {
      for (var i = 0; i < _featureCount; i++) {
        scales[i] += math.pow(row[i] - means[i], 2).toDouble();
      }
    }
    for (var i = 0; i < _featureCount; i++) {
      scales[i] = math.sqrt(scales[i] / rows.length);
      if (scales[i] < 1e-8) scales[i] = 1.0;
    }
    return _Scaler(means, scales);
  }

  List<double> transform(List<double> values) => List<double>.generate(
    _featureCount,
    (index) => ((values[index] - means[index]) / scales[index]).clamp(-8.0, 8.0).toDouble(),
  );
}

const int _featureCount = 9;

class _LogisticModel {
  _LogisticModel(this.weights);
  final List<double> weights;

  factory _LogisticModel.fit(List<_Example> examples) {
    final weights = List<double>.filled(_featureCount + 1, 0.0);
    const learningRate = 0.04;
    const regularization = 0.002;
    for (var epoch = 0; epoch < 350; epoch++) {
      final gradients = List<double>.filled(weights.length, 0.0);
      for (final example in examples) {
        final error = _sigmoid(_dot(weights, example.features)) - example.label;
        gradients[0] += error;
        for (var i = 0; i < _featureCount; i++) {
          gradients[i + 1] += error * example.features[i];
        }
      }
      for (var i = 0; i < weights.length; i++) {
        final gradient = gradients[i] / examples.length;
        weights[i] -= learningRate * (gradient + (i == 0 ? 0.0 : regularization * weights[i]));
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
    const learningRate = 0.003;
    const regularization = 0.02;
    for (var epoch = 0; epoch < 500; epoch++) {
      final gradients = List<double>.filled(weights.length, 0.0);
      for (final example in examples) {
        final prediction = _dot(weights, example.features);
        final error = (prediction - example.returnPct).clamp(-10.0, 10.0).toDouble();
        gradients[0] += error;
        for (var i = 0; i < _featureCount; i++) {
          gradients[i + 1] += error * example.features[i];
        }
      }
      for (var i = 0; i < weights.length; i++) {
        final gradient = gradients[i] / examples.length;
        weights[i] -= learningRate * (gradient + (i == 0 ? 0.0 : regularization * weights[i]));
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
    const learningRate = 0.03;
    for (var epoch = 0; epoch < 250; epoch++) {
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
