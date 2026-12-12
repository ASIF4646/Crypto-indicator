import 'package:flutter_test/flutter_test.dart';
import 'package:marketpilot_ai/services/global_market_classifier.dart';

void main() {
  group('GlobalMarketClassifier', () {
    test('classifies common global market instrument types', () {
      expect(GlobalMarketClassifier.matches('stocks', {'instrument_type': 'Common Stock'}), isTrue);
      expect(GlobalMarketClassifier.matches('stocks', {'instrument_type': 'American Depositary Receipt'}), isTrue);
      expect(GlobalMarketClassifier.matches('forex', {'instrument_type': 'Physical Currency'}), isTrue);
      expect(GlobalMarketClassifier.matches('etfs', {'instrument_type': 'ETF'}), isTrue);
      expect(GlobalMarketClassifier.matches('etfs', {'instrument_type': 'Exchange-Traded Note'}), isTrue);
      expect(GlobalMarketClassifier.matches('indices', {'instrument_type': 'Index'}), isTrue);
      expect(GlobalMarketClassifier.matches('bonds', {'instrument_type': 'Government Bond'}), isTrue);
      expect(GlobalMarketClassifier.matches('bonds', {'instrument_type': 'Bond Fund'}), isFalse);
      expect(GlobalMarketClassifier.matches('funds', {'instrument_type': 'Mutual Fund'}), isTrue);
      expect(GlobalMarketClassifier.matches('funds', {'instrument_type': 'Trust'}), isTrue);
    });

    test('classifies Twelve Data commodity instrument types', () {
      for (final type in [
        'Agricultural Product',
        'Energy Resource',
        'Industrial Metal',
        'Livestock',
        'Precious Metal',
      ]) {
        expect(
          GlobalMarketClassifier.matches('commodities', {'instrument_type': type}),
          isTrue,
          reason: '$type should appear under Commodities',
        );
      }
    });

    test('rejects empty and unrelated instrument types', () {
      expect(GlobalMarketClassifier.matches('stocks', {'instrument_type': ''}), isFalse);
      expect(GlobalMarketClassifier.matches('commodities', {'instrument_type': 'ETF'}), isFalse);
      expect(GlobalMarketClassifier.matches('unknown', {'instrument_type': 'Common Stock'}), isFalse);
    });
  });
}
