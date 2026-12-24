import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Shared LBank linear-futures transport. Category discovery is kept separate
/// from quote retrieval; quote payloads use the same endpoint and schema as
/// the working Metals integration.
class LBankLinearQuote {
  const LBankLinearQuote({
    required this.symbol,
    this.lastPrice,
    this.change24h,
    this.fundingRate,
  });

  final String symbol;
  final double? lastPrice;
  final double? change24h;
  final double? fundingRate;
}

class LBankCategoryMarketApi {
  static const _tickerListEndpoint =
      'https://openapi.lbank.com/api/v3/market/tickers-full';
  static const _quotesEndpoint =
      'https://openapi.lbank.com/api/v3/market/tickers';

  static Map<String, String> get _browserHeaders => const {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        'Accept-Language': 'fa,en-US;q=0.9,en;q=0.8',
      };

  static Map<String, String> _apiHeaders() => {
        'Content-Type': 'application/json',
        'ex-timestamp':
            (DateTime.now().microsecondsSinceEpoch * 1000).toString(),
      };

  static Future<String> fetchListingPage(
    http.Client client,
    Uri uri, {
    int attempts = 3,
  }) async {
    Object? lastError;
    for (var attempt = 1; attempt <= attempts; attempt++) {
      try {
        final response = await client
            .get(uri, headers: _browserHeaders)
            .timeout(const Duration(seconds: 20));
        if (response.statusCode != 200) {
          throw HttpException(
            'HTTP ${response.statusCode} while loading ${uri.path}',
          );
        }
        return utf8.decode(response.bodyBytes, allowMalformed: true);
      } catch (error) {
        lastError = error;
        if (attempt < attempts) {
          await Future<void>.delayed(
            Duration(milliseconds: 350 * attempt),
          );
        }
      }
    }
    throw Exception(
      'دریافت صفحه بازار LBank پس از $attempts تلاش ناموفق بود: $lastError',
    );
  }

  /// Reads the exchange's active linear ticker universe. This endpoint is
  /// used only to identify valid live symbols, not as the final quote format.
  static Future<Set<String>> fetchLiveLinearSymbols(
    http.Client client,
  ) async {
    final response = await client
        .post(
          Uri.parse(_tickerListEndpoint),
          headers: _apiHeaders(),
          body: jsonEncode({'category': 'linear'}),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception(
        'دریافت فهرست قراردادهای فعال LBank ناموفق بود '
        '(HTTP ${response.statusCode}).',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['code']?.toString() != '200') {
      final message = decoded is Map ? decoded['message'] : null;
      throw FormatException(
        'پاسخ فهرست قراردادهای فعال LBank نامعتبر است'
        '${message == null ? '' : ': $message'}',
      );
    }
    final data = decoded['data'];
    final rows = data is Map ? data['list'] : null;
    if (rows is! List) {
      throw const FormatException(
        'ساختار فهرست قراردادهای فعال LBank معتبر نیست.',
      );
    }

    final symbols = <String>{};
    for (final row in rows) {
      if (row is! Map) continue;
      final symbol =
          (row['s'] ?? row['symbol'])?.toString().trim().toUpperCase();
      if (symbol != null &&
          symbol.endsWith('USDT') &&
          symbol.length > 4) {
        symbols.add(symbol);
      }
    }
    if (symbols.isEmpty) {
      throw const FormatException(
        'هیچ قرارداد خطی فعالی از LBank دریافت نشد.',
      );
    }
    return symbols;
  }

  /// Requests selected contracts using the exact /market/tickers request and
  /// response shape used by the Metals service.
  static Future<Map<String, LBankLinearQuote>> fetchQuotes(
    http.Client client,
    Iterable<String> symbols, {
    required String categoryLabel,
  }) async {
    final requested = symbols.toSet().toList()..sort();
    if (requested.isEmpty) {
      throw FormatException('نمادی برای دریافت قیمت $categoryLabel پیدا نشد.');
    }

    final response = await client
        .post(
          Uri.parse(_quotesEndpoint),
          headers: _apiHeaders(),
          body: jsonEncode({
            'category': 'linear',
            'symbols': requested,
          }),
        )
        .timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      throw Exception(
        'دریافت قیمت $categoryLabel از LBank ناموفق بود '
        '(HTTP ${response.statusCode}).',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['code']?.toString() != '200') {
      final message = decoded is Map ? decoded['message'] : null;
      throw FormatException(
        'پاسخ قیمت $categoryLabel از LBank نامعتبر است'
        '${message == null ? '' : ': $message'}',
      );
    }
    final data = decoded['data'];
    final rows = data is Map ? data['list'] : null;
    if (rows is! List) {
      throw FormatException(
        'ساختار پاسخ قیمت $categoryLabel از LBank معتبر نیست.',
      );
    }

    final result = <String, LBankLinearQuote>{};
    for (final row in rows) {
      if (row is! Map) continue;
      final symbol = row['symbol']?.toString().trim().toUpperCase();
      if (symbol == null || !requested.contains(symbol)) continue;
      result[symbol] = LBankLinearQuote(
        symbol: symbol,
        lastPrice: _number(row['lastPrice']),
        change24h: _number(row['price24hPcnt']),
        fundingRate: _number(row['fundingRate']),
      );
    }
    return result;
  }

  static Set<String> symbolsMentionedIn(
    Iterable<String> pages,
    Set<String> liveSymbols,
  ) {
    final combined = pages.join('\n').toUpperCase();
    return liveSymbols.where((symbol) {
      final pattern = RegExp(
        r'(^|[^A-Z0-9])' + RegExp.escape(symbol) + r'([^A-Z0-9]|$)',
      );
      return pattern.hasMatch(combined);
    }).toSet();
  }

  static double? _number(dynamic value) {
    if (value == null || value.toString().trim().isEmpty) return null;
    return double.tryParse(value.toString());
  }
}
})',
      );
      return pattern.hasMatch(combined);
    }).toSet();
  }

  static double? _number(dynamic value) {
    if (value == null || value.toString().trim().isEmpty) return null;
    return double.tryParse(value.toString());
  }
}
