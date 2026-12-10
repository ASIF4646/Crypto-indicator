import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const String _apiOverride = String.fromEnvironment('API_BASE_URL');
const String _binanceBase = 'https://data-api.binance.vision/api/v3';

String get _apiBase => _apiOverride.replaceFirst(RegExp(r'/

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

  factory MarketTicker.fromJson(Map<String, dynamic> json) => MarketTicker(
        symbol: json['symbol'] as String,
        lastPrice: (json['last_price'] as num).toDouble(),
        change24hPct: (json['change_24h_pct'] as num).toDouble(),
        high24h: (json['high_24h'] as num).toDouble(),
        low24h: (json['low_24h'] as num).toDouble(),
      );

  factory MarketTicker.fromBinanceJson(Map<String, dynamic> json) => MarketTicker(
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
  const Candle(this.open, this.high, this.low, this.close, this.volume);
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  factory Candle.fromJson(Map<String, dynamic> json) => Candle(
        (json['open'] as num).toDouble(),
        (json['high'] as num).toDouble(),
        (json['low'] as num).toDouble(),
        (json['close'] as num).toDouble(),
        (json['volume'] as num).toDouble(),
      );

  factory Candle.fromBinanceRow(List<dynamic> row) => Candle(
        double.parse(row[1].toString()),
        double.parse(row[2].toString()),
        double.parse(row[3].toString()),
        double.parse(row[4].toString()),
        double.parse(row[5].toString()),
      );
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
  final output = List<double?>.filled(period - 1, null);
  final multiplier = 2.0 / (period + 1.0);
  var current = values.take(period).reduce((a, b) => a + b) / period;
  output.add(current);
  for (final value in values.skip(period)) {
    current = (value - current) * multiplier + current;
    output.add(current);
  }
  return output;
}

Map<String, dynamic> _calculateTechnical(List<Candle> candles) {
  final closes = candles.map((item) => item.close).toList();
  final volumes = candles.map((item) => item.volume).toList();
  final ema20 = _ema(closes, 20);
  final ema50 = _ema(closes, 50);
  final rsi14 = _rsi(closes, 14);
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
  final sampleCount = volumes.length < 20 ? volumes.length : 20;
  final averageVolume = sampleCount == 0
      ? 0.0
      : volumes.skip(volumes.length - sampleCount).reduce((a, b) => a + b) / sampleCount;

  return {
    'technical_trend': trend,
    'ema20': ema20,
    'ema50': ema50,
    'rsi14': rsi14,
    'volume_ratio': averageVolume > 0 ? volumes.last / averageVolume : null,
    'macd': {
      'line': latestMacd,
      'signal': signal,
      'histogram': latestMacd != null && signal != null ? latestMacd - signal : null,
    },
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

  Uri _uri(String path) => Uri.parse(_apiBase + path);

  Future<MarketTicker> _fetchDirectTicker(String symbol) async {
    final response = await http.get(Uri.parse(_binanceBase + '/ticker/24hr?symbol=' + symbol))
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Binance ticker returned HTTP ' + response.statusCode.toString());
    }
    return MarketTicker.fromBinanceJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<Candle>> _fetchDirectCandles() async {
    final uri = Uri.parse(
      _binanceBase + '/klines?symbol=' + _symbol + '&interval=' + _interval + '&limit=100',
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Binance candles returned HTTP ' + response.statusCode.toString());
    }
    final rows = jsonDecode(response.body) as List<dynamic>;
    return rows.map((row) => Candle.fromBinanceRow(row as List<dynamic>)).toList();
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _refreshing = true);
    try {
      List<MarketTicker> markets;
      List<Candle> candles;
      Map<String, dynamic>? technical;

      if (_useDirectBinance) {
        markets = await Future.wait(
          ['BTCUSDT', 'ETHUSDT'].map(_fetchDirectTicker),
        );
        candles = await _fetchDirectCandles();
        technical = _calculateTechnical(candles);
      } else {
        final response = await http.get(_uri('/api/v1/market/overview'))
            .timeout(const Duration(seconds: 15));
        if (response.statusCode != 200) {
          throw Exception('Market API returned HTTP ' + response.statusCode.toString());
        }
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        markets = (decoded['markets'] as List<dynamic>)
            .map((item) => MarketTicker.fromJson(item as Map<String, dynamic>))
            .toList();

        final candleResponse = await http.get(_uri(
          '/api/v1/market/klines?symbol=$_symbol&interval=$_interval&limit=100',
        )).timeout(const Duration(seconds: 15));
        if (candleResponse.statusCode != 200) {
          throw Exception('Candle API returned HTTP ' + candleResponse.statusCode.toString());
        }
        final candleJson = jsonDecode(candleResponse.body) as Map<String, dynamic>;
        candles = (candleJson['candles'] as List<dynamic>)
            .map((item) => Candle.fromJson(item as Map<String, dynamic>))
            .toList();

        try {
          final result = await http.get(_uri(
            '/api/v1/analysis/technical?symbol=$_symbol&interval=$_interval',
          )).timeout(const Duration(seconds: 15));
          if (result.statusCode == 200) {
            technical = jsonDecode(result.body) as Map<String, dynamic>;
          }
        } catch (_) {
          technical = null;
        }
      }

      if (!mounted) return;
      setState(() {
        _markets = markets;
        _candles = candles;
        _technical = technical;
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
                        _sectionTitle('Market overview', 'Public market data · refresh every 60 seconds'),
                        const SizedBox(height: 12),
                        _marketGrid(wide),
                        const SizedBox(height: 24),
                        _sectionTitle('Live candlestick chart', _symbol + ' · ' + _interval),
                        const SizedBox(height: 12),
                        _chartCard(),
                        const SizedBox(height: 24),
                        _sectionTitle('Technical indicators', 'Recent market conditions, not a future-price guarantee'),
                        const SizedBox(height: 12),
                        _indicatorCard(wide),
                        const SizedBox(height: 24),
                        _sectionTitle('AI prediction desk', 'Forecasts are locked until model validation'),
                        const SizedBox(height: 12),
                        _predictionCard(),
                        const SizedBox(height: 24),
                        _sectionTitle('News intelligence', 'News provider setup is a later milestone'),
                        const SizedBox(height: 12),
                        _emptyCard('News feed and push alerts will be enabled after a licensed news provider is configured.'),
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
          Expanded(
            child: Text(
              hasError ? _error! : 'Market data connection active · automatic refresh enabled',
              style: const TextStyle(fontSize: 12),
            ),
          ),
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
    if (_markets.isEmpty) return _emptyCard('No market data available. Check the API connection.');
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
              children: ['1m', '5m', '15m', '1h', '4h', '1d'].map((value) {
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _panelDecoration(),
      child: Wrap(
        spacing: wide ? 34 : 18,
        runSpacing: 16,
        children: [
          _indicator('Technical trend', data['technical_trend']?.toString() ?? '—'),
          _indicator('RSI 14', _format(data['rsi14'])),
          _indicator('EMA 20', _format(data['ema20'])),
          _indicator('EMA 50', _format(data['ema50'])),
          _indicator('MACD histogram', _format(macdData['histogram'])),
          _indicator('Volume ratio', _format(data['volume_ratio'])),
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

  Widget _predictionCard() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: const Color(0xFF242B3A),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF515B70)),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.lock_outline_rounded, color: Color(0xFFFFC56E), size: 25),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Predictions not enabled yet', style: TextStyle(fontWeight: FontWeight.w700)),
                  SizedBox(height: 6),
                  Text(
                    'Up/down probability and expected percentage movement will appear only after the forecasting model passes historical and out-of-sample validation. No made-up signals are shown.',
                    style: TextStyle(color: Color(0xFFB5C0D1), fontSize: 12, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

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
), '');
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

  factory MarketTicker.fromJson(Map<String, dynamic> json) => MarketTicker(
        symbol: json['symbol'] as String,
        lastPrice: (json['last_price'] as num).toDouble(),
        change24hPct: (json['change_24h_pct'] as num).toDouble(),
        high24h: (json['high_24h'] as num).toDouble(),
        low24h: (json['low_24h'] as num).toDouble(),
      );

  String get name => symbol == 'BTCUSDT' ? 'Bitcoin' : 'Ethereum';
  String get shortSymbol => symbol.replaceAll('USDT', '');
}

class Candle {
  const Candle(this.open, this.high, this.low, this.close);
  final double open;
  final double high;
  final double low;
  final double close;

  factory Candle.fromJson(Map<String, dynamic> json) => Candle(
        (json['open'] as num).toDouble(),
        (json['high'] as num).toDouble(),
        (json['low'] as num).toDouble(),
        (json['close'] as num).toDouble(),
      );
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

  Uri _uri(String path) => Uri.parse(_apiBase + path);

  Future<void> _refresh() async {
    if (_apiBase.isEmpty) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'API address is not configured for this Android build.';
      });
      return;
    }
    if (mounted) setState(() => _refreshing = true);
    try {
      final response = await http.get(_uri('/api/v1/market/overview'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw Exception('Market API returned HTTP ' + response.statusCode.toString());
      }
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final markets = (decoded['markets'] as List<dynamic>)
          .map((item) => MarketTicker.fromJson(item as Map<String, dynamic>))
          .toList();

      final candleResponse = await http.get(_uri(
        '/api/v1/market/klines?symbol=$_symbol&interval=$_interval&limit=100',
      )).timeout(const Duration(seconds: 15));
      if (candleResponse.statusCode != 200) {
        throw Exception('Candle API returned HTTP ' + candleResponse.statusCode.toString());
      }
      final candleJson = jsonDecode(candleResponse.body) as Map<String, dynamic>;
      final candles = (candleJson['candles'] as List<dynamic>)
          .map((item) => Candle.fromJson(item as Map<String, dynamic>))
          .toList();

      Map<String, dynamic>? technical;
      try {
        final result = await http.get(_uri(
          '/api/v1/analysis/technical?symbol=$_symbol&interval=$_interval',
        )).timeout(const Duration(seconds: 15));
        if (result.statusCode == 200) {
          technical = jsonDecode(result.body) as Map<String, dynamic>;
        }
      } catch (_) {
        technical = null;
      }

      if (!mounted) return;
      setState(() {
        _markets = markets;
        _candles = candles;
        _technical = technical;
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
                        _sectionTitle('Market overview', 'Public market data · refresh every 60 seconds'),
                        const SizedBox(height: 12),
                        _marketGrid(wide),
                        const SizedBox(height: 24),
                        _sectionTitle('Live candlestick chart', _symbol + ' · ' + _interval),
                        const SizedBox(height: 12),
                        _chartCard(),
                        const SizedBox(height: 24),
                        _sectionTitle('Technical indicators', 'Recent market conditions, not a future-price guarantee'),
                        const SizedBox(height: 12),
                        _indicatorCard(wide),
                        const SizedBox(height: 24),
                        _sectionTitle('AI prediction desk', 'Forecasts are locked until model validation'),
                        const SizedBox(height: 12),
                        _predictionCard(),
                        const SizedBox(height: 24),
                        _sectionTitle('News intelligence', 'News provider setup is a later milestone'),
                        const SizedBox(height: 12),
                        _emptyCard('News feed and push alerts will be enabled after a licensed news provider is configured.'),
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
          Expanded(
            child: Text(
              hasError ? _error! : 'Market data connection active · automatic refresh enabled',
              style: const TextStyle(fontSize: 12),
            ),
          ),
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
    if (_markets.isEmpty) return _emptyCard('No market data available. Check the API connection.');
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
              children: ['1m', '5m', '15m', '1h', '4h', '1d'].map((value) {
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _panelDecoration(),
      child: Wrap(
        spacing: wide ? 34 : 18,
        runSpacing: 16,
        children: [
          _indicator('Technical trend', data['technical_trend']?.toString() ?? '—'),
          _indicator('RSI 14', _format(data['rsi14'])),
          _indicator('EMA 20', _format(data['ema20'])),
          _indicator('EMA 50', _format(data['ema50'])),
          _indicator('MACD histogram', _format(macdData['histogram'])),
          _indicator('Volume ratio', _format(data['volume_ratio'])),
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

  Widget _predictionCard() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: const Color(0xFF242B3A),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF515B70)),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.lock_outline_rounded, color: Color(0xFFFFC56E), size: 25),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Predictions not enabled yet', style: TextStyle(fontWeight: FontWeight.w700)),
                  SizedBox(height: 6),
                  Text(
                    'Up/down probability and expected percentage movement will appear only after the forecasting model passes historical and out-of-sample validation. No made-up signals are shown.',
                    style: TextStyle(color: Color(0xFFB5C0D1), fontSize: 12, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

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
