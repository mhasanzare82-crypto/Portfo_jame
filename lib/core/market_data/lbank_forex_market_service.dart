import 'dart:convert';

import 'package:http/http.dart' as http;

/// Discovers Forex futures from LBank's official category page and joins
/// them with the live linear-contract ticker feed.
class LBankForexAsset {
  const LBankForexAsset({
    required this.symbol,
    required this.name,
    this.price,
    this.change24h,
    this.fundingRate,
  });

  final String symbol;
  final String name;
  final double? price;
  final double? change24h;
  final double? fundingRate;
}

class LBankForexMarketService {
  LBankForexMarketService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;
  static const _listingUrl =
      'https://www.lbank.com/fa/market/futures/forex';
  static const _symbolsUrl =
      'https://openapi.lbank.com/api/v3/market/symbols';
  static const _tickersUrl =
      'https://openapi.lbank.com/api/v3/market/tickers-full';

  Future<List<LBankForexAsset>> fetchAssets() async {
    final pageFuture = _client.get(
      Uri.parse(_listingUrl),
      headers: const {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        'Accept-Language': 'fa,en-US;q=0.9,en;q=0.8',
      },
    ).timeout(const Duration(seconds: 20));

    final symbolsFuture = _client.post(
      Uri.parse(_symbolsUrl),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'category': 'linear'}),
    ).timeout(const Duration(seconds: 20));

    final responses = await Future.wait([pageFuture, symbolsFuture]);
    final page = responses[0];
    final symbolsResponse = responses[1];

    if (page.statusCode != 200) {
      throw Exception('دریافت صفحه Forex از LBank ناموفق بود '
          '(HTTP ${page.statusCode}).');
    }
    if (symbolsResponse.statusCode != 200) {
      throw Exception('دریافت فهرست قراردادهای LBank ناموفق بود '
          '(HTTP ${symbolsResponse.statusCode}).');
    }

    final symbolsJson = jsonDecode(symbolsResponse.body);
    if (symbolsJson is! Map || symbolsJson['code'] != 200) {
      throw const FormatException('پاسخ فهرست قراردادهای LBank معتبر نیست.');
    }
    final rawSymbols = symbolsJson['data'] is Map
        ? symbolsJson['data']['list']
        : null;
    if (rawSymbols is! List) {
      throw const FormatException('فهرست قراردادهای فیوچرز نامعتبر است.');
    }

    final available = <String, String>{};
    for (final item in rawSymbols) {
      if (item is! Map) continue;
      final symbol = (item['symbol'] ?? '').toString().toUpperCase();
      final status = (item['status'] ?? '').toString().toLowerCase();
      if (symbol.endsWith('USDT') &&
          (status.isEmpty || status == 'online') &&
          (item['state'] == null || item['state'].toString() == '1')) {
        final alias = (item['symbolName'] ?? item['baseCoin'] ?? symbol)
            .toString();
        available[symbol] = alias;
      }
    }

    final html = utf8.decode(page.bodyBytes, allowMalformed: true);
    final discovered = <String>{};
    // Intersect symbols actually present in the Forex category page with
    // currently online linear futures contracts.
    for (final symbol in available.keys) {
      final pattern = RegExp(
        '(^|[^A-Z0-9])' + RegExp.escape(symbol) + '([^A-Z0-9]|\$)',
        caseSensitive: false,
      );
      if (pattern.hasMatch(html)) discovered.add(symbol);
    }
    if (discovered.isEmpty) {
      throw const FormatException(
        'نمادهای Forex از صفحه رسمی LBank استخراج نشدند؛ '
        'ممکن است صفحه با JavaScript بارگذاری شود یا ساختار آن تغییر کرده باشد.',
      );
    }

    final tickerResponse = await _client.post(
      Uri.parse(_tickersUrl),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'category': 'linear'}),
    ).timeout(const Duration(seconds: 20));
    if (tickerResponse.statusCode != 200) {
      throw Exception('دریافت قیمت‌های Forex از LBank ناموفق بود '
          '(HTTP ${tickerResponse.statusCode}).');
    }

    final tickerJson = jsonDecode(tickerResponse.body);
    if (tickerJson is! Map || tickerJson['code'] != 200) {
      throw const FormatException('پاسخ API قیمت‌های LBank معتبر نیست.');
    }
    final rawTickers = tickerJson['data'] is Map
        ? tickerJson['data']['list']
        : null;
    if (rawTickers is! List) {
      throw const FormatException('فهرست تیکرهای فیوچرز نامعتبر است.');
    }

    final tickers = <String, Map<String, dynamic>>{};
    for (final item in rawTickers) {
      if (item is! Map) continue;
      final symbol = (item['s'] ?? item['symbol'])?.toString().toUpperCase();
      if (symbol != null) {
        tickers[symbol] = Map<String, dynamic>.from(item);
      }
    }

    final assets = discovered.map((symbol) {
      final ticker = tickers[symbol];
      return LBankForexAsset(
        symbol: symbol,
        name: _displayName(symbol, available[symbol]!),
        price: _number(ticker?['c'] ?? ticker?['lastPrice']),
        change24h: _number(ticker?['p'] ?? ticker?['price24hPcnt']),
        fundingRate: _number(ticker?['f'] ?? ticker?['fundingRate']),
      );
    }).toList()
      ..sort((a, b) => a.symbol.compareTo(b.symbol));
    return assets;
  }

  static String _displayName(String symbol, String alias) {
    final base = symbol.replaceFirst(RegExp(r'USDT$'), '');
    if (base.length == 3 && RegExp(r'^[A-Z]{3}$').hasMatch(base)) {
      return '$base / USDT';
    }
    return alias.isEmpty ? symbol : alias;
  }

  static double? _number(dynamic value) {
    if (value == null || value.toString().isEmpty) return null;
    return double.tryParse(value.toString());
  }

  void dispose() => _client.close();
}
