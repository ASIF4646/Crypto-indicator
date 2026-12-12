import 'package:flutter_test/flutter_test.dart';
import 'package:marketpilot_ai/services/dse_market_data.dart';

void main() {
  test('parses DSE companies from a wrapped response', () {
    final companies = DseMarketData.parseCompanies({
      'data': {
        'companies': [
          {
            'trading_code': 'GP',
            'company_name': 'Grameenphone Ltd.',
            'sector': 'Telecommunication',
            'category': 'A',
            'market_cap': '450000000000',
          },
          {
            'symbol': 'ACI',
            'name': 'Advanced Chemical Industries PLC',
            'sector': 'Pharmaceuticals & Chemicals',
          },
        ],
      },
    });

    expect(companies, hasLength(2));
    expect(companies.first.symbol, 'ACI');
    expect(companies.last.name, 'Grameenphone Ltd.');
    expect(companies.last.marketCap, 450000000000);
    expect(companies.last.toInstrumentMap()['currency'], 'BDT');
  });

  test('normalizes DSE quote aliases and historical OHLCV rows', () {
    final quote = DseMarketData.parseQuote({
      'quote': {
        'ltp': 285.5,
        'percent_change': 1.25,
        'market_cap': 1000000,
        'updated_at': '2026-12-10T10:00:00Z',
      },
    });
    expect(quote['price'], 285.5);
    expect(quote['percent_change'], 1.25);

    final history = DseMarketData.parseHistory({
      'history': [
        {
          'date': '2026-12-10',
          'open': 280,
          'high': 290,
          'low': 275,
          'close': 285.5,
        },
      ],
    });
    expect(history, hasLength(1));
    expect(history.single['close'], 285.5);
  });
}
