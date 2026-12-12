/// A globally aggregated cryptocurrency asset returned by CoinPaprika search.
class GlobalCryptoAsset {
  const GlobalCryptoAsset({
    required this.id,
    required this.name,
    required this.symbol,
    this.rank,
  });

  final String id;
  final String name;
  final String symbol;
  final int? rank;

  String get displayLabel => '$name · $symbol';

  Map<String, dynamic> toInstrumentMap() => {
        'id': id,
        'symbol': symbol,
        'name': name,
        'exchange': 'Global aggregated',
        'country': 'Global',
        'currency': 'USD',
        'instrument_type': 'Digital Currency',
        'provider': 'CoinPaprika',
        if (rank != null) 'rank': rank,
      };

  static List<GlobalCryptoAsset> fromSearchResponse(
    Map<String, dynamic> response,
  ) {
    final rows = response['currencies'];
    if (rows is! List) return const [];

    final byId = <String, GlobalCryptoAsset>{};
    for (final item in rows) {
      if (item is! Map) continue;
      final row = Map<String, dynamic>.from(item);
      final id = row['id']?.toString().trim() ?? '';
      final name = row['name']?.toString().trim() ?? '';
      final symbol = row['symbol']?.toString().trim().toUpperCase() ?? '';
      if (id.isEmpty || name.isEmpty || symbol.isEmpty) continue;
      if (row['is_active'] == false) continue;
      final rankValue = row['rank'];
      final rank = rankValue is num
          ? rankValue.toInt()
          : int.tryParse(rankValue?.toString() ?? '');
      byId[id] = GlobalCryptoAsset(
        id: id,
        name: name,
        symbol: symbol,
        rank: rank,
      );
    }

    final result = byId.values.toList();
    result.sort((a, b) {
      final aRank = a.rank ?? 1 << 30;
      final bRank = b.rank ?? 1 << 30;
      if (aRank != bRank) return aRank.compareTo(bRank);
      return a.name.compareTo(b.name);
    });
    return result;
  }
}
