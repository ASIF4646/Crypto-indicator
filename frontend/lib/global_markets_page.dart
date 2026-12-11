import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class GlobalMarketsPage extends StatefulWidget {
  const GlobalMarketsPage({super.key, required this.client});

  final SupabaseClient? client;

  @override
  State<GlobalMarketsPage> createState() => _GlobalMarketsPageState();
}

class _GlobalMarketsPageState extends State<GlobalMarketsPage> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _matches = [];
  Map<String, dynamic>? _selected;
  Map<String, dynamic>? _quote;
  List<_StockCandle> _candles = [];
  final Map<String, dynamic> _fundamentals = {};
  String _interval = '1day';
  String? _error;
  bool _searching = false;
  bool _loadingInstrument = false;
  String? _loadingFundamental;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    final client = widget.client;
    if (client == null) {
      throw StateError('Private data gateway is not configured in this build.');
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
    if (query.isEmpty) return;
    setState(() {
      _searching = true;
      _error = null;
      _matches = [];
    });
    try {
      final data = await _invoke({'action': 'search', 'query': query});
      final rows = data['data'] as List<dynamic>? ?? const [];
      if (!mounted) return;
      setState(() {
        _matches = rows.map((item) => Map<String, dynamic>.from(item as Map)).toList();
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _searching = false);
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
    });
    await _loadInstrument();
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
      final candles = values.map((item) {
        final row = Map<String, dynamic>.from(item as Map);
        return _StockCandle(
          date: row['datetime']?.toString() ?? '',
          open: _number(row['open']),
          high: _number(row['high']),
          low: _number(row['low']),
          close: _number(row['close']),
        );
      }).where((item) => item.open > 0 && item.close > 0).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      if (!mounted) return;
      setState(() {
        _quote = quoteData;
        _candles = candles;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loadingInstrument = false);
    }
  }

  Future<void> _loadFundamental(String endpoint) async {
    final selected = _selected;
    if (selected == null) return;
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
      if (mounted) setState(() => _fundamentals[endpoint] = data);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loadingFundamental = null);
    }
  }

  double _number(dynamic value) => double.tryParse(value?.toString() ?? '') ?? 0;

  @override
  Widget build(BuildContext context) {
    if (widget.client == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Global stock markets')),
        body: const Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'Global market data needs the optional Supabase market-data gateway and a Twelve Data API key stored as a server-side secret. This feature does not use your Ubuntu server.',
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Global stock markets')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Search stocks by company, ticker, exchange or country. Available markets and fundamentals depend on your data-provider plan.',
            style: TextStyle(color: Colors.white70, height: 1.4),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  decoration: const InputDecoration(
                    hintText: 'e.g. Apple, AAPL, RELIANCE',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _searching ? null : _search,
                child: _searching
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Search'),
              ),
            ],
          ),
          if (_searching) const LinearProgressIndicator(),
          if (_matches.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('Search results', style: TextStyle(fontWeight: FontWeight.w700)),
            ..._matches.take(20).map((item) => Card(
              child: ListTile(
                title: Text((item['symbol'] ?? '').toString() + ' · ' + (item['name'] ?? '').toString()),
                subtitle: Text([
                  item['exchange'],
                  item['country'],
                  item['currency'],
                ].where((value) => value != null && value.toString().isNotEmpty).join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _selectInstrument(item),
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
              ].where((value) => value != null && value.toString().isNotEmpty).join(' · '),
              style: const TextStyle(color: Colors.white60),
            ),
            if (_loadingInstrument) const LinearProgressIndicator(),
            if (_quote != null) _quoteCard(_quote!),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(child: Text('Candlestick chart', style: TextStyle(fontWeight: FontWeight.w700))),
                DropdownButton<String>(
                  value: _interval,
                  items: const [
                    DropdownMenuItem(value: '1min', child: Text('1 min')),
                    DropdownMenuItem(value: '5min', child: Text('5 min')),
                    DropdownMenuItem(value: '15min', child: Text('15 min')),
                    DropdownMenuItem(value: '1h', child: Text('1 hour')),
                    DropdownMenuItem(value: '1day', child: Text('1 day')),
                  ],
                  onChanged: _loadingInstrument ? null : (value) {
                    if (value == null) return;
                    setState(() => _interval = value);
                    _loadInstrument();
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
                  ? const Center(child: Text('No candle data returned for this symbol and plan.'))
                  : CustomPaint(
                      painter: _StockCandlePainter(_candles),
                      child: const SizedBox.expand(),
                    ),
            ),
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
                  onPressed: _loadingFundamental == null ? () => _loadFundamental(endpoint) : null,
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
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.orangeAccent)),
          ],
        ],
      ),
    );
  }

  Widget _quoteCard(Map<String, dynamic> quote) {
    final price = quote['close'] ?? quote['price'];
    final change = quote['percent_change'];
    final positive = _number(change) >= 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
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
