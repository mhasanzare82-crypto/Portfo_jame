import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Discovers the current Stocks futures contracts from all 14 LBank listing
/// pages, then enriches them with the public linear-futures ticker feed.
class LBankStockAsset {
  const LBankStockAsset({
    required this.symbol,
    required this.name,
    required this.description,
    this.price,
    this.change24h,
    this.fundingRate,
  });

  final String symbol;
  final String name;
  final String description;
  final double? price;
  final double? change24h;
  final double? fundingRate;

  LBankStockAsset withTicker(Map<String, dynamic> ticker) {
    return LBankStockAsset(
      symbol: symbol,
      name: name,
      description: description,
      price: _number(ticker['c'] ?? ticker['lastPrice']),
      change24h: _number(ticker['p'] ?? ticker['price24hPcnt']),
      fundingRate: _number(ticker['f'] ?? ticker['fundingRate']),
    );
  }

  static double? _number(dynamic value) {
    if (value == null || value.toString().isEmpty) return null;
    return double.tryParse(value.toString());
  }
}

class LBankStocksMarketService {
  LBankStocksMarketService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;
  static const _base = 'https://www.lbank.com/fa/market/futures/stocks';
  static const _tickersEndpoint =
      'https://openapi.lbank.com/api/v3/market/tickers-full';

  Future<List<LBankStockAsset>> fetchAssets() async {
    final pages = await Future.wait(
      List.generate(14, (index) => _fetchListingPage(index + 1)),
    );

    final discovered = <String, LBankStockAsset>{};
    for (final html in pages) {
      for (final asset in _parseListing(html)) {
        discovered.putIfAbsent(asset.symbol, () => asset);
      }
    }
    if (discovered.isEmpty) {
      throw const FormatException(
        'فهرست نمادهای Stocks از صفحات LBank استخراج نشد؛ '
        'ممکن است ساختار صفحه تغییر کرده یا دسترسی مسدود شده باشد.',
      );
    }

    final tickers = await _fetchAllLinearTickers();
    return discovered.values.map((asset) {
      final ticker = tickers[asset.symbol];
      return ticker == null ? asset : asset.withTicker(ticker);
    }).toList()
      ..sort((a, b) => a.symbol.compareTo(b.symbol));
  }

  Future<String> _fetchListingPage(int page) async {
    final uri = Uri.parse(_base).replace(
      queryParameters: page == 1 ? null : {'page': '$page'},
    );
    final response = await _client.get(uri, headers: const {
      'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
      'Accept-Language': 'fa,en-US;q=0.9,en;q=0.8',
    }).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('دریافت صفحه $page بازار سهام ناموفق بود '
          '(HTTP ${response.statusCode}).');
    }
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  List<LBankStockAsset> _parseListing(String html) {
    final results = <LBankStockAsset>[];
    // LBank renders each market row as an anchor whose text contains the
    // contract ticker and a perpetual-contract marker.
    final anchorPattern = RegExp(
      r'<a\\b([^>]*href=["\']([^"\']+)["\'][^>]*)>([\\s\\S]*?)</a>',
      caseSensitive: false,
    );
    for (final match in anchorPattern.allMatches(html)) {
      final href = match.group(2) ?? '';
      final rawText = _stripHtml(match.group(3) ?? '');
      final symbol = _symbolFrom(href, rawText);
      if (symbol == null) continue;
      final description = _descriptionFor(html, match.start, match.end);
      results.add(LBankStockAsset(
        symbol: symbol,
        name: _cleanName(rawText, symbol),
        description: description,
      ));
    }

    // Some page versions expose symbols in structured JSON instead of links.
    if (results.isEmpty) {
      final jsonSymbol = RegExp(
        r'"(?:symbol|baseCoin|contractCode)"\\s*:\\s*"([A-Z][A-Z0-9]{1,19})"',
      );
      for (final match in jsonSymbol.allMatches(html)) {
        final symbol = match.group(1)!;
        if (_looksLikeStockSymbol(symbol)) {
          results.add(LBankStockAsset(
            symbol: symbol,
            name: symbol,
            description: '',
          ));
        }
      }
    }
    return results;
  }

  String _stripHtml(String value) => value
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&#39;', "'")
      .replaceAll('&quot;', '"')
      .replaceAll(RegExp(r'\\s+'), ' ')
      .trim();

  String? _symbolFrom(String href, String text) {
    final candidates = <String>[
      ...RegExp(r'/([A-Z][A-Z0-9]{1,19})(?:[-_]?USDT)?(?:[/?#]|$)')
          .allMatches(href.toUpperCase())
          .map((m) => m.group(1)!),
      ...RegExp(r'\\b([A-Z][A-Z0-9]{1,14})\\s*(?:پرپ|PERP)')
          .allMatches(text.toUpperCase())
          .map((m) => m.group(1)!),
    ];
    for (final candidate in candidates) {
      if (_looksLikeStockSymbol(candidate)) return candidate;
    }
    return null;
  }

  bool _looksLikeStockSymbol(String value) {
    const excluded = {
      'USDT', 'PERP', 'HTTPS', 'HTTP', 'MARKET', 'FUTURES', 'STOCKS',
      'LOGIN', 'IMAGE', 'TRADE', 'PAGE', 'L BANK',
    };
    return value.length >= 2 &&
        value.length <= 14 &&
        !excluded.contains(value) &&
        RegExp(r'^[A-Z][A-Z0-9]*$').hasMatch(value);
  }

  String _cleanName(String text, String symbol) {
    final cleaned = text.replaceAll(RegExp(r'\\bPERP\\b|پرپ', caseSensitive: false), '')
        .replaceAll(symbol, '')
        .trim();
    return cleaned.isEmpty ? symbol : cleaned;
  }

  String _descriptionFor(String html, int start, int end) {
    final from = start > 1200 ? start - 1200 : 0;
    final to = end + 1200 < html.length ? end + 1200 : html.length;
    final nearby = _stripHtml(html.substring(from, to));
    return nearby.length > 240 ? nearby.substring(0, 240) : nearby;
  }

  Future<Map<String, Map<String, dynamic>>> _fetchAllLinearTickers() async {
    final timestampNs =
        (DateTime.now().microsecondsSinceEpoch * 1000).toString();
    final response = await _client.post(
      Uri.parse(_tickersEndpoint),
      headers: {
        'Content-Type': 'application/json',
        'ex-timestamp': timestampNs,
      },
      body: jsonEncode({'category': 'linear'}),
    ).timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      throw Exception('دریافت قیمت‌های فیوچرز LBank ناموفق بود '
          '(HTTP ${response.statusCode}).');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['code'] != 200) {
      throw const FormatException('پاسخ API قیمت‌های LBank معتبر نیست.');
    }
    final data = decoded['data'];
    final list = data is Map ? data['list'] : null;
    if (list is! List) {
      throw const FormatException('فهرست قیمت‌های فیوچرز خالی یا نامعتبر است.');
    }
    final result = <String, Map<String, dynamic>>{};
    for (final item in list) {
      if (item is! Map) continue;
      final symbol = (item['s'] ?? item['symbol'])?.toString().toUpperCase();
      if (symbol != null) {
        result[symbol] = Map<String, dynamic>.from(item);
      }
    }
    return result;
  }

  void dispose() => _client.close();
}
