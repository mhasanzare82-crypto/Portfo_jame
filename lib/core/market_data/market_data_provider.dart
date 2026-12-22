import 'market_data_models.dart';

abstract interface class MarketPriceProvider {
  String get id;
  String get displayName;
  Future<MarketPrice> fetchPrice(String symbol);
}

abstract interface class MarketCandleProvider {
  String get id;
  String get displayName;
  Future<List<MarketCandle>> fetchCandles({
    required String symbol,
    required String interval,
    int limit = 300,
  });
}

/// Optional bulk capability for exchanges that publish all tickers in one
/// public endpoint. The UI can then avoid one HTTP request per visible row.
abstract interface class MarketBulkPriceProvider implements MarketPriceProvider {
  Future<Map<String, MarketPrice>> fetchPrices(Set<String> symbols);
}
