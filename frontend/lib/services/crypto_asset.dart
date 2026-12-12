/// A Binance Spot USDT market that can be searched by ticker or common coin name.
class CryptoAsset {
  const CryptoAsset({
    required this.symbol,
    required this.baseAsset,
    required this.quoteAsset,
  });

  final String symbol;
  final String baseAsset;
  final String quoteAsset;

  String get name => nameForBaseAsset(baseAsset);

  String get displayLabel => '$name · $baseAsset/$quoteAsset';

  String get searchText => '$symbol $baseAsset $quoteAsset $name $displayLabel'.toLowerCase();

  bool matches(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return true;
    return searchText.contains(normalized);
  }

  static const Map<String, String> _knownNames = {
    'BTC': 'Bitcoin',
    'ETH': 'Ethereum',
    'BNB': 'BNB',
    'SOL': 'Solana',
    'XRP': 'XRP Ripple',
    'ADA': 'Cardano',
    'DOGE': 'Dogecoin',
    'TRX': 'TRON',
    'TON': 'Toncoin',
    'LINK': 'Chainlink',
    'AVAX': 'Avalanche',
    'DOT': 'Polkadot',
    'LTC': 'Litecoin',
    'BCH': 'Bitcoin Cash',
    'SHIB': 'Shiba Inu',
    'SUI': 'Sui',
    'PEPE': 'Pepe',
    'UNI': 'Uniswap',
    'NEAR': 'NEAR Protocol',
    'APT': 'Aptos',
    'ETC': 'Ethereum Classic',
    'XLM': 'Stellar',
    'HBAR': 'Hedera',
    'FIL': 'Filecoin',
    'ARB': 'Arbitrum',
    'OP': 'Optimism',
    'ICP': 'Internet Computer',
    'AAVE': 'Aave',
    'ATOM': 'Cosmos',
    'XMR': 'Monero',
    'EOS': 'EOS',
    'INJ': 'Injective',
    'SEI': 'Sei',
    'TIA': 'Celestia',
    'RENDER': 'Render',
    'FET': 'Artificial Superintelligence',
    'WLD': 'Worldcoin',
    'JUP': 'Jupiter',
    'BONK': 'Bonk',
    'FLOKI': 'Floki',
    'GALA': 'Gala',
    'SAND': 'The Sandbox',
    'MANA': 'Decentraland',
    'CRV': 'Curve DAO',
    'MKR': 'Maker',
    'ONDO': 'Ondo',
    'RUNE': 'THORChain',
    'ALGO': 'Algorand',
    'VET': 'VeChain',
    'ZEC': 'Zcash',
    'DASH': 'Dash',
    'PAXG': 'PAX Gold',
    'USDT': 'Tether',
    'USDC': 'USD Coin',
    'FDUSD': 'First Digital USD',
    'DAI': 'Dai',
  };

  static String nameForBaseAsset(String baseAsset) =>
      _knownNames[baseAsset.toUpperCase()] ?? baseAsset.toUpperCase();

  static List<CryptoAsset> fromExchangeInfo(Map<String, dynamic> response) {
    final rows = response['symbols'];
    if (rows is! List) return const [];

    final bySymbol = <String, CryptoAsset>{};
    for (final item in rows) {
      if (item is! Map) continue;
      final row = Map<String, dynamic>.from(item);
      final symbol = row['symbol']?.toString().toUpperCase() ?? '';
      final base = row['baseAsset']?.toString().toUpperCase() ?? '';
      final quote = row['quoteAsset']?.toString().toUpperCase() ?? '';
      final status = row['status']?.toString();
      final spotAllowed = row['isSpotTradingAllowed'];

      if (symbol.isEmpty || base.isEmpty || quote != 'USDT') continue;
      if (status != 'TRADING' || spotAllowed == false) continue;
      if (base == quote || !_isPlainSpotAsset(base)) continue;

      bySymbol[symbol] = CryptoAsset(
        symbol: symbol,
        baseAsset: base,
        quoteAsset: quote,
      );
    }

    const popular = ['BTC', 'ETH', 'BNB', 'SOL', 'XRP', 'ADA', 'DOGE', 'TRX'];
    final result = bySymbol.values.toList();
    result.sort((a, b) {
      final aRank = popular.indexOf(a.baseAsset);
      final bRank = popular.indexOf(b.baseAsset);
      final normalizedARank = aRank < 0 ? 999 : aRank;
      final normalizedBRank = bRank < 0 ? 999 : bRank;
      if (normalizedARank != normalizedBRank) {
        return normalizedARank.compareTo(normalizedBRank);
      }
      return a.baseAsset.compareTo(b.baseAsset);
    });
    return result;
  }

  static bool _isPlainSpotAsset(String base) {
    // Exclude Binance leveraged tokens such as BTCUP, BTCDOWN, ETHBULL and ETHBEAR.
    return !base.endsWith('UP') &&
        !base.endsWith('DOWN') &&
        !base.endsWith('BULL') &&
        !base.endsWith('BEAR');
  }

  static List<CryptoAsset> fallbackAssets() => const [
        CryptoAsset(symbol: 'BTCUSDT', baseAsset: 'BTC', quoteAsset: 'USDT'),
        CryptoAsset(symbol: 'ETHUSDT', baseAsset: 'ETH', quoteAsset: 'USDT'),
      ];

  static List<CryptoAsset> search(List<CryptoAsset> assets, String query, {int limit = 40}) {
    final matches = assets.where((asset) => asset.matches(query));
    return matches.take(limit).toList();
  }
}
