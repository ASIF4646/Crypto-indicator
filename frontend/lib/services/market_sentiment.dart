class MarketSentimentSummary {
  const MarketSentimentSummary({
    required this.articleCount,
    required this.positiveMentions,
    required this.negativeMentions,
    required this.score,
    required this.label,
  });

  final int articleCount;
  final int positiveMentions;
  final int negativeMentions;
  final double score;
  final String label;

  int get totalMentions => positiveMentions + negativeMentions;
}

class MarketSentimentAnalyzer {
  static const _positiveTerms = <String>[
    'bullish',
    'rally',
    'surge',
    'surged',
    'soar',
    'gain',
    'gains',
    'rise',
    'rises',
    'rising',
    'breakout',
    'recovery',
    'approval',
    'approved',
    'adoption',
    'inflow',
    'inflows',
    'upgrade',
    'upgraded',
    'record high',
    'strong demand',
    'beat estimates',
    'partnership',
    'growth',
  ];

  static const _negativeTerms = <String>[
    'bearish',
    'crash',
    'plunge',
    'plunged',
    'drop',
    'drops',
    'fall',
    'falls',
    'falling',
    'selloff',
    'sell-off',
    'liquidation',
    'liquidations',
    'outflow',
    'outflows',
    'hack',
    'hacked',
    'exploit',
    'lawsuit',
    'investigation',
    'rejected',
    'rejection',
    'downgrade',
    'fraud',
    'bankruptcy',
    'recession',
    'rate hike',
    'weak demand',
    'loss',
    'losses',
  ];

  static MarketSentimentSummary analyze(
    List<Map<String, dynamic>> articles,
  ) {
    var positive = 0;
    var negative = 0;
    for (final article in articles) {
      final text = [
        article['title'],
        article['summary'],
        article['description'],
      ].whereType<Object>().join(' ').toLowerCase();
      for (final term in _positiveTerms) {
        if (text.contains(term)) positive++;
      }
      for (final term in _negativeTerms) {
        if (text.contains(term)) negative++;
      }
    }
    final total = positive + negative;
    final score = total == 0 ? 0.0 : (positive - negative) / total;
    final label = total == 0
        ? 'Neutral / no keyword signal'
        : score >= 0.20
            ? 'Positive headline bias'
            : score <= -0.20
                ? 'Negative headline bias'
                : 'Mixed headline bias';
    return MarketSentimentSummary(
      articleCount: articles.length,
      positiveMentions: positive,
      negativeMentions: negative,
      score: score,
      label: label,
    );
  }
}
