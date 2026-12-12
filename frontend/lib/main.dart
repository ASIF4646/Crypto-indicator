import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const String _apiOverride = String.fromEnvironment('API_BASE_URL');
const String _binanceBase = 'https://data-api.binance.vision/api/v3';

String get _apiBase {
  if (_apiOverride.endsWith('/')) return _apiOverride.substring(0, _apiOverride.length - 1);
  return _apiOverride;
}

bool get _useDirectBinance => _apiBase.isEmpty;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MarketPilotApp());
}

class MarketPilotApp extends StatelessWidget {
  const MarketPilotApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MarketPilot AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0A1020),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF5B8CFF),
          brightness: Brightness.dark,
          surface: const Color(0xFF141E31),
        ),
        useMaterial3: true,
      ),
      home: const DashboardPage(),
    );
  }
}

class MarketTicker {
  const MarketTicker({
    required this.symbol,
    required this.lastPrice,
    required this.change24hPct,
    required this.high24h,
    required this.low24h,
  });

  final String symbol;
  final double lastPrice;
  final double change24hPct;
  final double high24h;
  final double low24h;

  factory MarketTicker.fromBackend(Map<String, dynamic> json) => MarketTicker(
        symbol: json['symbol'] as String,
        lastPrice: (json['last_price'] as num).toDouble(),
        change24hPct: (json['change_24h_pct'] as num).toDouble(),
        high24h: (json['high_24h'] as num).toDouble(),
        low24h: (json['low_24h'] as num).toDouble(),
      );

  factory MarketTicker.fromBinance(Map<String, dynamic> json) => MarketTicker(
        symbol: json['symbol'] as String,
        lastPrice: double.parse(json['lastPrice'].toString()),
        change24hPct: double.parse(json['priceChangePercent'].toString()),
        high24h: double.parse(json['highPrice'].toString()),
        low24h: double.parse(json['lowPrice'].toString()),
      );

  String get name => symbol == 'BTCUSDT' ? 'Bitcoin' : 'Ethereum';
  String get shortSymbol => symbol.replaceAll('USDT', '');
}

class Candle {
  const Candle(this.open, this.high, this.low, this.close, this.volume, {this.openTime = 0});

  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;
  final int openTime;

  factory Candle.fromBackend(Map<String, dynamic> json) => Candle(
        (json['open'] as num).toDouble(),
        (json['high'] as num).toDouble(),
        (json['low'] as num).toDouble(),
        (json['close'] as num).toDouble(),
        (json['volume'] as num).toDouble(),
        openTime: (json['open_time'] as num?)?.toInt() ?? 0,
      );

  factory Candle.fromBinanceRow(List<dynamic> row) => Candle(
        double.parse(row[1].toString()),
        double.parse(row[2].toString()),
        double.parse(row[3].toString()),
        double.parse(row[4].toString()),
        double.parse(row[5].toString()),
        openTime: int.parse(row[0].toString()),
      );
}

List<Candle> _aggregateCandles(List<Candle> source, int minutes, int limit) {
  final bucketMs = minutes * 60 * 1000;
  final grouped = <int, List<Candle>>{};
  for (final candle in source) {
    final bucket = (candle.openTime ~/ bucketMs) * bucketMs;
    grouped.putIfAbsent(bucket, () => []).add(candle);
  }
  final keys = grouped.keys.toList()..sort();
  final result = <Candle>[];
  for (var i = 0; i < keys.length; i++) {
    final bucket = keys[i];
    final group = grouped[bucket]!;
    if (group.length < minutes && i != keys.length - 1) continue;
    result.add(Candle(
      group.first.open,
      group.map((item) => item.high).reduce((a, b) => a > b ? a : b),
      group.map((item) => item.low).reduce((a, b) => a < b ? a : b),
      group.last.close,
      group.map((item) => item.volume).reduce((a, b) => a + b),
      openTime: bucket,
    ));
  }
  return result.length > limit ? result.sublist(result.length - limit) : result;
}

double? _ema(List<double> values, int period) {
  if (period <= 0 || values.length < period) return null;
  final multiplier = 2.0 / (period + 1.0);
  var current = values.take(period).reduce((a, b) => a + b) / period;
  for (final value in values.skip(period)) {
    current = (value - current) * multiplier + current;
  }
  return current;
}

double? _rsi(List<double> values, int period) {
  if (values.length <= period) return null;
  var gain = 0.0;
  var loss = 0.0;
  for (var i = 1; i <= period; i++) {
    final change = values[i] - values[i - 1];
    if (change > 0) {
      gain += change;
    } else {
      loss -= change;
    }
  }
  gain /= period;
  loss /= period;
  for (var i = period + 1; i < values.length; i++) {
    final change = values[i] - values[i - 1];
    gain = (gain * (period - 1) + (change > 0 ? change : 0)) / period;
    loss = (loss * (period - 1) + (change < 0 ? -change : 0)) / period;
  }
  if (loss == 0) return gain > 0 ? 100.0 : 50.0;
  final strength = gain / loss;
  return 100.0 - (100.0 / (1.0 + strength));
}

List<double?> _emaSeries(List<double> values, int period) {
  if (values.length < period) return List<double?>.filled(values.length, null);
  final output = List<double?>.filled(period - 1, null, growable: true);
  final multiplier = 2.0 / (period + 1.0);
  var current = values.take(period).reduce((a, b) => a + b) / period;
  output.add(current);
  for (final value in values.skip(period)) {
    current = (value - current) * multiplier + current;
    output.add(current);
  }
  return output;
}

double? _sma(List<double> values, int period) {
  if (period <= 0 || values.length < period) return null;
  return values.skip(values.length - period).reduce((a, b) => a + b) / period;
}

Map<String, double?> _bollinger(List<double> values, int period) {
  if (period <= 0 || values.length < period) {
    return {'middle': null, 'upper': null, 'lower': null, 'bandwidth_pct': null};
  }
  final window = values.skip(values.length - period).toList();
  final middle = window.reduce((a, b) => a + b) / period;
  final variance = window.map((value) => math.pow(value - middle, 2).toDouble()).reduce((a, b) => a + b) / period;
  final deviation = math.sqrt(variance);
  final upper = middle + 2 * deviation;
  final lower = middle - 2 * deviation;
  return {
    'middle': middle,
    'upper': upper,
    'lower': lower,
    'bandwidth_pct': middle == 0 ? null : (upper - lower) / middle * 100,
  };
}

double? _atr(List<Candle> candles, int period) {
  if (period <= 0 || candles.length <= period) return null;
  final ranges = <double>[];
  for (var i = 1; i < candles.length; i++) {
    final current = candles[i];
    final previousClose = candles[i - 1].close;
    ranges.add([
      current.high - current.low,
      (current.high - previousClose).abs(),
      (current.low - previousClose).abs(),
    ].reduce((a, b) => a > b ? a : b));
  }
  var value = ranges.take(period).reduce((a, b) => a + b) / period;
  for (final range in ranges.skip(period)) {
    value = (value * (period - 1) + range) / period;
  }
  return value;
}

double? _rollingVwap(List<Candle> candles, int period) {
  if (candles.isEmpty || period <= 0) return null;
  final window = candles.skip(math.max(0, candles.length - period).toInt());
  var weighted = 0.0;
  var totalVolume = 0.0;
  for (final candle in window) {
    final typical = (candle.high + candle.low + candle.close) / 3;
    weighted += typical * candle.volume;
    totalVolume += candle.volume;
  }
  return totalVolume <= 0 ? null : weighted / totalVolume;
}

double _obv(List<Candle> candles) {
  var value = 0.0;
  for (var i = 1; i < candles.length; i++) {
    if (candles[i].close > candles[i - 1].close) {
      value += candles[i].volume;
    } else if (candles[i].close < candles[i - 1].close) {
      value -= candles[i].volume;
    }
  }
  return value;
}

Map<String, double?> _stochastic(List<Candle> candles, int period) {
  if (period <= 0 || candles.length < period) return {'k': null, 'd': null};
  final values = <double>[];
  for (var end = period; end <= candles.length; end++) {
    final window = candles.sublist(end - period, end);
    final highest = window.map((item) => item.high).reduce((a, b) => a > b ? a : b);
    final lowest = window.map((item) => item.low).reduce((a, b) => a < b ? a : b);
    values.add(highest == lowest ? 50 : (window.last.close - lowest) / (highest - lowest) * 100);
  }
  final recent = values.skip(math.max(0, values.length - 3).toInt()).toList();
  return {
    'k': values.last,
    'd': recent.length < 3 ? null : recent.reduce((a, b) => a + b) / recent.length,
  };
}

List<String> _candlestickPatterns(List<Candle> candles) {
  if (candles.isEmpty) return [];
  final current = candles.last;
  final range = current.high - current.low;
  if (range <= 0) return [];
  final body = (current.close - current.open).abs();
  final upperWick = current.high - math.max(current.open, current.close);
  final lowerWick = math.min(current.open, current.close) - current.low;
  final patterns = <String>[];
  if (body <= range * 0.10) patterns.add('Doji');
  if (lowerWick >= math.max(body * 2, range * 0.35) &&
      upperWick <= range * 0.25 && current.close >= current.open) {
    patterns.add('Hammer candidate');
  }
  if (upperWick >= math.max(body * 2, range * 0.35) &&
      lowerWick <= range * 0.25 && current.close <= current.open) {
    patterns.add('Shooting star candidate');
  }
  if (candles.length >= 2) {
    final previous = candles[candles.length - 2];
    if (previous.close < previous.open && current.close > current.open &&
        current.open <= previous.close && current.close >= previous.open) {
      patterns.add('Bullish engulfing');
    }
    if (previous.close > previous.open && current.close < current.open &&
        current.open >= previous.close && current.close <= previous.open) {
      patterns.add('Bearish engulfing');
    }
    if (current.high <= previous.high && current.low >= previous.low) {
      patterns.add('Inside bar');
    }
  }
  return patterns;
}

Map<String, double?> _supportResistance(List<Candle> candles, int radius) {
  if (candles.length < radius * 2 + 1) return {'support': null, 'resistance': null};
  final supports = <double>[];
  final resistances = <double>[];
  final close = candles.last.close;
  for (var i = radius; i < candles.length - radius; i++) {
    final window = candles.sublist(i - radius, i + radius + 1);
    final low = candles[i].low;
    final high = candles[i].high;
    if (low == window.map((item) => item.low).reduce((a, b) => a < b ? a : b) && low < close) {
      supports.add(low);
    }
    if (high == window.map((item) => item.high).reduce((a, b) => a > b ? a : b) && high > close) {
      resistances.add(high);
    }
  }
  return {
    'support': supports.isEmpty ? null : supports.reduce((a, b) => a > b ? a : b),
    'resistance': resistances.isEmpty ? null : resistances.reduce((a, b) => a < b ? a : b),
  };
}

Map<String, dynamic> _calculateTechnical(List<Candle> candles) {
  final closes = candles.map((item) => item.close).toList();
  final volumes = candles.map((item) => item.volume).toList();
  final ema20 = _ema(closes, 20);
  final ema50 = _ema(closes, 50);
  final ema100 = _ema(closes, 100);
  final ema200 = _ema(closes, 200);
  var trend = 'insufficient_history';
  if (ema20 != null && ema50 != null) {
    if (closes.last > ema20 && ema20 > ema50) {
      trend = 'bullish';
    } else if (closes.last < ema20 && ema20 < ema50) {
      trend = 'bearish';
    } else {
      trend = 'neutral';
    }
  }

  final fast = _emaSeries(closes, 12);
  final slow = _emaSeries(closes, 26);
  final macdLine = <double>[];
  for (var i = 0; i < closes.length; i++) {
    if (fast[i] != null && slow[i] != null) {
      macdLine.add(fast[i]! - slow[i]!);
    }
  }
  final signal = _ema(macdLine, 9);
  final latestMacd = macdLine.isEmpty ? null : macdLine.last;
  final histogram = latestMacd != null && signal != null ? latestMacd - signal : null;
  final sampleCount = volumes.length > 1 ? math.min(20, volumes.length - 1).toInt() : 0;
  final baseline = sampleCount == 0
      ? <double>[]
      : volumes.skip(volumes.length - sampleCount - 1).take(sampleCount).toList();
  final averageVolume = baseline.isEmpty
      ? 0.0
      : baseline.reduce((a, b) => a + b) / baseline.length;
  final bands = _bollinger(closes, 20);
  final atr14 = _atr(candles, 14);
  final vwap20 = _rollingVwap(candles, 20);
  final stochastic14 = _stochastic(candles, 14);
  final scoreParts = <int>[];
  if (ema20 != null && ema50 != null) scoreParts.add(ema20 > ema50 ? 1 : ema20 < ema50 ? -1 : 0);
  if (ema20 != null) scoreParts.add(closes.last > ema20 ? 1 : closes.last < ema20 ? -1 : 0);
  if (histogram != null) scoreParts.add(histogram > 0 ? 1 : histogram < 0 ? -1 : 0);
  final rsi14 = _rsi(closes, 14);
  if (rsi14 != null) scoreParts.add(rsi14 > 55 ? 1 : rsi14 < 45 ? -1 : 0);
  if (vwap20 != null) scoreParts.add(closes.last > vwap20 ? 1 : closes.last < vwap20 ? -1 : 0);
  final k = stochastic14['k'];
  final d = stochastic14['d'];
  if (k != null && d != null) scoreParts.add(k > d ? 1 : k < d ? -1 : 0);
  final technicalScore = scoreParts.isEmpty
      ? 0
      : (100 * scoreParts.reduce((a, b) => a + b) / scoreParts.length).round();
  final technicalBias = technicalScore >= 25
      ? 'bullish'
      : technicalScore <= -25 ? 'bearish' : 'neutral';

  return {
    'technical_trend': trend,
    'technical_bias': technicalBias,
    'technical_score': technicalScore,
    'signal_strength': technicalScore.abs() >= 60
        ? 'strong'
        : technicalScore.abs() >= 35 ? 'moderate' : 'weak',
    'ema20': ema20,
    'ema50': ema50,
    'ema100': ema100,
    'ema200': ema200,
    'sma20': _sma(closes, 20),
    'sma50': _sma(closes, 50),
    'rsi14': rsi14,
    'volume_ratio': averageVolume > 0 ? volumes.last / averageVolume : null,
    'macd': {
      'line': latestMacd,
      'signal': signal,
      'histogram': histogram,
    },
    'bollinger_bands': bands,
    'atr14': atr14,
    'atr14_pct': atr14 != null && closes.last != 0 ? atr14 / closes.last * 100 : null,
    'stochastic14': stochastic14,
    'vwap20': vwap20,
    'obv': _obv(candles),
    'candlestick_patterns': _candlestickPatterns(candles),
    'support_resistance': _supportResistance(candles, 2),
    'interpretation': 'Technical score is indicator agreement, not a calibrated prediction probability.',
  };
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  List<MarketTicker> _markets = [];
  List<Candle> _candles = [];
  Map<String, dynamic>? _technical;
  Map<String, dynamic>? _multiTimeframe;
  String _symbol = 'BTCUSDT';
  String _interval = '1m';
  String? _error;
  bool _loading = true;
  bool _refreshing = false;
  DateTime? _lastUpdated;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Uri _backendUri(String path) => Uri.parse(_apiBase + path);

  Future<MarketTicker> _fetchDirectTicker(String symbol) async {
    final response = await http.get(
      Uri.parse(_binanceBase + '/ticker/24hr?symbol=' + symbol),
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Binance ticker returned HTTP ' + response.statusCode.toString());
    }
    return MarketTicker.fromBinance(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<Candle>> _fetchDirectCandles() =>
      _fetchDirectCandlesFor(_symbol, _interval, 100);

  Future<List<Candle>> _fetchDirectCandlesFor(
      String symbol, String interval, int limit) async {
    final isCustomMinute = interval == '10m' || interval == '20m';
    final minutes = isCustomMinute ? int.parse(interval.substring(0, interval.length - 1)) : 1;
    final sourceInterval = isCustomMinute ? '1m' : interval;
    final sourceLimit = isCustomMinute ? math.min(1000, limit * minutes).toInt() : limit;
    final uri = Uri.parse(
      _binanceBase + '/klines?symbol=' + symbol + '&interval=' + sourceInterval + '&limit=' + sourceLimit.toString(),
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('Binance candles returned HTTP ' + response.statusCode.toString());
    }
    final rows = jsonDecode(response.body) as List<dynamic>;
    final candles = rows.map((row) => Candle.fromBinanceRow(row as List<dynamic>)).toList();
    return isCustomMinute ? _aggregateCandles(candles, minutes, limit) : candles;
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _refreshing = true);
    try {
      List<MarketTicker> markets;
      List<Candle> candles;
      Map<String, dynamic>? technical;
      Map<String, dynamic>? multiTimeframe;

      if (_useDirectBinance) {
        markets = await Future.wait(
          ['BTCUSDT', 'ETHUSDT'].map(_fetchDirectTicker),
        );
        candles = await _fetchDirectCandles();
        technical = _calculateTechnical(candles);
        final frameNames = ['15m', '1h', '4h', '1d'];
        final frameCandles = await Future.wait(
          frameNames.map((frame) => _fetchDirectCandlesFor(_symbol, frame, 200)),
        );
        final frameAnalyses = <String, dynamic>{
          for (var i = 0; i < frameNames.length; i++)
            frameNames[i]: _calculateTechnical(frameCandles[i]),
        };
        final frameScores = frameAnalyses.values
            .map((item) => (item['technical_score'] as num).toDouble())
            .toList();
        final consensusScore = frameScores.reduce((a, b) => a + b) / frameScores.length;
        multiTimeframe = {
          'timeframes': frameAnalyses,
          'consensus': {
            'score': consensusScore.round(),
            'bias': consensusScore >= 25
                ? 'bullish'
                : consensusScore <= -25 ? 'bearish' : 'mixed_or_neutral',
          },
        };
      } else {
        final response = await http.get(_backendUri('/api/v1/market/overview'))
            .timeout(const Duration(seconds: 15));
        if (response.statusCode != 200) {
          throw Exception('Market API returned HTTP ' + response.statusCode.toString());
        }
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        markets = (decoded['markets'] as List<dynamic>)
            .map((item) => MarketTicker.fromBackend(item as Map<String, dynamic>))
            .toList();

        final candleResponse = await http.get(_backendUri(
          '/api/v1/market/klines?symbol=$_symbol&interval=$_interval&limit=100',
        )).timeout(const Duration(seconds: 15));
        if (candleResponse.statusCode != 200) {
          throw Exception('Candle API returned HTTP ' + candleResponse.statusCode.toString());
        }
        final candleJson = jsonDecode(candleResponse.body) as Map<String, dynamic>;
        candles = (candleJson['candles'] as List<dynamic>)
            .map((item) => Candle.fromBackend(item as Map<String, dynamic>))
            .toList();

        try {
          final result = await http.get(_backendUri(
            '/api/v1/analysis/technical?symbol=$_symbol&interval=$_interval',
          )).timeout(const Duration(seconds: 15));
          if (result.statusCode == 200) {
            technical = jsonDecode(result.body) as Map<String, dynamic>;
          }
        } catch (_) {
          technical = null;
        }
        try {
          final multiResult = await http.get(_backendUri(
            '/api/v1/analysis/multi-timeframe?symbol=$_symbol',
          )).timeout(const Duration(seconds: 20));
          if (multiResult.statusCode == 200) {
            multiTimeframe = jsonDecode(multiResult.body) as Map<String, dynamic>;
          }
        } catch (_) {
          multiTimeframe = null;
        }
      }

      if (!mounted) return;
      setState(() {
        _markets = markets;
        _candles = candles;
        _technical = technical;
        _multiTimeframe = multiTimeframe;
        _lastUpdated = DateTime.now();
        _error = null;
        _loading = false;
        _refreshing = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
        _refreshing = false;
      });
    }
  }

  void _selectMarket(String symbol) {
    if (_symbol == symbol) return;
    setState(() => _symbol = symbol);
    _refresh();
  }

  void _selectInterval(String interval) {
    if (_interval == interval) return;
    setState(() => _interval = interval);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth > 900;
              return SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.symmetric(horizontal: wide ? 32 : 16, vertical: 22),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1400),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _header(wide),
                        const SizedBox(height: 24),
                        _statusBanner(),
                        const SizedBox(height: 22),
                        _sectionTitle('Market overview', 'Public BTC/ETH market data · refresh every 60 seconds'),
                        const SizedBox(height: 12),
                        _marketGrid(wide),
                        const SizedBox(height: 24),
                        _sectionTitle('Live candlestick chart', _symbol + ' · ' + _interval),
                        const SizedBox(height: 12),
                        _chartCard(),
                        const SizedBox(height: 24),
                        _sectionTitle('Technical indicators', 'Indicator confluence and price-action context, not a future-price guarantee'),
                        const SizedBox(height: 12),
                        _indicatorCard(wide),
                        const SizedBox(height: 24),
                        _sectionTitle('Multi-timeframe confirmation', '15m · 1h · 4h · 1d trend agreement'),
                        const SizedBox(height: 12),
                        _multiTimeframeCard(),
                        const SizedBox(height: 24),
                        _sectionTitle('AI prediction desk', 'Forecasts are locked until model validation'),
                        const SizedBox(height: 12),
                        _predictionCard(),
                        const SizedBox(height: 24),
                        _sectionTitle('News intelligence', 'News provider and source verification are pending'),
                        const SizedBox(height: 12),
                        _emptyCard('News headlines, source attribution, sentiment and notifications will appear after a news provider is connected.'),
                        const SizedBox(height: 24),
                        _sectionTitle('Fundamental & macro analysis', 'Asset-specific fundamentals require verified market-data providers'),
                        const SizedBox(height: 12),
                        _emptyCard('Crypto network metrics, stock financials, FX macro data and gold real-yield context are planned. Missing data will be shown as unavailable, never estimated.'),
                        const SizedBox(height: 20),
                        _footer(),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header(bool wide) => Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xFF1B3158),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.candlestick_chart, color: Color(0xFF8DB5FF), size: 28),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('MarketPilot AI', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                Text('Market intelligence terminal', style: TextStyle(color: Color(0xFF9BAAC3), fontSize: 12)),
              ],
            ),
          ),
          if (wide && _lastUpdated != null)
            Text('Updated ' + _lastUpdated!.toLocal().toString().substring(11, 19),
                style: const TextStyle(color: Color(0xFF9BAAC3), fontSize: 12)),
          IconButton(
            tooltip: 'Refresh market data',
            onPressed: _refreshing ? null : _refresh,
            icon: _refreshing
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      );

  Widget _statusBanner() {
    final hasError = _error != null;
    final message = hasError
        ? _error!
        : (_useDirectBinance
            ? 'Connected directly to Binance public data · auto-refresh enabled'
            : 'Connected to MarketPilot API · auto-refresh enabled');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: hasError ? const Color(0xFF3B2528) : const Color(0xFF172D2A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: hasError ? const Color(0xFF744047) : const Color(0xFF285A4D)),
      ),
      child: Row(
        children: [
          Icon(hasError ? Icons.warning_amber_rounded : Icons.wifi_tethering,
              color: hasError ? const Color(0xFFFFB4A9) : const Color(0xFF69D6A6)),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text(subtitle, style: const TextStyle(color: Color(0xFF91A0B8), fontSize: 11)),
        ],
      );

  Widget _marketGrid(bool wide) {
    if (_loading && _markets.isEmpty) {
      return const Center(child: Padding(
        padding: EdgeInsets.all(24),
        child: CircularProgressIndicator(),
      ));
    }
    if (_markets.isEmpty) return _emptyCard('No market data available. Check the internet connection.');
    return GridView.count(
      crossAxisCount: wide ? 2 : 1,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: wide ? 3.6 : 2.9,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      children: _markets.map(_marketCard).toList(),
    );
  }

  Widget _marketCard(MarketTicker market) {
    final positive = market.change24hPct >= 0;
    final selected = market.symbol == _symbol;
    final accent = positive ? const Color(0xFF43D6A0) : const Color(0xFFFF7185);
    final changeText = (positive ? '+' : '') + market.change24hPct.toStringAsFixed(2) + '%';
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => _selectMarket(market.symbol),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF141E31),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? const Color(0xFF5B8CFF) : const Color(0xFF263650)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Text(market.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(width: 7),
                Text(market.shortSymbol, style: const TextStyle(color: Color(0xFF91A0B8), fontSize: 11)),
                const Spacer(),
                Text(changeText, style: TextStyle(color: accent, fontWeight: FontWeight.w700)),
              ],
            ),
            Text('\$' + market.lastPrice.toStringAsFixed(2),
                style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
            Text(
              '24h range: \$' + market.low24h.toStringAsFixed(2) + ' – \$' + market.high24h.toStringAsFixed(2),
              style: const TextStyle(color: Color(0xFF91A0B8), fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chartCard() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: _panelDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: ['1m', '3m', '5m', '10m', '15m', '20m', '30m', '1h', '2h', '4h', '6h', '12h', '1d', '3d', '1w', '1M'].map((value) {
                return ChoiceChip(
                  label: Text(value),
                  selected: _interval == value,
                  onSelected: (_) => _selectInterval(value),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 250,
              width: double.infinity,
              child: _candles.isEmpty
                  ? Center(
                      child: Text(_loading ? 'Loading candles…' : 'No candle data available',
                          style: const TextStyle(color: Color(0xFF91A0B8))),
                    )
                  : CustomPaint(
                      painter: CandleChartPainter(_candles),
                      child: const SizedBox.expand(),
                    ),
            ),
            const SizedBox(height: 8),
            const Text('Source: Binance public market data. Candles are historical OHLCV, not predictions.',
                style: TextStyle(color: Color(0xFF91A0B8), fontSize: 10)),
          ],
        ),
      );

  Widget _indicatorCard(bool wide) {
    final data = _technical;
    if (data == null) return _emptyCard('Technical indicators are loading or unavailable.');
    final macdData = data['macd'] as Map<String, dynamic>? ?? {};
    final bands = data['bollinger_bands'] as Map<String, dynamic>? ?? {};
    final levels = data['support_resistance'] as Map<String, dynamic>? ?? {};
    final stochasticData = data['stochastic14'] as Map<String, dynamic>? ?? {};
    final patterns = (data['candlestick_patterns'] as List<dynamic>? ?? []).join(', ');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: wide ? 34 : 18,
            runSpacing: 16,
            children: [
              _indicator('Technical bias', data['technical_bias']?.toString() ?? data['technical_trend']?.toString() ?? '—'),
              _indicator('Confluence score', _format(data['technical_score']) + ' / 100'),
              _indicator('Signal strength', data['signal_strength']?.toString() ?? '—'),
              _indicator('RSI 14', _format(data['rsi14'])),
              _indicator('EMA 20', _format(data['ema20'])),
              _indicator('EMA 50', _format(data['ema50'])),
              _indicator('EMA 100', _format(data['ema100'])),
              _indicator('EMA 200', _format(data['ema200'])),
              _indicator('SMA 20', _format(data['sma20'])),
              _indicator('SMA 50', _format(data['sma50'])),
              _indicator('MACD histogram', _format(macdData['histogram'])),
              _indicator('Volume ratio', _format(data['volume_ratio'])),
              _indicator('ATR 14', _format(data['atr14'])),
              _indicator('ATR 14 %', _format(data['atr14_pct'])),
              _indicator('Stochastic %K', _format(stochasticData['k'])),
              _indicator('Stochastic %D', _format(stochasticData['d'])),
              _indicator('VWAP 20', _format(data['vwap20'])),
              _indicator('OBV', _format(data['obv'])),
              _indicator('Bollinger upper', _format(bands['upper'])),
              _indicator('Bollinger lower', _format(bands['lower'])),
              _indicator('Support', _format(levels['support'])),
              _indicator('Resistance', _format(levels['resistance'])),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            patterns.isEmpty ? 'Candlestick patterns: no clear pattern detected' : 'Candlestick patterns: ' + patterns,
            style: const TextStyle(color: Color(0xFFB5C0D1), fontSize: 12),
          ),
          const SizedBox(height: 6),
          const Text(
            'Confluence score is not a prediction probability. Patterns need trend and volume confirmation.',
            style: TextStyle(color: Color(0xFF91A0B8), fontSize: 10),
          ),
        ],
      ),
    );
  }

  String _format(dynamic value) {
    if (value == null) return 'N/A';
    if (value is num) return value.toStringAsFixed(2);
    return value.toString();
  }

  Widget _indicator(String label, String value) => SizedBox(
        width: 125,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Color(0xFF91A0B8), fontSize: 11)),
            const SizedBox(height: 5),
            Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ],
        ),
      );

  Widget _multiTimeframeCard() {
    final data = _multiTimeframe;
    if (data == null) {
      return _emptyCard('Multi-timeframe analysis is unavailable. Check the data connection.');
    }
    final timeframes = data['timeframes'] as Map<String, dynamic>? ?? {};
    final consensus = data['consensus'] as Map<String, dynamic>? ?? {};
    final frames = ['15m', '1h', '4h', '1d'];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 24,
            runSpacing: 14,
            children: frames.map((frame) {
              final item = timeframes[frame] as Map<String, dynamic>? ?? {};
              final score = item['technical_score'];
              final bias = item['technical_bias'] ?? item['technical_trend'] ?? 'N/A';
              return _indicator(frame, bias.toString() + ' · ' + _format(score));
            }).toList(),
          ),
          const SizedBox(height: 12),
          Text(
            'Overall technical consensus: ' +
                (consensus['bias']?.toString() ?? 'unavailable') +
                ' · score ' + _format(consensus['score']) + ' / 100',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
          ),
          const SizedBox(height: 5),
          const Text(
            'Timeframe agreement is context, not a calibrated probability. Conflicting timeframes lower signal quality.',
            style: TextStyle(color: Color(0xFF91A0B8), fontSize: 10),
          ),
        ],
      ),
    );
  }

  Widget _predictionCard() {
    MarketTicker? selectedMarket;
    for (final market in _markets) {
      if (market.symbol == _symbol) {
        selectedMarket = market;
        break;
      }
    }
    final currentPrice = selectedMarket == null
        ? 'Unavailable'
        : '\

  Widget _emptyCard(String message) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: _panelDecoration(),
        child: Text(message, style: const TextStyle(color: Color(0xFF9BAAC3), fontSize: 12)),
      );

  BoxDecoration _panelDecoration() => BoxDecoration(
        color: const Color(0xFF141E31),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF263650)),
      );

  Widget _footer() => Row(
        children: [
          const Icon(Icons.shield_outlined, size: 15, color: Color(0xFF91A0B8)),
          const SizedBox(width: 7),
          const Expanded(
            child: Text('Research tool only · Not financial advice · No live order execution',
                style: TextStyle(color: Color(0xFF91A0B8), fontSize: 10)),
          ),
          if (_lastUpdated != null)
            Text('Updated ' + _lastUpdated!.toLocal().toString().substring(11, 19),
                style: const TextStyle(color: Color(0xFF91A0B8), fontSize: 10)),
        ],
      );
}

class CandleChartPainter extends CustomPainter {
  CandleChartPainter(this.candles);
  final List<Candle> candles;

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty || size.width <= 0 || size.height <= 0) return;
    final minPrice = candles.map((item) => item.low).reduce((a, b) => a < b ? a : b);
    final maxPrice = candles.map((item) => item.high).reduce((a, b) => a > b ? a : b);
    final range = (maxPrice - minPrice).abs() < 0.0000001 ? 1.0 : maxPrice - minPrice;
    const padding = 10.0;
    final chartHeight = size.height - padding * 2;
    final slot = size.width / candles.length;
    final bodyWidth = math.max(2.0, math.min(9.0, slot * 0.62)).toDouble();
    double y(double price) => padding + ((maxPrice - price) / range) * chartHeight;

    final wickPaint = Paint()..strokeWidth = 1.2;
    final bodyPaint = Paint()..style = PaintingStyle.fill;
    for (var index = 0; index < candles.length; index++) {
      final candle = candles[index];
      final x = slot * index + slot / 2;
      final rising = candle.close >= candle.open;
      final color = rising ? const Color(0xFF36C995) : const Color(0xFFFF7185);
      wickPaint.color = color;
      bodyPaint.color = color;
      canvas.drawLine(Offset(x, y(candle.high)), Offset(x, y(candle.low)), wickPaint);
      final top = math.min(y(candle.open), y(candle.close)).toDouble();
      final height = math.max(1.5, (y(candle.open) - y(candle.close)).abs()).toDouble();
      canvas.drawRect(Rect.fromLTWH(x - bodyWidth / 2, top, bodyWidth, height), bodyPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CandleChartPainter oldDelegate) => oldDelegate.candles != candles;
}
 + _format(selectedMarket.lastPrice) + ' USDT';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: const Color(0xFF242B3A),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF515B70)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lock_outline_rounded, color: Color(0xFFFFC56E), size: 23),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Validated forecast is not enabled yet',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _indicator('Current spot reference', currentPrice),
          const SizedBox(height: 16),
          Wrap(
            spacing: 22,
            runSpacing: 16,
            children: [
              _indicator('P(UP)', '—'),
              _indicator('P(DOWN)', '—'),
              _indicator('P(SIDEWAYS)', '—'),
              _indicator('Median move', '— %'),
              _indicator('P10 price', '—'),
              _indicator('P90 price', '—'),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'The forecast panel will show the probability of direction separately from the expected percentage move. Return quantiles will be converted into a lower, median and upper projected price range.',
            style: TextStyle(color: Color(0xFFB5C0D1), fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 7),
          const Text(
            'No forecast percentages are displayed until the model passes chronological backtesting and probability/range calibration.',
            style: TextStyle(color: Color(0xFFFFC56E), fontSize: 11, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _emptyCard(String message) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: _panelDecoration(),
        child: Text(message, style: const TextStyle(color: Color(0xFF9BAAC3), fontSize: 12)),
      );

  BoxDecoration _panelDecoration() => BoxDecoration(
        color: const Color(0xFF141E31),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF263650)),
      );

  Widget _footer() => Row(
        children: [
          const Icon(Icons.shield_outlined, size: 15, color: Color(0xFF91A0B8)),
          const SizedBox(width: 7),
          const Expanded(
            child: Text('Research tool only · Not financial advice · No live order execution',
                style: TextStyle(color: Color(0xFF91A0B8), fontSize: 10)),
          ),
          if (_lastUpdated != null)
            Text('Updated ' + _lastUpdated!.toLocal().toString().substring(11, 19),
                style: const TextStyle(color: Color(0xFF91A0B8), fontSize: 10)),
        ],
      );
}

class CandleChartPainter extends CustomPainter {
  CandleChartPainter(this.candles);
  final List<Candle> candles;

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty || size.width <= 0 || size.height <= 0) return;
    final minPrice = candles.map((item) => item.low).reduce((a, b) => a < b ? a : b);
    final maxPrice = candles.map((item) => item.high).reduce((a, b) => a > b ? a : b);
    final range = (maxPrice - minPrice).abs() < 0.0000001 ? 1.0 : maxPrice - minPrice;
    const padding = 10.0;
    final chartHeight = size.height - padding * 2;
    final slot = size.width / candles.length;
    final bodyWidth = math.max(2.0, math.min(9.0, slot * 0.62)).toDouble();
    double y(double price) => padding + ((maxPrice - price) / range) * chartHeight;

    final wickPaint = Paint()..strokeWidth = 1.2;
    final bodyPaint = Paint()..style = PaintingStyle.fill;
    for (var index = 0; index < candles.length; index++) {
      final candle = candles[index];
      final x = slot * index + slot / 2;
      final rising = candle.close >= candle.open;
      final color = rising ? const Color(0xFF36C995) : const Color(0xFFFF7185);
      wickPaint.color = color;
      bodyPaint.color = color;
      canvas.drawLine(Offset(x, y(candle.high)), Offset(x, y(candle.low)), wickPaint);
      final top = math.min(y(candle.open), y(candle.close)).toDouble();
      final height = math.max(1.5, (y(candle.open) - y(candle.close)).abs()).toDouble();
      canvas.drawRect(Rect.fromLTWH(x - bodyWidth / 2, top, bodyWidth, height), bodyPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CandleChartPainter oldDelegate) => oldDelegate.candles != candles;
}
