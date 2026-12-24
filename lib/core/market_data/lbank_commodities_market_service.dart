import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Discovers commodity futures shown on LBank's official category page and
/// enriches them from the public linear-futures ticker endpoint.
class LBankCommodityAsset {
  const LBankCommodityAsset({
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

class LBankCommoditiesMarketService {
  LBankCommoditiesMarketService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;
  static const _listingUrl =
      'https://www.lbank.com/fa/market/futures/commodities';
  static const _tickersUrl =
      'https://openapi.lbank.com/api/v3/market/tickers-full';

  static const Map<String, String> _names = {
    'GOLDUSDT': 'طلا',
    'SILVERUSDT': 'نقره',
    'NGASUSDT': 'گاز طبیعی',
    'XPTUSDT': 'پلاتین',
    'XPDUSDT': 'پالادیوم',
    'XCUUSDT': 'مس',
    'SOYBEANUSDT': 'سویا',
    'SUGARUSDT': 'شکر',
    'WHEATUSDT': 'گندم',
    'COTTONUSDT': 'پنبه',
    'COCOAUSDT': 'کاکائو',
  };

  Future<List<LBankCommodityAsset>> fetchAssets() async {
    final responses = await Future.wait([
      _client.get(Uri.parse(_listingUrl), headers: const {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        'Accept-Language': 'fa,en-US;q=0.9,en;q=0.8',
      }).timeout(const Duration(seconds: 20)),
      _client.post(Uri.parse(_tickersUrl), headers: const {
        'Content-Type': 'application/json',
      }, body: jsonEncode({'category': 'linear'}))
          .timeout(const Duration(seconds: 20)),
    ]);

    final page = responses[0];
    if (page.statusCode != 200) {
      throw Exception('دریافت فهرست کالاهای LBank ناموفق بود '
          '(HTTP ${page.statusCode}).');
    }
    final tickerResponse = responses[1];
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

    final html = utf8.decode(page.bodyBytes, allowMalformed: true);
    final discovered = <String>{};
    final anchor = RegExp(
      r'''<a\b[^>]*href=["']([^"']+)["'][^>]*>''',
      caseSensitive: false,
    );
    for (final match in anchor.allMatches(html)) {
      final href = Uri.tryParse(match.group(1) ?? '');
      if (href == null) continue;
      final segments = href.pathSegments
          .map((part) => part.toUpperCase())
          .toList();
      for (final segment in segments) {
        final candidate = segment.replaceAll(RegExp(r'[^A-Z0-9]'), '');
        final symbol = candidate.endsWith('USDT')
            ? candidate
            : '${candidate}USDT';
        // Intersect page links with active futures tickers. This excludes
        // navigation links and avoids maintaining a hard-coded symbol list.
        if (tickers.containsKey(symbol)) discovered.add(symbol);
      }
    }

    if (discovered.isEmpty) {
      throw const FormatException(
        'نمادهای کالا از صفحه رسمی LBank استخراج نشدند؛ '
        'ساختار صفحه یا دسترسی شبکه را باید بررسی کرد.',
      );
    }

    final assets = discovered.map((symbol) {
      final ticker = tickers[symbol]!;
      return LBankCommodityAsset(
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
