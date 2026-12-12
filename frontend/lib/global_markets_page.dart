import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'services/dse_market_data.dart';
import 'services/global_crypto_asset.dart';

class GlobalMarketsPage extends StatefulWidget {
  const GlobalMarketsPage({super.key, required this.client});
  final SupabaseClient? client;

  @override
  State<GlobalMarketsPage> createState() => _GlobalMarketsPageState();
}

class _GlobalMarketsPageState extends State<GlobalMarketsPage> {
  static const _marketTypes = <String, String>{
    'crypto': 'Crypto',
    'dse': 'DSE Bangladesh',
    'stocks': 'Stocks',
    'forex': 'Forex',
    'etfs': 'ETFs',
    'indices': 'Indices',
    'commodities': 'Commodities',
    'funds': 'Funds',
    'bonds': 'Bonds',
  };

  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _matches = [];
  List<DseCompany> _dseCompanies = [];
  Map<String, dynamic>? _selected;
  Map<String, dynamic>? _quote;
  List<_StockCandle> _candles = [];
  final Map<String, dynamic> _fundamentals = {};
  String _marketType = 'crypto';
  String _interval = '1day';
  String? _error;
  String? _chartMessage;
  bool _searching = false;
  bool _loadingInstrument = false;
  String? _loadingFundamental;

  bool get _isCrypto => _marketType == 'crypto';
  bool get _isDse => _marketType == 'dse';
  bool get _canUseTwelveData =>
      widget.client != null && widget.client!.auth.currentUser != null;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _changeMarketType(String value) {
    if (value == _marketType) return;
    setState(() {
      _marketType = value;
      _interval = '1day';
      _matches = [];
      _selected = null;
      _quote = null;
      _candles = [];
      _fundamentals.clear();
      _error = null;
      _chartMessage = null;
      _searchController.clear();
    });
  }

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    final client = widget.client;
    if (client == null) {
      throw StateError(
        'Twelve Data is not configured in this build. Add the Supabase project URL and publishable key.',
      );
    }
    if (client.auth.currentUser == null) {
      throw StateError(
        'Sign in from More features → Account & sync to use stock and other financial-market data.',
      );
    }
    final response = await client.functions.invoke('market-data', body: body);
    final envelope = Map<String, dynamic>.from(response.data as Map);
    if (response.status >= 400 || envelope['error'] != null) {
      throw StateError(envelope['message']?.toString() ??
          envelope['error']?.toString() ??
          'Market data request failed.');
    }
    return Map<String, dynamic>.from(envelope['data'] as Map);
  }

  Future<void> _search() async {
    final query = _searchController.text.trim();
    if (query.isEmpty || _searching) return;
    if (!_isCrypto && !_isDse && !_canUseTwelveData) {
      setState(() {
        _error = widget.client == null
            ? 'Global stocks and other financial instruments need Supabase build settings and a Twelve Data API key.'
            : 'Sign in from More features → Account & sync before searching financial markets.';
      });
      return;
    }

    setState(() {
      _searching = true;
      _error = null;
      _matches = [];
      _selected = null;
      _quote = null;
      _candles = [];
      _fundamentals.clear();
      _chartMessage = null;
    });

    try {
      List<Map<String, dynamic>> results;
      if (_isCrypto) {
        final uri = Uri.https('api.coinpaprika.com', '/v1/search', {
          'q': query,
          'c': 'currencies',
          'limit': '30',
        });
        final response = await http.get(uri).timeout(const Duration(seconds: 20));
        if (response.statusCode != 200) {
          throw StateError('CoinPaprika search returned HTTP ' + response.statusCode.toString() + '.');
        }
        final payload = jsonDecode(response.body) as Map<String, dynamic>;
        results = GlobalCryptoAsset.fromSearchResponse(payload)
            .map((asset) => asset.toInstrumentMap())
            .toList();
      } else if (_isDse) {
        if (_dseCompanies.isEmpty) {
          final uri = Uri.https('www.stockchartbd.com', '/api/v1.php', {
            'endpoint': 'companies',
          });
          final response = await http.get(uri).timeout(const Duration(seconds: 20));
          if (response.statusCode != 200) {
            throw StateError('DSE company list returned HTTP ' + response.statusCode.toString() + '.');
          }
          _dseCompanies = DseMarketData.parseCompanies(jsonDecode(response.body));
          if (_dseCompanies.isEmpty) {
            throw StateError('The DSE data provider returned no listed companies.');
          }
        }
        final normalizedQuery = query.toLowerCase();
        results = _dseCompanies
            .where((company) => [
                  company.symbol,
                  company.name,
                  company.sector ?? '',
                  company.category ?? '',
                ].join(' ').toLowerCase().contains(normalizedQuery))
            .take(50)
            .map((company) => company.toInstrumentMap())
            .toList();
      } else {
        final data = await _invoke({'action': 'search', 'query': query});
        final rows = data['data'] as List<dynamic>? ?? const [];
        results = rows
            .whereType<Map>()
            .map((item) {
              final row = Map<String, dynamic>.from(item);
              row['name'] ??= row['instrument_name'];
              row['instrument_type'] ??= row['type'];
              final access = row['access'];
              if (access is Map && access['plan'] != null) {
                row['plan_access'] = access['plan'].toString();
              }
              row['provider'] = 'Twelve Data';
              return row;
            })
            .where(_matchesMarketType)
            .toList();
      }

      if (!mounted) return;
      setState(() {
        _matches = results;
        if (results.isEmpty) {
          _error = _isCrypto
              ? 'No active cryptocurrency matched that search.'
              : 'No ' + _marketTypes[_marketType]! +
                  ' match was returned. Try a ticker, company name or a more specific search.';
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  bool _matchesMarketType(Map<String, dynamic> row) {
    final type = (row['instrument_type'] ?? row['type'] ?? '')
        .toString()
        .toLowerCase();
    if (type.isEmpty) return false;

    switch (_marketType) {
      case 'stocks':
        return type.contains('stock') ||
            type.contains('depositary receipt') ||
            type.contains('reit') ||
            type.contains('partnership') ||
            type.contains('warrant');
      case 'forex':
        return type.contains('physical currency') ||
            type == 'currency' ||
            type.contains('forex');
      case 'etfs':
        return type == 'etf' || type.contains('exchange-traded note');
      case 'indices':
        return type.contains('index');
      case 'commodities':
        return type.contains('commodity') || type.contains('commodities');
      case 'funds':
        return type.contains('fund');
      case 'bonds':
        return type.contains('bond') || type.contains('fixed income');
      default:
        return false;
    }
  }

  Future<void> _selectInstrument(Map<String, dynamic> instrument) async {
    setState(() {
      _selected = instrument;
      _quote = null;
      _candles = [];
      _fundamentals.clear();
      _loadingInstrument = true;
      _error = null;
      _chartMessage = null;
      if (_isCrypto) _interval = '1day';
    });
    if (_isCrypto) {
      await _loadCryptoInstrument(instrument);
    } else if (_isDse) {
      await _loadDseInstrument(instrument);
    } else {
      await _loadInstrument();
    }
  }

  Future<void> _loadCryptoInstrument(Map<String, dynamic> instrument) async {
    final id = instrument['id']?.toString();
    if (id == null || id.isEmpty) {
      if (mounted) setState(() => _loadingInstrument = false);
      return;
    }
    setState(() {
      _loadingInstrument = true;
      _error = null;
    });

    try {
      final tickerUri = Uri.https('api.coinpaprika.com', '/v1/tickers/' + id);
      final tickerResponse = await http.get(tickerUri).timeout(const Duration(seconds: 20));
      if (tickerResponse.statusCode != 200) {
        throw StateError(
          'CoinPaprika could not return this coin price (HTTP ' +
              tickerResponse.statusCode.toString() + ').',
        );
      }

      final ticker = jsonDecode(tickerResponse.body) as Map<String, dynamic>;
      final quotes = Map<String, dynamic>.from(ticker['quotes'] as Map);
      final usd = Map<String, dynamic>.from(quotes['USD'] as Map);
      final quote = <String, dynamic>{
        'price': usd['price'],
        'percent_change': usd['percent_change_24h'],
        'market_cap': usd['market_cap'],
        'volume_24h': usd['volume_24h'],
        'last_updated': ticker['last_updated'],
        'source': 'CoinPaprika',
      };

      List<_StockCandle> candles = [];
      String? chartMessage;
      try {
        final end = DateTime.now().toUtc();
        final start = end.subtract(const Duration(days: 90));
        final uri = Uri.https(
          'api.coinpaprika.com',
          '/v1/coins/' + id + '/ohlcv/historical',
          {'start': _dateOnly(start), 'end': _dateOnly(end)},
        );
        final response = await http.get(uri).timeout(const Duration(seconds: 25));
        if (response.statusCode == 200) {
          final rows = jsonDecode(response.body) as List<dynamic>;
          candles = rows.whereType<Map>().map((item) {
            final row = Map<String, dynamic>.from(item);
            return _StockCandle(
              date: row['time_open']?.toString() ??
                  row['time_close']?.toString() ??
                  '',
              open: _number(row['open']),
              high: _number(row['high']),
              low: _number(row['low']),
              close: _number(row['close']),
            );
          }).where((item) => item.open > 0 && item.close > 0).toList()
            ..sort((a, b) => a.date.compareTo(b.date));
        } else {
          chartMessage = 'Daily chart history is not available on the current CoinPaprika access tier.';
        }
      } catch (_) {
        chartMessage = 'Price is available, but historical candles could not be loaded.';
      }

      if (!mounted || _selected?['id'] != id) return;
      setState(() {
        _quote = quote;
        _candles = candles;
        _chartMessage = chartMessage;
      });
    } catch (error) {
      if (mounted && _selected?['id'] == id) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted && _selected?['id'] == id) {
        setState(() => _loadingInstrument = false);
      }
    }
  }

  Future<void> _loadDseInstrument(Map<String, dynamic> instrument) async {
    final symbol = instrument['symbol']?.toString();
    if (symbol == null || symbol.isEmpty) {
      if (mounted) setState(() => _loadingInstrument = false);
      return;
    }
    setState(() {
      _loadingInstrument = true;
      _error = null;
      _chartMessage = null;
    });
    try {
      final quoteUri = Uri.https('www.stockchartbd.com', '/api/v1.php', {
        'endpoint': 'quote',
        'symbol': symbol,
      });
      final quoteResponse = await http.get(quoteUri).timeout(const Duration(seconds: 20));
      if (quoteResponse.statusCode != 200) {
        throw StateError('DSE quote returned HTTP ' + quoteResponse.statusCode.toString() + '.');
      }
      final quote = DseMarketData.parseQuote(jsonDecode(quoteResponse.body));

      List<_StockCandle> candles = [];
      String? chartMessage;
      try {
        final historyUri = Uri.https('www.stockchartbd.com', '/api/v1.php', {
          'endpoint': 'history',
          'symbol': symbol,
          'limit': '100',
        });
        final historyResponse = await http.get(historyUri).timeout(const Duration(seconds: 20));
        if (historyResponse.statusCode == 200) {
          candles = DseMarketData.parseHistory(jsonDecode(historyResponse.body))
              .map((row) => _StockCandle(
                    date: row['date']?.toString() ?? '',
                    open: _number(row['open']),
                    high: _number(row['high']),
                    low: _number(row['low']),
                    close: _number(row['close']),
                  ))
              .where((item) => item.close > 0)
              .toList()
            ..sort((a, b) => a.date.compareTo(b.date));
        } else {
          chartMessage = 'DSE daily history returned HTTP ' + historyResponse.statusCode.toString() + '.';
        }
      } catch (_) {
        chartMessage = 'DSE quote is available, but historical candles could not be loaded.';
      }

      if (!mounted || _selected?['symbol'] != symbol) return;
      setState(() {
        _quote = quote;
        _candles = candles;
        _chartMessage = chartMessage ??
            (candles.isEmpty ? 'No daily history is available for this DSE instrument.' : null);
      });
    } catch (error) {
      if (mounted && _selected?['symbol'] == symbol) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted && _selected?['symbol'] == symbol) {
        setState(() => _loadingInstrument = false);
      }
    }
  }

  Future<void> _loadInstrument() async {
    final selected = _selected;
    if (selected == null) return;
    final symbol = selected['symbol']?.toString();
    final exchange = selected['exchange']?.toString();
    if (symbol == null || symbol.isEmpty) return;
    setState(() {
      _loadingInstrument = true;
      _error = null;
      _chartMessage = null;
    });
    try {
      final quoteData = await _invoke({
        'action': 'quote',
        'symbol': symbol,
        if (exchange != null && exchange.isNotEmpty) 'exchange': exchange,
      });
      final seriesData = await _invoke({
        'action': 'time_series',
        'symbol': symbol,
        'interval': _interval,
        'outputsize': 100,
        if (exchange != null && exchange.isNotEmpty) 'exchange': exchange,
      });
      final values = seriesData['values'] as List<dynamic>? ?? const [];
      final candles = values.whereType<Map>().map((item) {
        final row = Map<String, dynamic>.from(item);
        return _StockCandle(
          date: row['datetime']?.toString() ?? '',
          open: _number(row['open']),
          high: _number(row['high']),
          low: _number(row['low']),
          close: _number(row['close']),
        );
      }).where((item) => item.open > 0 && item.close > 0).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      if (!mounted || _selected?['symbol'] != symbol) return;
      setState(() {
        _quote = quoteData;
        _candles = candles;
        if (candles.isEmpty) {
          _chartMessage = 'No candle data returned for this symbol and provider plan.';
        }
      });
    } catch (error) {
      if (mounted && _selected?['symbol'] == symbol) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted && _selected?['symbol'] == symbol) {
        setState(() => _loadingInstrument = false);
      }
    }
  }

  Future<void> _loadFundamental(String endpoint) async {
    final selected = _selected;
    if (selected == null || _marketType != 'stocks') return;
    final symbol = selected['symbol']?.toString();
    if (symbol == null || symbol.isEmpty) return;
    setState(() {
      _loadingFundamental = endpoint;
      _error = null;
    });
    try {
      final data = await _invoke({
        'action': endpoint,
        'symbol': symbol,
        if (selected['exchange'] != null) 'exchange': selected['exchange'].toString(),
      });
      if (mounted && _selected?['symbol'] == symbol) {
        setState(() => _fundamentals[endpoint] = data);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loadingFundamental = null);
    }
  }

  String _dateOnly(DateTime value) =>
      value.year.toString().padLeft(4, '0') + '-' +
      value.month.toString().padLeft(2, '0') + '-' +
      value.day.toString().padLeft(2, '0');

  double _number(dynamic value) => double.tryParse(value?.toString() ?? '') ?? 0;

  @override
  Widget build(BuildContext context) {
    final intervals = (_isCrypto || _isDse)
        ? const <String>['1day']
        : const <String>['1min', '5min', '15min', '1h', '1day'];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Global markets'),
        actions: [
          IconButton(
            tooltip: 'Clear selection',
            onPressed: _selected == null
                ? null
                : () => setState(() {
                      _selected = null;
                      _quote = null;
                      _candles = [];
                      _fundamentals.clear();
                    }),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Search across global cryptocurrencies and supported financial markets from one place.',
            style: TextStyle(color: Colors.white70, height: 1.4),
          ),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _marketTypes.entries.map((entry) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(entry.value),
                  selected: _marketType == entry.key,
                  onSelected: (_) => _changeMarketType(entry.key),
                ),
              )).toList(),
            ),
          ),
          const SizedBox(height: 10),
          _providerNotice(),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  decoration: InputDecoration(
                    hintText: _isCrypto
                        ? 'Search Bitcoin, Ethereum, SOL, XRP…'
                        : _isDse
                            ? 'Search DSE company or trading code…'
                            : 'Search company, ticker, pair or instrument…',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _matches = [];
                          _error = null;
                        });
                      },
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _searching || (!_isCrypto && !_isDse && !_canUseTwelveData)
                    ? null
                    : _search,
                child: _searching
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Search'),
              ),
            ],
          ),
          if (_searching) const LinearProgressIndicator(),
          if (_matches.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              _matches.length.toString() + ' search results',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            ..._matches.take(30).map((item) => Card(
              child: ListTile(
                title: Text(
                  (item['symbol'] ?? '').toString() +
                      ' · ' +
                      (item['name'] ?? item['instrument_name'] ?? '').toString(),
                ),
                subtitle: Text([
                  item['exchange'],
                  item['country'],
                  item['currency'],
                  item['instrument_type'],
                  if (item['plan_access'] != null) 'Plan: ' + item['plan_access'].toString(),
                ].where((value) => value != null && value.toString().isNotEmpty).join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: _loadingInstrument ? null : () => _selectInstrument(item),
              ),
            )),
          ],
          if (_selected != null) ...[
            const Divider(height: 28),
            Text(
              (_selected!['name'] ?? _selected!['symbol']).toString(),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            Text(
              [
                _selected!['symbol'],
                _selected!['exchange'],
                _selected!['country'],
                _selected!['instrument_type'],
              ].where((value) => value != null && value.toString().isNotEmpty).join(' · '),
              style: const TextStyle(color: Colors.white60),
            ),
            if (_loadingInstrument) const LinearProgressIndicator(),
            if (_quote != null) _quoteCard(_quote!),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(
                  child: Text('Candlestick chart', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                DropdownButton<String>(
                  value: intervals.contains(_interval) ? _interval : '1day',
                  items: intervals.map((value) => DropdownMenuItem(
                    value: value,
                    child: Text(_intervalLabel(value)),
                  )).toList(),
                  onChanged: _loadingInstrument ? null : (value) {
                    if (value == null) return;
                    setState(() => _interval = value);
                    if (!_isCrypto && !_isDse) _loadInstrument();
                  },
                ),
              ],
            ),
            Container(
              height: 230,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF141E31),
                borderRadius: BorderRadius.circular(14),
              ),
              child: _candles.isEmpty
                  ? Center(
                      child: Text(
                        _chartMessage ?? 'Candlestick history is not available.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white60),
                      ),
                    )
                  : CustomPaint(
                      painter: _StockCandlePainter(_candles),
                      child: const SizedBox.expand(),
                    ),
            ),
            if (_marketType == 'stocks') ...[
              const SizedBox(height: 18),
              const Text('Fundamental analysis', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: const [
                  'profile',
                  'statistics',
                  'income_statement',
                  'balance_sheet',
                  'cash_flow',
                  'earnings',
                  'dividends',
                ].map((endpoint) => endpoint).map((endpoint) => Builder(
                  builder: (context) => OutlinedButton(
                    onPressed: _loadingFundamental == null
                        ? () => _loadFundamental(endpoint)
                        : null,
                    child: Text(endpoint.replaceAll('_', ' ')),
                  ),
                )).toList(),
              ),
              if (_loadingFundamental != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Loading ' + _loadingFundamental!.replaceAll('_', ' ') + '…'),
                ),
              ..._fundamentals.entries.map((entry) => ExpansionTile(
                title: Text(entry.key.replaceAll('_', ' ').toUpperCase()),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(
                      JsonEncoder.withIndent('  ').convert(entry.value),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              )),
            ],
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.orangeAccent)),
          ],
        ],
      ),
    );
  }

  Widget _providerNotice() {
    if (_isCrypto) {
      return const Text(
        'Crypto prices are globally aggregated by CoinPaprika, not copied from one exchange. The free personal-use tier is limited to 2,000 assets and 20,000 requests/month, with prices refreshed up to 10 minutes. Powered by CoinPaprika.',
        style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.4),
      );
    }
    if (_isDse) {
      return const Text(
        'Bangladesh DSE shares and daily history via DSE Intelligence (third-party republished data). 120 requests/hour per IP. Source credit: DSE Intelligence and dsebd.org. Verify prices and disclosures against the official DSE before making decisions.',
        style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.4),
      );
    }
    return Text(
      _canUseTwelveData
          ? 'Powered by Twelve Data. Search coverage, live/delayed quotes and chart history depend on your API plan and each exchange entitlement.'
          : 'Stocks, forex, ETFs, indices, commodities, bonds and funds use Twelve Data through a private Supabase gateway. Configure SUPABASE_URL, SUPABASE_ANON_KEY and the server-side TWELVE_DATA_API_KEY, then sign in. Global exchange coverage depends on the provider plan.',
      style: const TextStyle(color: Colors.white54, fontSize: 11, height: 1.4),
    );
  }

  String _intervalLabel(String value) {
    switch (value) {
      case '1min': return '1 min';
      case '5min': return '5 min';
      case '15min': return '15 min';
      case '1h': return '1 hour';
      default: return '1 day';
    }
  }

  Widget _quoteCard(Map<String, dynamic> quote) {
    final price = quote['close'] ?? quote['price'];
    final change = quote['percent_change'] ?? quote['percent_change_24h'];
    final currency = _selected?['currency']?.toString() ?? 'USD';
    final currencyPrefix = currency == 'USD' ? r'
    final positive = _number(change) >= 0;
    final extras = <String>[];
    if (quote['market_cap'] != null) {
      extras.add('Market cap: ' + currencyPrefix + _number(quote['market_cap']).toStringAsFixed(0));
    }
    if (quote['volume_24h'] != null) {
      extras.add('24h volume: ' + currencyPrefix + _number(quote['volume_24h']).toStringAsFixed(0));
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Latest price', style: TextStyle(color: Colors.white60)),
                      Text(
                        price == null ? '—' : currencyPrefix + price.toString(),
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
                Text(
                  change == null ? '—' : (positive ? '+' : '') + change.toString() + '%',
                  style: TextStyle(
                    color: positive ? const Color(0xFF43D6A0) : const Color(0xFFFF7185),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            if (extras.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(extras.join('   ·   '), style: const TextStyle(color: Colors.white60, fontSize: 11)),
            ],
            if (quote['last_updated'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Source: ' + (quote['source']?.toString() ?? 'Twelve Data') +
                      ' · Updated ' + quote['last_updated'].toString(),
                  style: const TextStyle(color: Colors.white38, fontSize: 10),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StockCandle {
  const _StockCandle({
    required this.date,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
  });

  final String date;
  final double open;
  final double high;
  final double low;
  final double close;
}

class _StockCandlePainter extends CustomPainter {
  const _StockCandlePainter(this.candles);
  final List<_StockCandle> candles;

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty || size.width <= 0 || size.height <= 0) return;
    final minPrice = candles.map((item) => item.low).reduce((a, b) => a < b ? a : b);
    final maxPrice = candles.map((item) => item.high).reduce((a, b) => a > b ? a : b);
    final range = (maxPrice - minPrice).abs() < 1e-8 ? 1.0 : maxPrice - minPrice;
    const padding = 8.0;
    final chartHeight = size.height - padding * 2;
    final slot = size.width / candles.length;
    final bodyWidth = math.max(2.0, math.min(8.0, slot * 0.6)).toDouble();
    double y(double price) => padding + ((maxPrice - price) / range) * chartHeight;
    final wick = Paint()..strokeWidth = 1.1;
    final body = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < candles.length; i++) {
      final item = candles[i];
      final rising = item.close >= item.open;
      final color = rising ? const Color(0xFF36C995) : const Color(0xFFFF7185);
      wick.color = color;
      body.color = color;
      final x = slot * i + slot / 2;
      canvas.drawLine(Offset(x, y(item.high)), Offset(x, y(item.low)), wick);
      final top = math.min(y(item.open), y(item.close)).toDouble();
      final height = math.max(1.5, (y(item.open) - y(item.close)).abs()).toDouble();
      canvas.drawRect(Rect.fromLTWH(x - bodyWidth / 2, top, bodyWidth, height), body);
    }
  }

  @override
  bool shouldRepaint(covariant _StockCandlePainter oldDelegate) =>
      oldDelegate.candles != candles;
}
 : currency == 'BDT' ? '৳' : currency + ' ';
    final positive = _number(change) >= 0;
    final extras = <String>[];
    if (quote['market_cap'] != null) {
      extras.add('Market cap: $' + _number(quote['market_cap']).toStringAsFixed(0));
    }
    if (quote['volume_24h'] != null) {
      extras.add('24h volume: $' + _number(quote['volume_24h']).toStringAsFixed(0));
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Latest price', style: TextStyle(color: Colors.white60)),
                      Text(
                        price?.toString() ?? '—',
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
                Text(
                  change == null ? '—' : (positive ? '+' : '') + change.toString() + '%',
                  style: TextStyle(
                    color: positive ? const Color(0xFF43D6A0) : const Color(0xFFFF7185),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            if (extras.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(extras.join('   ·   '), style: const TextStyle(color: Colors.white60, fontSize: 11)),
            ],
            if (quote['last_updated'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Source: ' + (quote['source']?.toString() ?? 'Twelve Data') +
                      ' · Updated ' + quote['last_updated'].toString(),
                  style: const TextStyle(color: Colors.white38, fontSize: 10),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StockCandle {
  const _StockCandle({
    required this.date,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
  });

  final String date;
  final double open;
  final double high;
  final double low;
  final double close;
}

class _StockCandlePainter extends CustomPainter {
  const _StockCandlePainter(this.candles);
  final List<_StockCandle> candles;

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty || size.width <= 0 || size.height <= 0) return;
    final minPrice = candles.map((item) => item.low).reduce((a, b) => a < b ? a : b);
    final maxPrice = candles.map((item) => item.high).reduce((a, b) => a > b ? a : b);
    final range = (maxPrice - minPrice).abs() < 1e-8 ? 1.0 : maxPrice - minPrice;
    const padding = 8.0;
    final chartHeight = size.height - padding * 2;
    final slot = size.width / candles.length;
    final bodyWidth = math.max(2.0, math.min(8.0, slot * 0.6)).toDouble();
    double y(double price) => padding + ((maxPrice - price) / range) * chartHeight;
    final wick = Paint()..strokeWidth = 1.1;
    final body = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < candles.length; i++) {
      final item = candles[i];
      final rising = item.close >= item.open;
      final color = rising ? const Color(0xFF36C995) : const Color(0xFFFF7185);
      wick.color = color;
      body.color = color;
      final x = slot * i + slot / 2;
      canvas.drawLine(Offset(x, y(item.high)), Offset(x, y(item.low)), wick);
      final top = math.min(y(item.open), y(item.close)).toDouble();
      final height = math.max(1.5, (y(item.open) - y(item.close)).abs()).toDouble();
      canvas.drawRect(Rect.fromLTWH(x - bodyWidth / 2, top, bodyWidth, height), body);
    }
  }

  @override
  bool shouldRepaint(covariant _StockCandlePainter oldDelegate) =>
      oldDelegate.candles != candles;
}
