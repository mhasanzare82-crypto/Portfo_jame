import 'package:http/http.dart' as http;

import 'lbank_category_market_api.dart';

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
        'هیچ قرارداد فعالی در فهرست رسمی کالاهای LBank پیدا نشد.',
      );
    }

    final quotes = await LBankCategoryMarketApi.fetchQuotes(
      _client,
      discovered,
      categoryLabel: 'کالاها',
    );
    final assets = discovered.map((symbol) {
      final quote = quotes[symbol];
      return LBankCommodityAsset(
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
