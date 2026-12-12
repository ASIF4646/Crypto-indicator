import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_sync_page.dart';
import 'global_markets_page.dart';
import 'history_page.dart';
import 'news_page.dart';
import 'services/crypto_asset.dart';
import 'services/forecast_engine.dart';
import 'services/history_sync_service.dart';
import 'services/history_vault.dart';
import 'services/notification_service.dart';
import 'services/secure_auth_storage.dart';

const String _binanceBase = 'https://data-api.binance.vision/api/v3';
const String _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const String _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_supabaseUrl.isNotEmpty && _supabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(
      url: _supabaseUrl,
      anonKey: _supabaseAnonKey,
      authOptions: FlutterAuthClientOptions(localStorage: SecureAuthStorage()),
    );
  }
  await MarketNotificationService.instance.initialize();
  runApp(MarketPilotApp(
    supabaseClient: _supabaseUrl.isNotEmpty && _supabaseAnonKey.isNotEmpty
        ? Supabase.instance.client
        : null,
  ));
}

class MarketPilotApp extends StatelessWidget {
  const MarketPilotApp({super.key, this.supabaseClient});

  final SupabaseClient? supabaseClient;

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
      home: DashboardPage(supabaseClient: supabaseClient),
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

  String get shortSymbol => symbol.endsWith('USDT')
      ? symbol.substring(0, symbol.length - 4)
      : symbol;
  String get name => CryptoAsset.nameForBaseAsset(shortSymbol);
}

class Candle {
  const Candle(this.open, this.high, this.low, this.close, this.volume);

  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  factory Candle.fromBackend(Map<String, dynamic> json) => Candle(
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

Map<String, dynamic> _calculateTechnical(List<Candle> candles) {
  final closes = candles.map((item) => item.close).toList();
  final volumes = candles.map((item) => item.volume).toList();
  final ema20 = _ema(closes, 20);
  final ema50 = _ema(closes, 50);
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
    'rsi14': _rsi(closes, 14),
    'volume_ratio': averageVolume > 0 ? volumes.last / averageVolume : null,
    'macd': {
      'line': latestMacd,
      'signal': signal,
      'histogram': latestMacd != null && signal != null ? latestMacd - signal : null,
    },
  };
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, this.supabaseClient});

  final SupabaseClient? supabaseClient;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  List<MarketTicker> _markets = [];
  List<Candle> _candles = [];
  List<CryptoAsset> _availableCoins = [];
  bool _coinListLoading = false;
  bool _coinListLoaded = false;
  String? _coinListError;
  bool _refreshQueued = false;
  bool _forecastQueued = false;
  Map<String, dynamic>? _technical;
  String _symbol = 'BTCUSDT';
  String _interval = '1m';
  String? _error;
  bool _loading = true;
  bool _refreshing = false;
  DateTime? _lastUpdated;
  Timer? _timer;
  final Map<String, ForecastResult> _forecasts = {};
  bool _forecastLoading = false;
  String? _forecastError;
  late final HistoryVault _historyVault;
  late EncryptedHistoryStore _historyStore;
  SecretKey? _localHistoryKey;
  String? _deviceId;
  bool _historyReady = false;
  String? _historyError;

  @override
  void initState() {
    super.initState();
    _historyVault = HistoryVault(supabase: widget.supabaseClient);
    unawaited(_reloadHistoryForCurrentAccount());
    _refresh();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  CryptoAsset? get _selectedAsset {
    for (final asset in _availableCoins) {
      if (asset.symbol == _symbol) return asset;
    }
    return null;
  }

  Future<void> _loadAvailableCoins() async {
    if (_coinListLoaded || _coinListLoading) return;
    if (mounted) setState(() => _coinListLoading = true);
    try {
      final response = await http.get(
        Uri.parse(_binanceBase + '/exchangeInfo?showPermissionSets=false'),
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw Exception('Binance symbol catalogue returned HTTP ' + response.statusCode.toString());
      }
      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final assets = CryptoAsset.fromExchangeInfo(payload);
      if (assets.isEmpty) {
        throw Exception('Binance did not return any tradable USDT spot pairs.');
      }
      if (!mounted) return;
      setState(() {
        _availableCoins = assets;
        _coinListLoaded = true;
        _coinListError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _availableCoins = CryptoAsset.fallbackAssets();
        _coinListLoaded = true;
        _coinListError = error.toString();
      });
    } finally {
      if (mounted) setState(() => _coinListLoading = false);
    }
  }

  Future<MarketTicker> _fetchDirectTicker(String symbol) async {
    final response = await http.get(
      Uri.parse(_binanceBase + '/ticker/24hr?symbol=' + Uri.encodeQueryComponent(symbol)),
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Binance ticker returned HTTP ' + response.statusCode.toString());
    }
    return MarketTicker.fromBinance(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<Candle>> _fetchDirectCandles({
    String? symbol,
    String? interval,
    int limit = 100,
  }) async {
    final uri = Uri.parse(
      _binanceBase + '/klines?symbol=' + (symbol ?? _symbol) +
      '&interval=' + (interval ?? _interval) + '&limit=' + limit.toString(),
    );
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Binance candles returned HTTP ' + response.statusCode.toString());
    }
    final rows = jsonDecode(response.body) as List<dynamic>;
    return rows.map((row) => Candle.fromBinanceRow(row as List<dynamic>)).toList();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    if (mounted) setState(() => _refreshing = true);
    String? requestedSymbol;
    try {
      await _loadAvailableCoins();
      if (_availableCoins.isEmpty) {
        throw StateError('No searchable Binance spot markets are available.');
      }
      if (!_availableCoins.any((asset) => asset.symbol == _symbol)) {
        final preferred = _availableCoins.where((asset) => asset.symbol == 'BTCUSDT');
        final nextSymbol = preferred.isNotEmpty ? preferred.first.symbol : _availableCoins.first.symbol;
        if (mounted) setState(() => _symbol = nextSymbol);
      }
      requestedSymbol = _symbol;
      final ticker = await _fetchDirectTicker(requestedSymbol);
      final candles = await _fetchDirectCandles(symbol: requestedSymbol, limit: 100);
      final technical = _calculateTechnical(candles);

      if (!mounted) return;
      if (requestedSymbol != _symbol) {
        _refreshQueued = true;
        return;
      }
      setState(() {
        _markets = [ticker];
        _candles = candles;
        _technical = technical;
        _lastUpdated = DateTime.now();
        _error = null;
        _loading = false;
      });
      unawaited(_refreshForecasts());
    } catch (error) {
      if (!mounted) return;
      if (requestedSymbol == null || requestedSymbol == _symbol) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
      if (mounted && _refreshQueued) {
        _refreshQueued = false;
        unawaited(_refresh());
      }
    }
  }

  Future<List<ForecastCandle>> _fetchForecastCandles(
    String symbol,
    String interval,
  ) async {
    final candles = await _fetchDirectCandles(
      symbol: symbol,
      interval: interval,
      limit: 1000,
    );
    return candles.map((item) => ForecastCandle(
      open: item.open,
      high: item.high,
      low: item.low,
      close: item.close,
      volume: item.volume,
    )).toList();
  }

  Future<void> _refreshForecasts() async {
    if (_forecastLoading) {
      _forecastQueued = true;
      return;
    }
    final selectedSymbol = _symbol;
    if (mounted) setState(() {
      _forecastLoading = true;
      _forecastError = null;
    });
    try {
      final histories = await Future.wait([
        _fetchForecastCandles(selectedSymbol, '1m'),
        _fetchForecastCandles(selectedSymbol, '5m'),
        _fetchForecastCandles(selectedSymbol, '1h'),
      ]);
      final payload = <String, dynamic>{
        'candles': <String, dynamic>{
          '1m': histories[0].map(_forecastCandleJson).toList(),
          '5m': histories[1].map(_forecastCandleJson).toList(),
          '1h': histories[2].map(_forecastCandleJson).toList(),
        },
      };
      final raw = await compute(_computeForecasts, payload);
      final results = raw.map((key, value) => MapEntry(
        key,
        ForecastResult.fromJson(Map<String, dynamic>.from(value as Map)),
      ));
      if (!mounted || selectedSymbol != _symbol) return;
      setState(() {
        _forecasts
          ..clear()
          ..addAll(results);
      });
      await _saveForecastSnapshot(selectedSymbol, results);
    } catch (error) {
      if (mounted && selectedSymbol == _symbol) {
        setState(() => _forecastError = error.toString());
      }
    } finally {
      if (mounted) setState(() => _forecastLoading = false);
      if (mounted && _forecastQueued) {
        _forecastQueued = false;
        unawaited(_refreshForecasts());
      }
    }
  }

  Map<String, dynamic> _forecastCandleJson(ForecastCandle item) => {
    'open': item.open,
    'high': item.high,
    'low': item.low,
    'close': item.close,
    'volume': item.volume,
  };

  Future<void> _reloadHistoryForCurrentAccount() async {
    final scope = widget.supabaseClient?.auth.currentUser?.id ?? 'guest';
    try {
      final key = await _historyVault.loadOrCreateLocalKey(scopeId: scope);
      final deviceId = await _historyVault.loadOrCreateDeviceId();
      final store = EncryptedHistoryStore(_historyVault, scopeId: scope);
      await store.readAll(key);
      if (!mounted) return;
      setState(() {
        _historyStore = store;
        _localHistoryKey = key;
        _deviceId = deviceId;
        _historyReady = true;
        _historyError = null;
      });
      final accountKey = await _historyVault.loadSavedAccountKey();
      if (accountKey != null && widget.supabaseClient?.auth.currentUser != null) {
        final sync = PrivateHistorySyncService(
          client: widget.supabaseClient!,
          vault: _historyVault,
          localStore: store,
        );
        await sync.sync(
          localKey: key,
          accountVaultKey: accountKey,
          deviceId: deviceId,
        );
      }
    } catch (error) {
      if (mounted) setState(() => _historyError = error.toString());
    }
  }

  Future<void> _saveForecastSnapshot(
    String symbol,
    Map<String, ForecastResult> results,
  ) async {
    final localKey = _localHistoryKey;
    final deviceId = _deviceId;
    if (!_historyReady || localKey == null || deviceId == null) return;
    final record = <String, dynamic>{
      'id': _historyStore.createRecordId(),
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'symbol': symbol,
      'forecasts': results.map((key, value) => MapEntry(key, value.toJson())),
    };
    try {
      await _historyStore.append(record, localKey);
      final client = widget.supabaseClient;
      if (client?.auth.currentUser != null) {
        final accountKey = await _historyVault.loadSavedAccountKey();
        if (accountKey != null) {
          final sync = PrivateHistorySyncService(
            client: client!,
            vault: _historyVault,
            localStore: _historyStore,
          );
          await sync.uploadRecord(
            record: record,
            accountVaultKey: accountKey,
            deviceId: deviceId,
          );
        }
      }
    } catch (_) {
      // Keep the local snapshot. Cloud sync can be retried from Account & Sync.
    }
  }

  void _openHistory() {
    final key = _localHistoryKey;
    if (key == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_historyError ?? 'Local history is initializing.')),
      );
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HistoryPage(store: _historyStore, localKey: key),
    ));
  }

  void _openGlobalMarkets() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => GlobalMarketsPage(client: widget.supabaseClient),
    ));
  }

  void _openNews() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => NewsPage(client: widget.supabaseClient),
    ));
  }

  void _openAccountSync() {
    final key = _localHistoryKey;
    final deviceId = _deviceId;
    if (key == null || deviceId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_historyError ?? 'Secure storage is initializing.')),
      );
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AccountSyncPage(
        client: widget.supabaseClient,
        vault: _historyVault,
        deviceId: deviceId,
        onAccountChanged: _reloadHistoryForCurrentAccount,
      ),
    ));
  }

  void _selectMarket(String symbol) {
    if (_symbol == symbol || !_availableCoins.any((asset) => asset.symbol == symbol)) return;
    setState(() {
      _symbol = symbol;
      _markets = [];
      _candles = [];
      _technical = null;
      _forecasts.clear();
      _forecastError = null;
      _error = null;
      _loading = true;
    });
    if (_refreshing) {
      _refreshQueued = true;
    } else {
      unawaited(_refresh());
    }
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
                        const SizedBox(height: 18),
                        _coinSelector(),
                        const SizedBox(height: 22),
                        _sectionTitle('Market overview', 'Selected USDT spot pair · refreshes every 60 seconds'),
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
                        _sectionTitle('AI prediction desk', 'On-device research forecasts for ' + _symbol + ' · 1-minute market refresh'),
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
          PopupMenuButton<String>(
            tooltip: 'More features',
            onSelected: (value) {
              if (value == 'stocks') _openGlobalMarkets();
              if (value == 'news') _openNews();
              if (value == 'history') _openHistory();
              if (value == 'account') _openAccountSync();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'stocks', child: ListTile(leading: Icon(Icons.public), title: Text('Global markets'))),
              PopupMenuItem(value: 'news', child: ListTile(leading: Icon(Icons.newspaper), title: Text('Market news'))),
              PopupMenuItem(value: 'history', child: ListTile(leading: Icon(Icons.history), title: Text('Private history'))),
              PopupMenuItem(value: 'account', child: ListTile(leading: Icon(Icons.account_circle_outlined), title: Text('Account & sync'))),
            ],
          ),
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
        : 'Connected directly to Binance public data · analysis runs on this device';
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

  Widget _coinSelector() {
    final selected = _selectedAsset;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Search or select coin', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (_coinListLoading)
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              if (!_coinListLoading && _availableCoins.isNotEmpty)
                Text(
                  _availableCoins.length.toString() + ' pairs',
                  style: const TextStyle(color: Color(0xFF91A0B8), fontSize: 11),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Autocomplete<CryptoAsset>(
            key: ValueKey<String>(_symbol),
            initialValue: TextEditingValue(text: selected?.displayLabel ?? _symbol),
            displayStringForOption: (asset) => asset.displayLabel,
            optionsBuilder: (value) {
              final query = value.text.trim();
              if (query.isEmpty) return _availableCoins.take(16);
              return CryptoAsset.search(_availableCoins, query, limit: 40);
            },
            onSelected: (asset) => _selectMarket(asset.symbol),
            fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
              return TextField(
                controller: controller,
                focusNode: focusNode,
                textInputAction: TextInputAction.search,
                onTap: () {
                  controller.selection = TextSelection(
                    baseOffset: 0,
                    extentOffset: controller.text.length,
                  );
                },
                decoration: InputDecoration(
                  hintText: 'Search Bitcoin, Ethereum, SOL, Ripple…',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      controller.clear();
                      focusNode.requestFocus();
                    },
                    icon: const Icon(Icons.close),
                  ),
                  filled: true,
                  fillColor: const Color(0xFF0E1728),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF31425E)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF31425E)),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                ),
                onSubmitted: (_) => onFieldSubmitted(),
              );
            },
            optionsViewBuilder: (context, onSelected, options) {
              final items = options.toList();
              return Align(
                alignment: Alignment.topLeft,
                child: Material(
                  color: const Color(0xFF18243A),
                  elevation: 10,
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320, maxWidth: 520),
                    child: items.isEmpty
                        ? const ListTile(
                            title: Text('No matching USDT spot pair'),
                            subtitle: Text('Try a ticker such as SOL, XRP or ADA.'),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            shrinkWrap: true,
                            itemCount: items.length,
                            separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFF263650)),
                            itemBuilder: (context, index) {
                              final asset = items[index];
                              return ListTile(
                                dense: true,
                                leading: const Icon(Icons.currency_bitcoin, color: Color(0xFF8DB5FF)),
                                title: Text(asset.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Text(asset.symbol, style: const TextStyle(color: Color(0xFF91A0B8), fontSize: 11)),
                                trailing: asset.symbol == _symbol
                                    ? const Icon(Icons.check_circle, color: Color(0xFF43D6A0))
                                    : const Icon(Icons.north_west, size: 15, color: Color(0xFF91A0B8)),
                                onTap: () => onSelected(asset),
                              );
                            },
                          ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.check_circle, size: 14, color: Color(0xFF43D6A0)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Selected: ' + (selected?.displayLabel ?? _symbol),
                  style: const TextStyle(color: Color(0xFF9BAAC3), fontSize: 11),
                ),
              ),
            ],
          ),
          if (_coinListError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Live coin list unavailable; showing fallback pairs. ' + _coinListError!,
                style: const TextStyle(color: Color(0xFFFFC56E), fontSize: 10),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }

  Widget _marketGrid(bool wide) {
    if (_loading && _markets.isEmpty) {
      return const Center(child: Padding(
        padding: EdgeInsets.all(24),
        child: CircularProgressIndicator(),
      ));
    }
    if (_markets.isEmpty) return _emptyCard('No market data available. Check the internet connection.');
    return GridView.count(
      crossAxisCount: 1,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: wide ? 6.8 : 2.9,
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
                if (selected) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1B3158),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text('SELECTED', style: TextStyle(color: Color(0xFF8DB5FF), fontSize: 9, fontWeight: FontWeight.w800)),
                  ),
                ],
                const Spacer(),
                Text(changeText, style: TextStyle(color: accent, fontWeight: FontWeight.w700)),
              ],
            ),
            Text('\$' + _formatPrice(market.lastPrice),
                style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
            Text(
              '24h range: \$' + _formatPrice(market.low24h) + ' – \$' + _formatPrice(market.high24h),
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

  Widget _predictionCard() {
    if (_forecastLoading && _forecasts.isEmpty) {
      return _emptyCard('Downloading historical candles and calculating on-device forecasts…');
    }
    if (_forecastError != null && _forecasts.isEmpty) {
      return _emptyCard('Forecast data unavailable: ' + _forecastError!);
    }
    if (_forecasts.isEmpty) {
      return _emptyCard('Forecasts are preparing. A reliable signal will only appear after out-of-sample testing.');
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Forecast horizons', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (_forecastLoading)
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              IconButton(
                tooltip: 'Recalculate forecasts',
                onPressed: _forecastLoading ? null : _refreshForecasts,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const Text(
            'A research candidate needs at least 10 non-overlapping test windows, at least 5% Brier improvement over a training-only baseline, and a positive 95% paired-loss confidence bound. Otherwise no signal is shown.',
            style: TextStyle(color: Color(0xFF91A0B8), fontSize: 11, height: 1.4),
          ),
          const SizedBox(height: 10),
          for (final horizon in ForecastHorizon.all)
            if (_forecasts[horizon.label] != null)
              _forecastTile(_forecasts[horizon.label]!),
        ],
      ),
    );
  }

  Widget _forecastTile(ForecastResult result) {
    final title = result.horizon.label;
    if (result.status == ForecastStatus.insufficientHistory) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(
          'Insufficient historical samples · train ' +
          result.trainingSamples.toString() +
          ' · validation ' + result.validationSamples.toString() +
          ' · test ' + result.testSamples.toString() +
          ' · independent windows ' + result.independentTestBlocks.toString() + '/10',
        ),
        trailing: const Icon(Icons.hourglass_empty, color: Color(0xFFFFC56E)),
      );
    }
    if (!result.canDisplaySignal) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(
          (result.independentTestBlocks < 10
              ? 'No reliable signal · independent windows ' + result.independentTestBlocks.toString() + '/10'
              : 'No reliable signal · strict validation threshold not met') +
          ' · test Brier ' + _format(result.brierScore) +
          ' vs baseline ' + _format(result.baselineBrierScore),
        ),
        trailing: const Icon(Icons.warning_amber_rounded, color: Color(0xFFFFC56E)),
      );
    }
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(title + ' · research candidate'),
      subtitle: Text(
        'UP ' + _percent(result.upProbability) +
        '  |  DOWN ' + _percent(result.downProbability) +
        '\nExpected move ' + _signedPercent(result.expectedMovePct) +
        '  |  Historical up avg +' + _format(result.expectedUpsidePct) +
        '%  |  down avg -' + _format(result.expectedDownsidePct) +
        '%\nTest accuracy ' + _percent(result.testAccuracy) +
        '  |  Brier ' + _format(result.brierScore) +
        '  |  Independent windows ' + result.independentTestBlocks.toString() +
        '  |  Baseline improvement ' + _percent(result.reliabilityImprovementPct == null
            ? null
            : result.reliabilityImprovementPct! / 100.0),
      ),
      trailing: const Icon(Icons.trending_up, color: Color(0xFF43D6A0)),
    );
  }

  String _formatPrice(double value) {
    final absolute = value.abs();
    final decimals = absolute >= 1000
        ? 2
        : absolute >= 1
            ? 3
            : absolute >= 0.01
                ? 5
                : absolute >= 0.0001
                    ? 7
                    : 9;
    return value.toStringAsFixed(decimals);
  }

  String _percent(double? value) =>
      value == null ? '—' : (value * 100).toStringAsFixed(1) + '%';

  String _signedPercent(double? value) {
    if (value == null) return '—';
    return (value > 0 ? '+' : '') + value.toStringAsFixed(2) + '%';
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

Map<String, dynamic> _computeForecasts(Map<String, dynamic> payload) {
  final rawCandles = Map<String, dynamic>.from(payload['candles'] as Map);
  final candlesByInterval = <String, List<ForecastCandle>>{};
  for (final entry in rawCandles.entries) {
    final rows = entry.value as List<dynamic>;
    candlesByInterval[entry.key] = rows.map((item) {
      final row = Map<String, dynamic>.from(item as Map);
      return ForecastCandle(
        open: (row['open'] as num).toDouble(),
        high: (row['high'] as num).toDouble(),
        low: (row['low'] as num).toDouble(),
        close: (row['close'] as num).toDouble(),
        volume: (row['volume'] as num).toDouble(),
      );
    }).toList();
  }
  const engine = OnDeviceForecastEngine();
  return {
    for (final horizon in ForecastHorizon.all)
      horizon.label: engine.forecast(
        candles: candlesByInterval[horizon.interval] ?? const <ForecastCandle>[],
        horizon: horizon,
      ).toJson(),
  };
}
 + _formatPrice(market.lastPrice),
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

  Widget _predictionCard() {
    if (_forecastLoading && _forecasts.isEmpty) {
      return _emptyCard('Downloading historical candles and calculating on-device forecasts…');
    }
    if (_forecastError != null && _forecasts.isEmpty) {
      return _emptyCard('Forecast data unavailable: ' + _forecastError!);
    }
    if (_forecasts.isEmpty) {
      return _emptyCard('Forecasts are preparing. A reliable signal will only appear after out-of-sample testing.');
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Forecast horizons', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (_forecastLoading)
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              IconButton(
                tooltip: 'Recalculate forecasts',
                onPressed: _forecastLoading ? null : _refreshForecasts,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const Text(
            'A research candidate needs at least 10 non-overlapping test windows, at least 5% Brier improvement over a training-only baseline, and a positive 95% paired-loss confidence bound. Otherwise no signal is shown.',
            style: TextStyle(color: Color(0xFF91A0B8), fontSize: 11, height: 1.4),
          ),
          const SizedBox(height: 10),
          for (final horizon in ForecastHorizon.all)
            if (_forecasts[horizon.label] != null)
              _forecastTile(_forecasts[horizon.label]!),
        ],
      ),
    );
  }

  Widget _forecastTile(ForecastResult result) {
    final title = result.horizon.label;
    if (result.status == ForecastStatus.insufficientHistory) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(
          'Insufficient historical samples · train ' +
          result.trainingSamples.toString() +
          ' · validation ' + result.validationSamples.toString() +
          ' · test ' + result.testSamples.toString() +
          ' · independent windows ' + result.independentTestBlocks.toString() + '/10',
        ),
        trailing: const Icon(Icons.hourglass_empty, color: Color(0xFFFFC56E)),
      );
    }
    if (!result.canDisplaySignal) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(
          (result.independentTestBlocks < 10
              ? 'No reliable signal · independent windows ' + result.independentTestBlocks.toString() + '/10'
              : 'No reliable signal · strict validation threshold not met') +
          ' · test Brier ' + _format(result.brierScore) +
          ' vs baseline ' + _format(result.baselineBrierScore),
        ),
        trailing: const Icon(Icons.warning_amber_rounded, color: Color(0xFFFFC56E)),
      );
    }
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(title + ' · research candidate'),
      subtitle: Text(
        'UP ' + _percent(result.upProbability) +
        '  |  DOWN ' + _percent(result.downProbability) +
        '\nExpected move ' + _signedPercent(result.expectedMovePct) +
        '  |  Historical up avg +' + _format(result.expectedUpsidePct) +
        '%  |  down avg -' + _format(result.expectedDownsidePct) +
        '%\nTest accuracy ' + _percent(result.testAccuracy) +
        '  |  Brier ' + _format(result.brierScore) +
        '  |  Independent windows ' + result.independentTestBlocks.toString() +
        '  |  Baseline improvement ' + _percent(result.reliabilityImprovementPct == null
            ? null
            : result.reliabilityImprovementPct! / 100.0),
      ),
      trailing: const Icon(Icons.trending_up, color: Color(0xFF43D6A0)),
    );
  }

  String _percent(double? value) =>
      value == null ? '—' : (value * 100).toStringAsFixed(1) + '%';

  String _signedPercent(double? value) {
    if (value == null) return '—';
    return (value > 0 ? '+' : '') + value.toStringAsFixed(2) + '%';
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

Map<String, dynamic> _computeForecasts(Map<String, dynamic> payload) {
  final rawCandles = Map<String, dynamic>.from(payload['candles'] as Map);
  final candlesByInterval = <String, List<ForecastCandle>>{};
  for (final entry in rawCandles.entries) {
    final rows = entry.value as List<dynamic>;
    candlesByInterval[entry.key] = rows.map((item) {
      final row = Map<String, dynamic>.from(item as Map);
      return ForecastCandle(
        open: (row['open'] as num).toDouble(),
        high: (row['high'] as num).toDouble(),
        low: (row['low'] as num).toDouble(),
        close: (row['close'] as num).toDouble(),
        volume: (row['volume'] as num).toDouble(),
      );
    }).toList();
  }
  const engine = OnDeviceForecastEngine();
  return {
    for (final horizon in ForecastHorizon.all)
      horizon.label: engine.forecast(
        candles: candlesByInterval[horizon.interval] ?? const <ForecastCandle>[],
        horizon: horizon,
      ).toJson(),
  };
}
 + _formatPrice(market.low24h) + ' – \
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

  Widget _predictionCard() {
    if (_forecastLoading && _forecasts.isEmpty) {
      return _emptyCard('Downloading historical candles and calculating on-device forecasts…');
    }
    if (_forecastError != null && _forecasts.isEmpty) {
      return _emptyCard('Forecast data unavailable: ' + _forecastError!);
    }
    if (_forecasts.isEmpty) {
      return _emptyCard('Forecasts are preparing. A reliable signal will only appear after out-of-sample testing.');
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Forecast horizons', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (_forecastLoading)
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              IconButton(
                tooltip: 'Recalculate forecasts',
                onPressed: _forecastLoading ? null : _refreshForecasts,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const Text(
            'A research candidate needs at least 10 non-overlapping test windows, at least 5% Brier improvement over a training-only baseline, and a positive 95% paired-loss confidence bound. Otherwise no signal is shown.',
            style: TextStyle(color: Color(0xFF91A0B8), fontSize: 11, height: 1.4),
          ),
          const SizedBox(height: 10),
          for (final horizon in ForecastHorizon.all)
            if (_forecasts[horizon.label] != null)
              _forecastTile(_forecasts[horizon.label]!),
        ],
      ),
    );
  }

  Widget _forecastTile(ForecastResult result) {
    final title = result.horizon.label;
    if (result.status == ForecastStatus.insufficientHistory) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(
          'Insufficient historical samples · train ' +
          result.trainingSamples.toString() +
          ' · validation ' + result.validationSamples.toString() +
          ' · test ' + result.testSamples.toString() +
          ' · independent windows ' + result.independentTestBlocks.toString() + '/10',
        ),
        trailing: const Icon(Icons.hourglass_empty, color: Color(0xFFFFC56E)),
      );
    }
    if (!result.canDisplaySignal) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(
          (result.independentTestBlocks < 10
              ? 'No reliable signal · independent windows ' + result.independentTestBlocks.toString() + '/10'
              : 'No reliable signal · strict validation threshold not met') +
          ' · test Brier ' + _format(result.brierScore) +
          ' vs baseline ' + _format(result.baselineBrierScore),
        ),
        trailing: const Icon(Icons.warning_amber_rounded, color: Color(0xFFFFC56E)),
      );
    }
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(title + ' · research candidate'),
      subtitle: Text(
        'UP ' + _percent(result.upProbability) +
        '  |  DOWN ' + _percent(result.downProbability) +
        '\nExpected move ' + _signedPercent(result.expectedMovePct) +
        '  |  Historical up avg +' + _format(result.expectedUpsidePct) +
        '%  |  down avg -' + _format(result.expectedDownsidePct) +
        '%\nTest accuracy ' + _percent(result.testAccuracy) +
        '  |  Brier ' + _format(result.brierScore) +
        '  |  Independent windows ' + result.independentTestBlocks.toString() +
        '  |  Baseline improvement ' + _percent(result.reliabilityImprovementPct == null
            ? null
            : result.reliabilityImprovementPct! / 100.0),
      ),
      trailing: const Icon(Icons.trending_up, color: Color(0xFF43D6A0)),
    );
  }

  String _percent(double? value) =>
      value == null ? '—' : (value * 100).toStringAsFixed(1) + '%';

  String _signedPercent(double? value) {
    if (value == null) return '—';
    return (value > 0 ? '+' : '') + value.toStringAsFixed(2) + '%';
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

Map<String, dynamic> _computeForecasts(Map<String, dynamic> payload) {
  final rawCandles = Map<String, dynamic>.from(payload['candles'] as Map);
  final candlesByInterval = <String, List<ForecastCandle>>{};
  for (final entry in rawCandles.entries) {
    final rows = entry.value as List<dynamic>;
    candlesByInterval[entry.key] = rows.map((item) {
      final row = Map<String, dynamic>.from(item as Map);
      return ForecastCandle(
        open: (row['open'] as num).toDouble(),
        high: (row['high'] as num).toDouble(),
        low: (row['low'] as num).toDouble(),
        close: (row['close'] as num).toDouble(),
        volume: (row['volume'] as num).toDouble(),
      );
    }).toList();
  }
  const engine = OnDeviceForecastEngine();
  return {
    for (final horizon in ForecastHorizon.all)
      horizon.label: engine.forecast(
        candles: candlesByInterval[horizon.interval] ?? const <ForecastCandle>[],
        horizon: horizon,
      ).toJson(),
  };
}
 + _formatPrice(market.lastPrice),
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

  Widget _predictionCard() {
    if (_forecastLoading && _forecasts.isEmpty) {
      return _emptyCard('Downloading historical candles and calculating on-device forecasts…');
    }
    if (_forecastError != null && _forecasts.isEmpty) {
      return _emptyCard('Forecast data unavailable: ' + _forecastError!);
    }
    if (_forecasts.isEmpty) {
      return _emptyCard('Forecasts are preparing. A reliable signal will only appear after out-of-sample testing.');
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Forecast horizons', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (_forecastLoading)
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              IconButton(
                tooltip: 'Recalculate forecasts',
                onPressed: _forecastLoading ? null : _refreshForecasts,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const Text(
            'A research candidate needs at least 10 non-overlapping test windows, at least 5% Brier improvement over a training-only baseline, and a positive 95% paired-loss confidence bound. Otherwise no signal is shown.',
            style: TextStyle(color: Color(0xFF91A0B8), fontSize: 11, height: 1.4),
          ),
          const SizedBox(height: 10),
          for (final horizon in ForecastHorizon.all)
            if (_forecasts[horizon.label] != null)
              _forecastTile(_forecasts[horizon.label]!),
        ],
      ),
    );
  }

  Widget _forecastTile(ForecastResult result) {
    final title = result.horizon.label;
    if (result.status == ForecastStatus.insufficientHistory) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(
          'Insufficient historical samples · train ' +
          result.trainingSamples.toString() +
          ' · validation ' + result.validationSamples.toString() +
          ' · test ' + result.testSamples.toString() +
          ' · independent windows ' + result.independentTestBlocks.toString() + '/10',
        ),
        trailing: const Icon(Icons.hourglass_empty, color: Color(0xFFFFC56E)),
      );
    }
    if (!result.canDisplaySignal) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(
          (result.independentTestBlocks < 10
              ? 'No reliable signal · independent windows ' + result.independentTestBlocks.toString() + '/10'
              : 'No reliable signal · strict validation threshold not met') +
          ' · test Brier ' + _format(result.brierScore) +
          ' vs baseline ' + _format(result.baselineBrierScore),
        ),
        trailing: const Icon(Icons.warning_amber_rounded, color: Color(0xFFFFC56E)),
      );
    }
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(title + ' · research candidate'),
      subtitle: Text(
        'UP ' + _percent(result.upProbability) +
        '  |  DOWN ' + _percent(result.downProbability) +
        '\nExpected move ' + _signedPercent(result.expectedMovePct) +
        '  |  Historical up avg +' + _format(result.expectedUpsidePct) +
        '%  |  down avg -' + _format(result.expectedDownsidePct) +
        '%\nTest accuracy ' + _percent(result.testAccuracy) +
        '  |  Brier ' + _format(result.brierScore) +
        '  |  Independent windows ' + result.independentTestBlocks.toString() +
        '  |  Baseline improvement ' + _percent(result.reliabilityImprovementPct == null
            ? null
            : result.reliabilityImprovementPct! / 100.0),
      ),
      trailing: const Icon(Icons.trending_up, color: Color(0xFF43D6A0)),
    );
  }

  String _percent(double? value) =>
      value == null ? '—' : (value * 100).toStringAsFixed(1) + '%';

  String _signedPercent(double? value) {
    if (value == null) return '—';
    return (value > 0 ? '+' : '') + value.toStringAsFixed(2) + '%';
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

Map<String, dynamic> _computeForecasts(Map<String, dynamic> payload) {
  final rawCandles = Map<String, dynamic>.from(payload['candles'] as Map);
  final candlesByInterval = <String, List<ForecastCandle>>{};
  for (final entry in rawCandles.entries) {
    final rows = entry.value as List<dynamic>;
    candlesByInterval[entry.key] = rows.map((item) {
      final row = Map<String, dynamic>.from(item as Map);
      return ForecastCandle(
        open: (row['open'] as num).toDouble(),
        high: (row['high'] as num).toDouble(),
        low: (row['low'] as num).toDouble(),
        close: (row['close'] as num).toDouble(),
        volume: (row['volume'] as num).toDouble(),
      );
    }).toList();
  }
  const engine = OnDeviceForecastEngine();
  return {
    for (final horizon in ForecastHorizon.all)
      horizon.label: engine.forecast(
        candles: candlesByInterval[horizon.interval] ?? const <ForecastCandle>[],
        horizon: horizon,
      ).toJson(),
  };
}
 + _formatPrice(market.high24h),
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

  Widget _predictionCard() {
    if (_forecastLoading && _forecasts.isEmpty) {
      return _emptyCard('Downloading historical candles and calculating on-device forecasts…');
    }
    if (_forecastError != null && _forecasts.isEmpty) {
      return _emptyCard('Forecast data unavailable: ' + _forecastError!);
    }
    if (_forecasts.isEmpty) {
      return _emptyCard('Forecasts are preparing. A reliable signal will only appear after out-of-sample testing.');
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Forecast horizons', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (_forecastLoading)
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              IconButton(
                tooltip: 'Recalculate forecasts',
                onPressed: _forecastLoading ? null : _refreshForecasts,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const Text(
            'A research candidate needs at least 10 non-overlapping test windows, at least 5% Brier improvement over a training-only baseline, and a positive 95% paired-loss confidence bound. Otherwise no signal is shown.',
            style: TextStyle(color: Color(0xFF91A0B8), fontSize: 11, height: 1.4),
          ),
          const SizedBox(height: 10),
          for (final horizon in ForecastHorizon.all)
            if (_forecasts[horizon.label] != null)
              _forecastTile(_forecasts[horizon.label]!),
        ],
      ),
    );
  }

  Widget _forecastTile(ForecastResult result) {
    final title = result.horizon.label;
    if (result.status == ForecastStatus.insufficientHistory) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(
          'Insufficient historical samples · train ' +
          result.trainingSamples.toString() +
          ' · validation ' + result.validationSamples.toString() +
          ' · test ' + result.testSamples.toString() +
          ' · independent windows ' + result.independentTestBlocks.toString() + '/10',
        ),
        trailing: const Icon(Icons.hourglass_empty, color: Color(0xFFFFC56E)),
      );
    }
    if (!result.canDisplaySignal) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(
          (result.independentTestBlocks < 10
              ? 'No reliable signal · independent windows ' + result.independentTestBlocks.toString() + '/10'
              : 'No reliable signal · strict validation threshold not met') +
          ' · test Brier ' + _format(result.brierScore) +
          ' vs baseline ' + _format(result.baselineBrierScore),
        ),
        trailing: const Icon(Icons.warning_amber_rounded, color: Color(0xFFFFC56E)),
      );
    }
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(title + ' · research candidate'),
      subtitle: Text(
        'UP ' + _percent(result.upProbability) +
        '  |  DOWN ' + _percent(result.downProbability) +
        '\nExpected move ' + _signedPercent(result.expectedMovePct) +
        '  |  Historical up avg +' + _format(result.expectedUpsidePct) +
        '%  |  down avg -' + _format(result.expectedDownsidePct) +
        '%\nTest accuracy ' + _percent(result.testAccuracy) +
        '  |  Brier ' + _format(result.brierScore) +
        '  |  Independent windows ' + result.independentTestBlocks.toString() +
        '  |  Baseline improvement ' + _percent(result.reliabilityImprovementPct == null
            ? null
            : result.reliabilityImprovementPct! / 100.0),
      ),
      trailing: const Icon(Icons.trending_up, color: Color(0xFF43D6A0)),
    );
  }

  String _percent(double? value) =>
      value == null ? '—' : (value * 100).toStringAsFixed(1) + '%';

  String _signedPercent(double? value) {
    if (value == null) return '—';
    return (value > 0 ? '+' : '') + value.toStringAsFixed(2) + '%';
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

Map<String, dynamic> _computeForecasts(Map<String, dynamic> payload) {
  final rawCandles = Map<String, dynamic>.from(payload['candles'] as Map);
  final candlesByInterval = <String, List<ForecastCandle>>{};
  for (final entry in rawCandles.entries) {
    final rows = entry.value as List<dynamic>;
    candlesByInterval[entry.key] = rows.map((item) {
      final row = Map<String, dynamic>.from(item as Map);
      return ForecastCandle(
        open: (row['open'] as num).toDouble(),
        high: (row['high'] as num).toDouble(),
        low: (row['low'] as num).toDouble(),
        close: (row['close'] as num).toDouble(),
        volume: (row['volume'] as num).toDouble(),
      );
    }).toList();
  }
  const engine = OnDeviceForecastEngine();
  return {
    for (final horizon in ForecastHorizon.all)
      horizon.label: engine.forecast(
        candles: candlesByInterval[horizon.interval] ?? const <ForecastCandle>[],
        horizon: horizon,
      ).toJson(),
  };
}
 + _formatPrice(market.lastPrice),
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

  Widget _predictionCard() {
    if (_forecastLoading && _forecasts.isEmpty) {
      return _emptyCard('Downloading historical candles and calculating on-device forecasts…');
    }
    if (_forecastError != null && _forecasts.isEmpty) {
      return _emptyCard('Forecast data unavailable: ' + _forecastError!);
    }
    if (_forecasts.isEmpty) {
      return _emptyCard('Forecasts are preparing. A reliable signal will only appear after out-of-sample testing.');
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Forecast horizons', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (_forecastLoading)
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              IconButton(
                tooltip: 'Recalculate forecasts',
                onPressed: _forecastLoading ? null : _refreshForecasts,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const Text(
            'A research candidate needs at least 10 non-overlapping test windows, at least 5% Brier improvement over a training-only baseline, and a positive 95% paired-loss confidence bound. Otherwise no signal is shown.',
            style: TextStyle(color: Color(0xFF91A0B8), fontSize: 11, height: 1.4),
          ),
          const SizedBox(height: 10),
          for (final horizon in ForecastHorizon.all)
            if (_forecasts[horizon.label] != null)
              _forecastTile(_forecasts[horizon.label]!),
        ],
      ),
    );
  }

  Widget _forecastTile(ForecastResult result) {
    final title = result.horizon.label;
    if (result.status == ForecastStatus.insufficientHistory) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(
          'Insufficient historical samples · train ' +
          result.trainingSamples.toString() +
          ' · validation ' + result.validationSamples.toString() +
          ' · test ' + result.testSamples.toString() +
          ' · independent windows ' + result.independentTestBlocks.toString() + '/10',
        ),
        trailing: const Icon(Icons.hourglass_empty, color: Color(0xFFFFC56E)),
      );
    }
    if (!result.canDisplaySignal) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text(
          (result.independentTestBlocks < 10
              ? 'No reliable signal · independent windows ' + result.independentTestBlocks.toString() + '/10'
              : 'No reliable signal · strict validation threshold not met') +
          ' · test Brier ' + _format(result.brierScore) +
          ' vs baseline ' + _format(result.baselineBrierScore),
        ),
        trailing: const Icon(Icons.warning_amber_rounded, color: Color(0xFFFFC56E)),
      );
    }
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(title + ' · research candidate'),
      subtitle: Text(
        'UP ' + _percent(result.upProbability) +
        '  |  DOWN ' + _percent(result.downProbability) +
        '\nExpected move ' + _signedPercent(result.expectedMovePct) +
        '  |  Historical up avg +' + _format(result.expectedUpsidePct) +
        '%  |  down avg -' + _format(result.expectedDownsidePct) +
        '%\nTest accuracy ' + _percent(result.testAccuracy) +
        '  |  Brier ' + _format(result.brierScore) +
        '  |  Independent windows ' + result.independentTestBlocks.toString() +
        '  |  Baseline improvement ' + _percent(result.reliabilityImprovementPct == null
            ? null
            : result.reliabilityImprovementPct! / 100.0),
      ),
      trailing: const Icon(Icons.trending_up, color: Color(0xFF43D6A0)),
    );
  }

  String _percent(double? value) =>
      value == null ? '—' : (value * 100).toStringAsFixed(1) + '%';

  String _signedPercent(double? value) {
    if (value == null) return '—';
    return (value > 0 ? '+' : '') + value.toStringAsFixed(2) + '%';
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

Map<String, dynamic> _computeForecasts(Map<String, dynamic> payload) {
  final rawCandles = Map<String, dynamic>.from(payload['candles'] as Map);
  final candlesByInterval = <String, List<ForecastCandle>>{};
  for (final entry in rawCandles.entries) {
    final rows = entry.value as List<dynamic>;
    candlesByInterval[entry.key] = rows.map((item) {
      final row = Map<String, dynamic>.from(item as Map);
      return ForecastCandle(
        open: (row['open'] as num).toDouble(),
        high: (row['high'] as num).toDouble(),
        low: (row['low'] as num).toDouble(),
        close: (row['close'] as num).toDouble(),
        volume: (row['volume'] as num).toDouble(),
      );
    }).toList();
  }
  const engine = OnDeviceForecastEngine();
  return {
    for (final horizon in ForecastHorizon.all)
      horizon.label: engine.forecast(
        candles: candlesByInterval[horizon.interval] ?? const <ForecastCandle>[],
        horizon: horizon,
      ).toJson(),
  };
}
