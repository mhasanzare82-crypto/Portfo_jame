import 'dart:async';

import '../../../services/lbank_kline_service.dart';
import '../../../services/lbank_service.dart';
import '../market_data_models.dart';
import '../market_data_provider.dart';

/// Adapts the existing LBank Futures services to the shared market-data model.
/// The legacy trading price service remains untouched.
class LBankPriceProvider implements MarketBulkPriceProvider {
  @override
  String get id => 'lbank_futures';

  @override
  String get displayName => 'LBank Futures';

  MarketPrice _toMarketPrice(
    String normalized,
    Map<String, dynamic> details,
  ) {
    final rawPrice = details['lastPrice'] ??
        details['last'] ??
        details['price'] ??
        details['close'];
    final value = double.tryParse(rawPrice?.toString() ?? '');
    if (value == null || !value.isFinite || value <= 0) {
      throw StateError('قیمت معتبر $normalized از LBank دریافت نشد.');
    }
    final openPrice = double.tryParse(details['openPrice']?.toString() ?? '');
    final change24h = openPrice != null && openPrice > 0
        ? ((value / openPrice) - 1) * 100
        : null;
    return MarketPrice(
      symbol: normalized,
      price: value,
      source: id,
      marketType: 'linear_futures',
      timestamp: DateTime.now().toUtc(),
      changePercent: change24h,
      changePercent24h: change24h,
      details: details,
    );
  }

  @override
  Future<MarketPrice> fetchPrice(String symbol) async {
    final normalized = symbol.trim().toUpperCase();
    final prices = await fetchPrices({normalized});
    final price = prices[normalized];
    if (price == null) {
      throw StateError('قیمت $normalized از LBank دریافت نشد.');
    }
    return price;
  }

  @override
  Future<Map<String, MarketPrice>> fetchPrices(Set<String> symbols) async {
    final details = await LBankService.fetchMarketDetailsForSymbols(symbols);
    return details.map((symbol, payload) =>
        MapEntry(symbol, _toMarketPrice(symbol, payload)));
  }
}

/// One-shot historical candle adapter. It reuses the established LBank
/// Futures REST/WebSocket service rather than introducing a second endpoint.
class LBankCandleProvider implements MarketCandleProvider {
  @override
  String get id => 'lbank_futures';

  @override
  String get displayName => 'LBank Futures';

  @override
  Future<List<MarketCandle>> fetchCandles({
    required String symbol,
    required String interval,
    int limit = 300,
  }) async {
    final service = LBankKlineService();
    final completer = Completer<List<MarketCandle>>();
    late final StreamSubscription<List<LBankKline>> subscription;

    subscription = service.candlesStream.listen((items) {
      if (items.isEmpty || completer.isCompleted) return;
      completer.complete(items.take(limit).map((candle) => MarketCandle(
        time: candle.time,
        open: candle.open,
        high: candle.high,
        low: candle.low,
        close: candle.close,
        volume: candle.volume,
        source: id,
      )).toList(growable: false));
    }, onError: (Object error, StackTrace stack) {
      if (!completer.isCompleted) completer.completeError(error, stack);
    });

    try {
      await service.connect(symbol: symbol, interval: interval);
      return await completer.future.timeout(const Duration(seconds: 25));
    } finally {
      await subscription.cancel();
      await service.dispose();
    }
  }
}
