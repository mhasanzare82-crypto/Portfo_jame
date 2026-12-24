import 'package:http/http.dart' as http;

import 'lbank_category_market_api.dart';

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

  Future<List<LBankForexAsset>> fetchAssets() async {
    final page = await LBankCategoryMarketApi.fetchListingPage(
      _client,
      Uri.parse(_listingUrl),
    );
    final liveSymbols =
        await LBankCategoryMarketApi.fetchLiveLinearSymbols(_client);
    final discovered = LBankCategoryMarketApi.symbolsMentionedIn(
      [page],
      liveSymbols,
    );
    if (discovered.isEmpty) {
      throw const FormatException(
        'هیچ جفت‌ارز فعالی در فهرست رسمی Forex پیدا نشد. '
        'صفحه دسته‌بندی LBank ممکن است ساختار یا محتوای خود را تغییر داده باشد.',
      );
    }

    final quotes = await LBankCategoryMarketApi.fetchQuotes(
      _client,
      discovered,
      categoryLabel: 'فارکس',
    );
    final assets = discovered.map((symbol) {
      final quote = quotes[symbol];
      final base = symbol.substring(0, symbol.length - 4);
      final name = base.length == 3
          ? '$base / USDT'
          : base;
      return LBankForexAsset(
        symbol: symbol,
        name: name,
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
