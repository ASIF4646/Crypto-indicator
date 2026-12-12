class GlobalMarketClassifier {
  static bool matches(String marketType, Map<String, dynamic> row) {
    final type = (row['instrument_type'] ?? row['type'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (type.isEmpty) return false;

    switch (marketType) {
      case 'stocks':
        return type.contains('stock') ||
            type.contains('depositary receipt') ||
            type.contains('reit') ||
            type.contains('partnership') ||
            type.contains('warrant');
      case 'forex':
        return type.contains('physical currency') ||
            type == 'currency' ||
            type.contains('forex');
      case 'etfs':
        return type == 'etf' || type.contains('exchange-traded note');
      case 'indices':
        return type.contains('index');
      case 'commodities':
        return type.contains('commodity') ||
            type.contains('agricultural product') ||
            type.contains('energy resource') ||
            type.contains('industrial metal') ||
            type.contains('livestock') ||
            type.contains('precious metal');
      case 'funds':
        return type.contains('fund') ||
            type.contains('trust') ||
            type == 'unit';
      case 'bonds':
        return (type.contains('bond') && !type.contains('fund')) ||
            type.contains('fixed income');
      default:
        return false;
    }
  }
}
