/// Tolerant parsers for the third-party DSE Intelligence read-only API.
/// Data must be checked against official DSE disclosures before acting on it.
class DseCompany {
  const DseCompany({
    required this.symbol,
    required this.name,
    this.sector,
    this.category,
    this.marketCap,
  });

  final String symbol;
  final String name;
  final String? sector;
  final String? category;
  final num? marketCap;

  Map<String, dynamic> toInstrumentMap() => {
        'symbol': symbol,
        'name': name,
        'exchange': 'Dhaka Stock Exchange',
        'country': 'Bangladesh',
        'currency': 'BDT',
        'instrument_type': category ?? 'DSE listed security',
        'provider': 'DSE Intelligence',
        if (sector != null && sector!.isNotEmpty) 'sector': sector,
        if (marketCap != null) 'market_cap': marketCap,
      };
}

class DseMarketData {
  static List<DseCompany> parseCompanies(dynamic payload) {
    final rows = _findRows(payload, const [
      'companies',
      'data',
      'results',
      'securities',
      'instruments',
      'items',
      'list',
    ]);
    final bySymbol = <String, DseCompany>{};
    for (final item in rows) {
      if (item is! Map) continue;
      final row = Map<String, dynamic>.from(item);
      final symbol = _firstText(row, const [
        'symbol',
        'trading_code',
        'tradingCode',
        'code',
        'ticker',
      ])?.toUpperCase() ?? '';
      if (symbol.isEmpty) continue;
      final name = _firstText(row, const [
            'name',
            'company_name',
            'company',
            'security_name',
            'instrument_name',
          ]) ??
          symbol;
      final sector = _firstText(row, const ['sector', 'industry']);
      final category = _firstText(row, const ['category', 'type', 'asset_type']);
      final marketCap = _firstNumber(row, const [
        'market_cap',
        'marketCap',
        'market_capitalization',
      ]);
      bySymbol[symbol] = DseCompany(
        symbol: symbol,
        name: name,
        sector: sector,
        category: category,
        marketCap: marketCap,
      );
    }
    final result = bySymbol.values.toList()
      ..sort((a, b) => a.symbol.compareTo(b.symbol));
    return result;
  }

  static Map<String, dynamic> parseQuote(dynamic payload) {
    final row = _findMap(payload, const [
      'quote',
      'data',
      'result',
      'ticker',
    ]);
    final price = _firstValue(row, const [
      'ltp',
      'last_price',
      'last_trade_price',
      'price',
      'close',
    ]);
    final change = _firstValue(row, const [
      'percent_change',
      'change_percent',
      'change_pct',
      'percentage_change',
    ]);
    return {
      'price': price,
      'percent_change': change,
      'market_cap': _firstValue(row, const ['market_cap', 'marketCap']),
      'volume_24h': _firstValue(row, const ['volume', 'volume_24h', 'total_volume']),
      'last_updated': _firstValue(row, const [
        'last_updated',
        'updated_at',
        'timestamp',
        'date',
      ]),
      'source': 'DSE Intelligence',
    };
  }

  static List<Map<String, dynamic>> parseHistory(dynamic payload) {
    final rows = _findRows(payload, const [
      'history',
      'data',
      'results',
      'prices',
      'rows',
    ]);
    return rows.whereType<Map>().map((item) {
      final row = Map<String, dynamic>.from(item);
      final close = _firstValue(row, const ['close', 'close_price', 'ltp', 'price']);
      return <String, dynamic>{
        'date': _firstValue(row, const [
          'date',
          'datetime',
          'trading_date',
          'trade_date',
          'timestamp',
        ]),
        'open': _firstValue(row, const ['open', 'open_price']) ?? close,
        'high': _firstValue(row, const ['high', 'high_price']) ?? close,
        'low': _firstValue(row, const ['low', 'low_price']) ?? close,
        'close': close,
      };
    }).where((row) => row['close'] != null).toList();
  }

  static List<dynamic> _findRows(dynamic value, List<String> keys, [int depth = 0]) {
    if (value is List) return value;
    if (value is! Map || depth > 4) return const [];
    for (final key in keys) {
      final candidate = value[key];
      if (candidate is List) return candidate;
    }
    for (final key in const ['data', 'result', 'payload']) {
      final candidate = value[key];
      if (candidate is Map || candidate is List) {
        final rows = _findRows(candidate, keys, depth + 1);
        if (rows.isNotEmpty) return rows;
      }
    }
    return const [];
  }

  static Map<String, dynamic> _findMap(
    dynamic value,
    List<String> keys, [
    int depth = 0,
  ]) {
    if (value is List) {
      if (value.isNotEmpty && value.first is Map) {
        return Map<String, dynamic>.from(value.first as Map);
      }
      return const {};
    }
    if (value is! Map || depth > 4) return const {};
    final map = Map<String, dynamic>.from(value);
    if (_firstValue(map, const ['ltp', 'last_price', 'price', 'close']) != null) {
      return map;
    }
    for (final key in keys) {
      final candidate = value[key];
      if (candidate is Map || candidate is List) {
        return _findMap(candidate, keys, depth + 1);
      }
    }
    return map;
  }

  static String? _firstText(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key]?.toString().trim();
      if (value != null && value.isNotEmpty && value.toLowerCase() != 'null') {
        return value;
      }
    }
    return null;
  }

  static dynamic _firstValue(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value != null && value.toString().trim().isNotEmpty) return value;
    }
    return null;
  }

  static num? _firstNumber(Map<String, dynamic> row, List<String> keys) {
    final value = _firstValue(row, keys);
    if (value is num) return value;
    return num.tryParse(value?.toString().replaceAll(',', '') ?? '');
  }
}
