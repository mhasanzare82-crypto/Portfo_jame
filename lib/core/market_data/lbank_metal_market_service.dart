import 'dart:convert';

import 'package:http/http.dart' as http;

/// Public LBank linear-futures market data for the Metals category.
class LBankMetalQuote {
  const LBankMetalQuote({
    required this.symbol,
    required this.lastPrice,
    required this.change24h,
    required this.fundingRate,
  });

  final String symbol;
  final double? lastPrice;

  /// LBank returns price24hPcnt as a ratio (0.01 = 1%).
  final double? change24h;

  /// LBank returns fundingRate as a ratio (0.0001 = 0.01%).
  final double? fundingRate;

  static const Map<String, String> displayNames = {
    'GOLDUSDT': 'طلا',
    'XAUTUSDT': 'تتر گلد',
    'SILVERUSDT': 'نقره',
    'XPTUSDT': 'پلاتین',
    'XPDUSDT': 'پالادیوم',
    'XCUUSDT': 'مس',
    'PAXGUSDT': 'پکس گلد',
    'XNIUSDT': 'نیکل',
    'XALUSDT': 'آلومینیوم',
  };

  String get name => displayNames[symbol] ?? symbol;
}

class LBankMetalMarketService {
  LBankMetalMarketService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  static const String _endpoint =
      'https://openapi.lbank.com/api/v3/market/tickers';

  static const List<String> symbols = [
    'GOLDUSDT',
    'XAUTUSDT',
    'SILVERUSDT',
    'XPTUSDT',
    'XPDUSDT',
    'XCUUSDT',
    'PAXGUSDT',
    'XNIUSDT',
    'XALUSDT',
  ];

  Future<List<LBankMetalQuote>> fetchQuotes() async {
    final timestampNs =
        (DateTime.now().microsecondsSinceEpoch * 1000).toString();

    final response = await _client
        .post(
          Uri.parse(_endpoint),
          headers: {
            'Content-Type': 'application/json',
            'ex-timestamp': timestampNs,
          },
          body: jsonEncode({
            'category': 'linear',
            'symbols': symbols,
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      throw Exception(
        'دریافت اطلاعات فلزات از LBank ناموفق بود '
        '(HTTP ${response.statusCode}).',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['code'] != 200) {
      final message = decoded is Map ? decoded['message'] : null;
      throw Exception(message?.toString() ?? 'پاسخ نامعتبر از LBank');
    }

    final data = decoded['data'];
    final rawList = data is Map ? data['list'] : null;
    if (rawList is! List) {
      throw const FormatException('ساختار پاسخ قیمت‌های LBank معتبر نیست.');
    }

    final bySymbol = <String, LBankMetalQuote>{};
    for (final item in rawList) {
      if (item is! Map) continue;
      final symbol = item['symbol']?.toString().toUpperCase();
      if (symbol == null || !symbols.contains(symbol)) continue;

      bySymbol[symbol] = LBankMetalQuote(
        symbol: symbol,
        lastPrice: _parseNumber(item['lastPrice']),
        change24h: _parseNumber(item['price24hPcnt']),
        fundingRate: _parseNumber(item['fundingRate']),
      );
    }

    return [
      for (final symbol in symbols)
        if (bySymbol.containsKey(symbol)) bySymbol[symbol]!,
    ];
  }

  static double? _parseNumber(dynamic value) {
    if (value == null || value.toString().isEmpty) return null;
    return double.tryParse(value.toString());
  }

  void dispose() {
    _client.close();
  }
}
