import 'package:flutter_test/flutter_test.dart';
import 'package:marketpilot_ai/services/global_crypto_asset.dart';

void main() {
  test('parses and ranks active global cryptocurrency search results', () {
    final assets = GlobalCryptoAsset.fromSearchResponse({
      'currencies': [
        {'id': 'eth-ethereum', 'name': 'Ethereum', 'symbol': 'eth', 'rank': 2, 'is_active': true},
        {'id': 'btc-bitcoin', 'name': 'Bitcoin', 'symbol': 'btc', 'rank': 1, 'is_active': true},
        {'id': 'old-retired', 'name': 'Retired Coin', 'symbol': 'OLD', 'rank': 0, 'is_active': false},
        {'id': '', 'name': 'Missing ID', 'symbol': 'MISS', 'rank': 3, 'is_active': true},
      ],
    });

    expect(assets.map((asset) => asset.id), ['btc-bitcoin', 'eth-ethereum']);
    expect(assets.first.symbol, 'BTC');
    expect(assets.first.toInstrumentMap()['instrument_type'], 'Digital Currency');
  });

  test('returns an empty list for an invalid response shape', () {
    expect(GlobalCryptoAsset.fromSearchResponse({'currencies': 'not-a-list'}), isEmpty);
  });
}
