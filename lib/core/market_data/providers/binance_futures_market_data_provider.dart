import 'dart:convert';

import 'package:http/http.dart' as http;

import '../market_data_models.dart';
import '../market_data_provider.dart';

class BinanceFuturesPriceProvider implements MarketBulkPriceProvider {
  @override
  String get id => 'binance_usdt_futures';

  @override
  String get displayName => 'Binance USDⓈ-M Futures';

  MarketPrice _toMarketPrice(Map<String, dynamic> row) {
    final symbol = row['symbol']?.toString().toUpperCase() ?? '';
    final price = double.tryParse(row['lastPrice']?.toString() ?? '');
    if (symbol.isEmpty || price == null || !price.isFinite || price <= 0) {
      throw const FormatException('پاسخ قیمت Binance معتبر نیست.');
    }
    final change = double.tryParse(
      row['priceChangePercent']?.toString() ?? '',
    );
    return MarketPrice(
      symbol: symbol,
      price: price,
      source: id,
      marketType: 'usdt_perpetual',
      timestamp: DateTime.now().toUtc(),
      changePercent: change,
      changePercent24h: change,
      details: row,
    );
  }

  @override
  Future<MarketPrice> fetchPrice(String symbol) async {
    final prices = await fetchPrices({symbol.trim().toUpperCase()});
    final result = prices[symbol.trim().toUpperCase()];
    if (result == null) {
      throw StateError('قیمت ${symbol.toUpperCase()} از Binance دریافت نشد.');
    }
    return result;
  }

  @override
  Future<Map<String, MarketPrice>> fetchPrices(Set<String> symbols) async {
    final requested = symbols
        .map((symbol) => symbol.trim().toUpperCase())
        .where((symbol) => symbol.isNotEmpty)
        .toSet();
    if (requested.isEmpty) return <String, MarketPrice>{};

    // Binance returns the full 24h ticker set in a single request when the
    // symbol parameter is omitted. Filter locally to the selected instruments.
    final uri = Uri.https('fapi.binance.com', '/fapi/v1/ticker/24hr');
    final response = await http.get(uri, headers: const {
      'Accept': 'application/json',
    }).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Binance Futures HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw const FormatException('ساختار پاسخ گروهی Binance معتبر نیست.');
    }

    final result = <String, MarketPrice>{};
    for (final row in decoded.whereType<Map>()) {
      final symbol = row['symbol']?.toString().toUpperCase() ?? '';
      if (requested.contains(symbol)) {
        result[symbol] = _toMarketPrice(Map<String, dynamic>.from(row));
      }
    }
    return result;
  }
}

class BinanceFuturesCandleProvider implements MarketCandleProvider {
  @override
  String get id => 'binance_usdt_futures';

  @override
  String get displayName => 'Binance USDⓈ-M Futures';

  @override
  Future<List<MarketCandle>> fetchCandles({
    required String symbol,
    required String interval,
    int limit = 300,
  }) async {
    final normalized = symbol.trim().toUpperCase();
    final uri = Uri.https('fapi.binance.com', '/fapi/v1/klines', {
      'symbol': normalized,
      'interval': interval,
      'limit': limit.clamp(1, 1500).toString(),
    });
    final response = await http.get(uri, headers: {
      'Accept': 'application/json',
    }).timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      throw Exception('Binance K-Line HTTP ' + response.statusCode.toString());
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw const FormatException('ساختار پاسخ کندل Binance نامعتبر است.');
    }

    return decoded.whereType<List>().where((row) => row.length >= 6).map((row) {
      final timestamp = int.parse(row[0].toString());
      return MarketCandle(
        time: DateTime.fromMillisecondsSinceEpoch(timestamp, isUtc: true),
        open: double.parse(row[1].toString()),
        high: double.parse(row[2].toString()),
        low: double.parse(row[3].toString()),
        close: double.parse(row[4].toString()),
        volume: double.parse(row[5].toString()),
        source: id,
      );
    }).toList(growable: false);
  }
}
