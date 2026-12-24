import 'package:http/http.dart' as http;

import 'lbank_category_market_api.dart';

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
    // Fetch pages one at a time. Concurrent requests were resetting the
    // connection on LBank page 2 and could discard the entire category.
    final pages = <String>[];
    for (var page = 1; page <= 3; page++) {
      final uri = Uri.parse(_listingUrl).replace(
        queryParameters: page == 1 ? null : {'page': '$page'},
      );
      pages.add(await LBankCategoryMarketApi.fetchListingPage(_client, uri));
    }

    final liveSymbols =
        await LBankCategoryMarketApi.fetchLiveLinearSymbols(_client);
    final discovered =
        LBankCategoryMarketApi.symbolsMentionedIn(pages, liveSymbols);
    if (discovered.isEmpty) {
      throw const FormatException(
        'هیچ قرارداد فعالی در صفحات رسمی شاخص‌های LBank پیدا نشد.',
      );
    }

    final quotes = await LBankCategoryMarketApi.fetchQuotes(
      _client,
      discovered,
      categoryLabel: 'شاخص‌ها',
    );
    final assets = discovered.map((symbol) {
      final quote = quotes[symbol];
      return LBankIndexAsset(
        symbol: symbol,
        name: _names[symbol] ?? symbol.substring(0, symbol.length - 4),
        price: quote?.lastPrice,
        change24h: quote?.change24h,
        fundingRate: quote?.fundingRate,
      );
    }).toList()
      ..sort((a, b) => a.symbol.compareTo(b.symbol));
    return assets;
  }

  void dispose() => _client.close();
}
