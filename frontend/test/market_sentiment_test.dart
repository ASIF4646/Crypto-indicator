import 'package:flutter_test/flutter_test.dart';
import 'package:marketpilot_ai/services/market_sentiment.dart';

void main() {
  test('summarizes positive and negative market headlines', () {
    final result = MarketSentimentAnalyzer.analyze([
      {'title': 'Bitcoin rallies as ETF inflows surge'},
      {'title': 'Exchange faces lawsuit after major hack and liquidation'},
    ]);

    expect(result.articleCount, 2);
    expect(result.positiveMentions, greaterThan(0));
    expect(result.negativeMentions, greaterThan(0));
    expect(result.label, 'Mixed headline bias');
  });

  test('reports neutral when there are no sentiment keywords', () {
    final result = MarketSentimentAnalyzer.analyze([
      {'title': 'Bitcoin market update', 'summary': 'Trading continues today.'},
    ]);

    expect(result.label, 'Neutral / no keyword signal');
    expect(result.score, 0);
  });

  test('handles an empty news feed', () {
    final result = MarketSentimentAnalyzer.analyze([]);
    expect(result.articleCount, 0);
    expect(result.totalMentions, 0);
  });
}
