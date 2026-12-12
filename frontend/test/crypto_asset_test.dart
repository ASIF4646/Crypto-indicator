import 'package:flutter_test/flutter_test.dart';
import 'package:marketpilot_ai/services/crypto_asset.dart';

void main() {
  test('catalogue keeps only active USDT spot pairs', () {
    final assets = CryptoAsset.fromExchangeInfo({
      'symbols': [
        {
          'symbol': 'BTCUSDT',
          'baseAsset': 'BTC',
          'quoteAsset': 'USDT',
          'status': 'TRADING',
          'isSpotTradingAllowed': true,
        },
        {
          'symbol': 'ETHUSDT',
          'baseAsset': 'ETH',
          'quoteAsset': 'USDT',
          'status': 'BREAK',
          'isSpotTradingAllowed': true,
        },
        {
          'symbol': 'BTCUPUSDT',
          'baseAsset': 'BTCUP',
          'quoteAsset': 'USDT',
          'status': 'TRADING',
          'isSpotTradingAllowed': true,
        },
        {
          'symbol': 'SOLBTC',
          'baseAsset': 'SOL',
          'quoteAsset': 'BTC',
          'status': 'TRADING',
          'isSpotTradingAllowed': true,
        },
      ],
    });

    expect(assets.map((asset) => asset.symbol), ['BTCUSDT']);
  });

  test('search finds a coin by ticker and common name', () {
    final assets = CryptoAsset.fromExchangeInfo({
      'symbols': [
        {
          'symbol': 'BTCUSDT',
          'baseAsset': 'BTC',
          'quoteAsset': 'USDT',
          'status': 'TRADING',
          'isSpotTradingAllowed': true,
        },
        {
          'symbol': 'XRPUSDT',
          'baseAsset': 'XRP',
          'quoteAsset': 'USDT',
          'status': 'TRADING',
          'isSpotTradingAllowed': true,
        },
        {
          'symbol': 'SOLUSDT',
          'baseAsset': 'SOL',
          'quoteAsset': 'USDT',
          'status': 'TRADING',
          'isSpotTradingAllowed': true,
        },
      ],
    });

    expect(CryptoAsset.search(assets, 'bitcoin').single.symbol, 'BTCUSDT');
    expect(CryptoAsset.search(assets, 'ripple').single.symbol, 'XRPUSDT');
    expect(CryptoAsset.search(assets, 'SOL').single.symbol, 'SOLUSDT');
  });
}
