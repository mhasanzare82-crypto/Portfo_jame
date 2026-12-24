import 'dart:convert';

import 'package:http/http.dart' as http;

/// Discovers index contracts from LBank's official category listing and
/// joins them to the live public linear-futures ticker feed.
class LBankIndexAsset {
  const LBankIndexAsset({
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

class LBankIndicesMarketService {
  LBankIndicesMarketService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;
  static const _listingUrl =
      'https://www.lbank.com/fa/market/futures/indices';
  static const _tickersUrl =
      'https://openapi.lbank.com/api/v3/market/tickers-full';

  static const Map<String, String> _names = {
    'NAS100USDT': 'نزدک ۱۰۰',
    'SPX500USDT': 'اس‌اندپی ۵۰۰',
    'US30USDT': 'داوجونز ۳۰',
    'US2000USDT': 'راسل ۲۰۰۰',
    'UK100USDT': 'فوتسی ۱۰۰',
    'AUS200USDT': 'ASX 200 استرالیا',
    'JPN225USDT': 'نیکی ۲۲۵ ژاپن',
    'HK50USDT': 'هنگ‌سنگ ۵۰',
    'HSCHKDUSDT': 'شاخص هنگ‌کنگ',
    'TW88USDT': 'شاخص تایوان',
    'VIXUSDT': 'شاخص نوسان VIX',
    'INDEXUSDT': 'شاخص INDEX',
  };

  Future<List<LBankIndexAsset>> fetchAssets() async {
    final pageResponses = await Future.wait(
      List.generate(3, (index) {
        final pageUri = Uri.parse(_listingUrl).replace(
          queryParameters: index == 0 ? null : {'page': '${index + 1}'},
        );
        return _client.get(pageUri, headers: const {
          'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
          'Accept-Language': 'fa,en-US;q=0.9,en;q=0.8',
        }).timeout(const Duration(seconds: 20));
      }),
    );
    for (var index = 0; index < pageResponses.length; index++) {
      if (pageResponses[index].statusCode != 200) {
        throw Exception('دریافت صفحه ${index + 1} شاخص‌های LBank ناموفق بود '
            '(HTTP ${pageResponses[index].statusCode}).');
      }
    }
    final tickerResponse = await _client.post(
      Uri.parse(_tickersUrl),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'category': 'linear'}),
    ).timeout(const Duration(seconds: 20));
    if (tickerResponse.statusCode != 200) {
      throw Exception('دریافت قیمت‌های فیوچرز LBank ناموفق بود '
          '(HTTP ${tickerResponse.statusCode}).');
    }

    final tickerJson = jsonDecode(tickerResponse.body);
    if (tickerJson is! Map || tickerJson['code'] != 200) {
      throw const FormatException('پاسخ API قیمت‌های LBank معتبر نیست.');
    }
    final rawList = tickerJson['data'] is Map
        ? tickerJson['data']['list']
        : null;
    if (rawList is! List) {
      throw const FormatException('فهرست تیکرهای فیوچرز نامعتبر است.');
    }

    final tickers = <String, Map<String, dynamic>>{};
    for (final item in rawList) {
      if (item is! Map) continue;
      final symbol = (item['s'] ?? item['symbol'])?.toString().toUpperCase();
      if (symbol != null && symbol.endsWith('USDT')) {
        tickers[symbol] = Map<String, dynamic>.from(item);
      }
    }

    final html = pageResponses\n        .map((page) => utf8.decode(page.bodyBytes, allowMalformed: true))\n        .join('\\n');
    final discovered = <String>{};
    // Intersect symbols actually present in the official index page with
    // currently active linear contracts; no static contract list is used.
    for (final symbol in tickers.keys) {
      final pattern = RegExp(
        '(^|[^A-Z0-9])' + RegExp.escape(symbol) + '([^A-Z0-9]|$)',
        caseSensitive: false,
      );
      if (pattern.hasMatch(html)) discovered.add(symbol);
    }

    if (discovered.isEmpty) {
      throw const FormatException(
        'نمادهای شاخص از صفحه رسمی LBank استخراج نشدند؛ '
        'ساختار صفحه یا دسترسی شبکه را باید بررسی کرد.',
      );
    }

    final assets = discovered.map((symbol) {
      final ticker = tickers[symbol]!;
      return LBankIndexAsset(
        symbol: symbol,
        name: _names[symbol] ?? symbol.replaceFirst('USDT', ''),
        price: _number(ticker['c'] ?? ticker['lastPrice']),
        change24h: _number(ticker['p'] ?? ticker['price24hPcnt']),
        fundingRate: _number(ticker['f'] ?? ticker['fundingRate']),
      );
    }).toList()
      ..sort((a, b) => a.symbol.compareTo(b.symbol));
    return assets;
  }

  static double? _number(dynamic value) {
    if (value == null || value.toString().isEmpty) return null;
    return double.tryParse(value.toString());
  }

  void dispose() => _client.close();
}
