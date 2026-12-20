import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// A native instrument returned by a market-data source.
class MarketInstrument {
  const MarketInstrument({
    required this.symbol,
    required this.name,
    required this.category,
    required this.marketType,
    this.price,
    this.changePercent,
    this.timestamp,
    this.marketOpen,
  });

  final String symbol;
  final String name;
  final String category;
  final String marketType;
  final double? price;
  final double? changePercent;
  final DateTime? timestamp;
  final bool? marketOpen;
}

/// Source-specific instrument discovery. Symbols are never translated between
/// providers: every identifier is kept in the format expected by its source.
class MarketInstrumentService {
  MarketInstrumentService._();

  static final Map<String, List<MarketInstrument>> _catalogCache = {};
  static List<dynamic>? _binanceInstrumentInfo;
  static const Set<String> _catalogOnlySources = {
    'coinbase_spot', 'kraken_spot', 'deriv_public', 'kucoin_usdt_futures',
  };

  static Future<dynamic> _get(Uri uri) async {
    final response = await http.get(uri, headers: const {
      'Accept': 'application/json',
      'User-Agent': 'PortfoAsli-Terminal/1.0',
    }).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode} from ${uri.host}');
    }
    return jsonDecode(response.body);
  }

  static Map<String, dynamic>? _map(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  static List<dynamic> _rows(dynamic value) {
    if (value is List) return value;
    final map = _map(value);
    if (map == null) return const [];
    for (final key in const ['data', 'result', 'list', 'symbols', 'items']) {
      final nested = map[key];
      if (nested is List) return nested;
      final nestedMap = _map(nested);
      if (nestedMap != null) {
        for (final child in const ['list', 'data', 'symbols', 'items']) {
          if (nestedMap[child] is List) return nestedMap[child] as List;
        }
      }
    }
    return const [];
  }

  static double? _number(dynamic value) {
    final parsed = double.tryParse(value?.toString() ?? '');
    return parsed != null && parsed.isFinite && parsed > 0 ? parsed : null;
  }

  static MarketInstrument _instrument({
    required String symbol,
    String? name,
    String category = 'نامشخص',
    String marketType = 'market',
    double? price,
    double? change,
    bool? marketOpen,
  }) => MarketInstrument(
    symbol: symbol,
    name: name?.trim().isNotEmpty == true ? name!.trim() : symbol,
    category: category,
    marketType: marketType,
    price: price,
    changePercent: change,
    timestamp: price == null ? null : DateTime.now().toUtc(),
    marketOpen: marketOpen,
  );

  static Future<List<MarketInstrument>> fetch(
    String providerId, {bool forceReload = false}
  ) async {
    final cached = _catalogCache[providerId];
    if (!forceReload && cached != null && _catalogOnlySources.contains(providerId)) {
      return cached;
    }
    late final List<MarketInstrument> result;
    switch (providerId) {
      case 'lbank_futures':
        result = await _lbank();
        break;
      case 'binance_usdt_futures':
        result = await _binance(forceReload: forceReload);
        break;
      case 'bybit_linear':
        result = await _bybit();
        break;
      case 'okx_swap':
        result = await _okx();
        break;
      case 'bitget_usdt_futures':
        result = await _bitget();
        break;
      case 'coinbase_spot':
        result = await _coinbase();
        break;
      case 'kraken_spot':
        result = await _kraken();
        break;
      case 'biquote':
        result = await _biquote();
        break;
      case 'deriv_public':
        result = await _deriv();
        break;
      case 'kucoin_usdt_futures':
        result = await _kucoin();
        break;
      default:
        throw ArgumentError('منبع بازار ناشناخته است: $providerId');
    }
    _catalogCache[providerId] = result;
    return result;
  }

  static Future<List<MarketInstrument>> _lbank() async {
    final data = await _get(Uri.https(
      'lbkperp.lbank.com', '/cfd/openApi/v1/pub/marketData',
      {'productGroup': 'SwapU'},
    ));
    final found = <String, MarketInstrument>{};
    void visit(dynamic value) {
      if (value is List) {
        for (final item in value) {
          visit(item);
        }
      } else if (value is Map) {
        final row = _map(value)!;
        final symbol = row['symbol']?.toString().trim().toUpperCase() ?? '';
        if (symbol.isNotEmpty) {
          found[symbol] = _instrument(
            symbol: symbol,
            name: row['symbolName']?.toString(),
            category: 'قراردادهای Swap',
            marketType: 'linear_futures',
            price: _number(row['lastPrice'] ?? row['last'] ?? row['price']),
            change: _number(row['priceChangePercent'] ?? row['changePercent']),
          );
        } else {
          for (final child in row.values) {
            if (child is Map || child is List) visit(child);
          }
        }
      }
    }
    visit(data);
    if (found.isEmpty) throw const FormatException('فهرست نمادهای LBank خالی است.');
    return found.values.toList()..sort((a, b) => a.symbol.compareTo(b.symbol));
  }

  static Future<List<MarketInstrument>> _binance({
    required bool forceReload,
  }) async {
    if (forceReload || _binanceInstrumentInfo == null) {
      final info = _map(await _get(
        Uri.https('fapi.binance.com', '/fapi/v1/exchangeInfo'),
      ));
      _binanceInstrumentInfo = _rows(info?['symbols']);
    }
    final tickerData = await _get(
      Uri.https('fapi.binance.com', '/fapi/v1/ticker/24hr'),
    );
    final tickers = <String, Map<String, dynamic>>{};
    for (final value in _rows(tickerData)) {
      final row = _map(value);
      final symbol = row?['symbol']?.toString() ?? '';
      if (symbol.isNotEmpty && row != null) tickers[symbol] = row;
    }
    final result = <MarketInstrument>[];
    for (final value in _binanceInstrumentInfo ?? const <dynamic>[]) {
      final row = _map(value);
      if (row == null ||
          row['status']?.toString() != 'TRADING' ||
          row['contractType']?.toString() != 'PERPETUAL') continue;
      final symbol = row['symbol']?.toString() ?? '';
      final quote = row['quoteAsset']?.toString() ?? '';
      if (symbol.isEmpty || (quote != 'USDT' && quote != 'USDC')) continue;
      final ticker = tickers[symbol];
      result.add(_instrument(
        symbol: symbol,
        category: 'رمزارز',
        marketType: '${quote.toLowerCase()}_perpetual',
        price: _number(ticker?['lastPrice']),
        change: double.tryParse(ticker?['priceChangePercent']?.toString() ?? ''),
      ));
    }
    if (result.isEmpty) throw const FormatException('فهرست نمادهای Binance خالی است.');
    return result..sort((a, b) => a.symbol.compareTo(b.symbol));
  }

  static Future<List<MarketInstrument>> _bybit() async {
    final data = await _get(Uri.https('api.bybit.com', '/v5/market/tickers',
      {'category': 'linear'}));
    final root = _map(data);
    if (root?['retCode']?.toString() != '0') {
      throw FormatException('Bybit: ${root?['retMsg'] ?? 'پاسخ نامعتبر'}');
    }
    final result = <MarketInstrument>[];
    for (final value in _rows(root?['result'])) {
      final row = _map(value);
      if (row == null) continue;
      final symbol = row['symbol']?.toString() ?? '';
      if (symbol.isEmpty) continue;
      final rawChange = double.tryParse(row['price24hPcnt']?.toString() ?? '');
      result.add(_instrument(
        symbol: symbol,
        category: 'رمزارز',
        marketType: symbol.endsWith('USDC') ? 'usdc_perpetual' : 'usdt_perpetual',
        price: _number(row['lastPrice']),
        change: rawChange == null ? null : rawChange * 100,
      ));
    }
    if (result.isEmpty) throw const FormatException('فهرست نمادهای Bybit خالی است.');
    return result..sort((a, b) => a.symbol.compareTo(b.symbol));
  }

  static Future<List<MarketInstrument>> _okx() async {
    final data = await _get(Uri.https('www.okx.com', '/api/v5/market/tickers',
      {'instType': 'SWAP'}));
    final root = _map(data);
    if (root?['code']?.toString() != '0') {
      throw const FormatException('دریافت فهرست نمادهای OKX ناموفق بود.');
    }
    final result = <MarketInstrument>[];
    for (final value in _rows(root?['data'])) {
      final row = _map(value);
      if (row == null) continue;
      final instId = row['instId']?.toString() ?? '';
      if (!instId.endsWith('-SWAP')) continue;
      final symbol = instId;
      result.add(_instrument(
        symbol: symbol,
        name: instId,
        category: 'رمزارز',
        marketType: instId.split('-').length > 1
            ? '${instId.split('-')[1].toLowerCase()}_swap'
            : 'swap',
        price: _number(row['last']),
      ));
    }
    if (result.isEmpty) throw const FormatException('فهرست نمادهای OKX خالی است.');
    return result..sort((a, b) => a.symbol.compareTo(b.symbol));
  }

  static Future<List<MarketInstrument>> _bitget() async {
    final data = await _get(Uri.https('api.bitget.com',
      '/api/v2/mix/market/tickers', {'productType': 'USDT-FUTURES'}));
    final root = _map(data);
    if (root?['code']?.toString() != '00000') {
      throw const FormatException('دریافت فهرست نمادهای Bitget ناموفق بود.');
    }
    final result = <MarketInstrument>[];
    for (final value in _rows(root?['data'])) {
      final row = _map(value);
      if (row == null) continue;
      final symbol = row['symbol']?.toString() ?? '';
      if (symbol.isEmpty) continue;
      final rawChange = double.tryParse(row['change24h']?.toString() ?? '');
      result.add(_instrument(
        symbol: symbol,
        category: 'رمزارز',
        marketType: 'usdt_perpetual',
        price: _number(row['lastPr']),
        change: rawChange == null ? null : rawChange * 100,
      ));
    }
    if (result.isEmpty) throw const FormatException('فهرست نمادهای Bitget خالی است.');
    return result..sort((a, b) => a.symbol.compareTo(b.symbol));
  }

  static Future<List<MarketInstrument>> _coinbase() async {
    final data = await _get(Uri.https('api.exchange.coinbase.com', '/products'));
    final result = <MarketInstrument>[];
    for (final value in _rows(data)) {
      final row = _map(value);
      if (row == null || row['status']?.toString() != 'online') continue;
      final id = row['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      result.add(_instrument(
        symbol: id,
        name: id,
        category: 'رمزارز',
        marketType: 'spot',
      ));
    }
    if (result.isEmpty) throw const FormatException('فهرست نمادهای Coinbase خالی است.');
    return result..sort((a, b) => a.symbol.compareTo(b.symbol));
  }

  static Future<List<MarketInstrument>> _kraken() async {
    final data = await _get(Uri.https('api.kraken.com', '/0/public/AssetPairs'));
    final root = _map(data);
    if (root == null || (root['error'] is List && (root['error'] as List).isNotEmpty)) {
      throw const FormatException('دریافت فهرست نمادهای Kraken ناموفق بود.');
    }
    final pairs = _map(root['result']) ?? const <String, dynamic>{};
    final result = <MarketInstrument>[];
    for (final entry in pairs.entries) {
      final row = _map(entry.value);
      if (row == null) continue;
      final alt = row['altname']?.toString() ?? entry.key;
      final wsname = row['wsname']?.toString() ?? '';
      if (alt.isEmpty || (row['status'] != null && row['status']?.toString() != 'online')) continue;
      final symbol = alt.toUpperCase();
      result.add(_instrument(
        symbol: symbol,
        name: wsname.isEmpty ? alt : wsname,
        category: 'بازار نقدی',
        marketType: 'spot',
      ));
    }
    if (result.isEmpty) throw const FormatException('فهرست نمادهای Kraken خالی است.');
    return result..sort((a, b) => a.symbol.compareTo(b.symbol));
  }

  static Future<List<MarketInstrument>> _biquote() async {
    final data = await _get(Uri.https('biquote.io', '/api/symbols',
      {'activeOnly': 'true'}));
    final result = <MarketInstrument>[];
    for (final value in _rows(data)) {
      final row = _map(value);
      if (row == null) continue;
      final symbol = row['name']?.toString() ?? row['symbol']?.toString() ?? '';
      if (symbol.isEmpty) continue;
      result.add(_instrument(
        symbol: symbol,
        name: row['description']?.toString(),
        category: row['type']?.toString() ?? 'سایر دارایی‌ها',
        marketType: row['exchange']?.toString() ?? 'provider_feed',
      ));
    }
    if (result.isEmpty) throw const FormatException('فهرست نمادهای BiQuote خالی است.');
    // The provider supports batch quotes. Keep request batches small and
    // bounded so a large catalogue never becomes one oversized URL.
    final quoted = <String, MarketInstrument>{};
    for (var offset = 0; offset < result.length; offset += 80) {
      final batch = result.skip(offset).take(80).toList();
      final uri = Uri.https('biquote.io', '/api/latest',
        <String, List<String>>{'symbols': batch.map((item) => item.symbol).toList()});
      try {
        final latest = await _get(uri);
        for (final value in _rows(latest)) {
          final row = _map(value);
          if (row == null) continue;
          final symbol = row['symbol']?.toString() ?? '';
          final price = _number(row['mid'] ?? row['price'] ?? row['last']);
          MarketInstrument? old;
          for (final candidate in batch) {
            if (candidate.symbol == symbol) {
              old = candidate;
              break;
            }
          }
          if (old != null) {
            quoted[symbol] = _instrument(
              symbol: symbol,
              name: old.name,
              category: old.category,
              marketType: old.marketType,
              price: price,
              change: double.tryParse(row['dayDiffPercent']?.toString() ?? ''),
              marketOpen: row['marketState']?.toString() != 'closed',
            );
          }
        }
      } catch (_) {
        // Retain catalogue rows without a quote; one unavailable batch must
        // not hide every other instrument from the source.
      }
    }
    return result.map((item) => quoted[item.symbol] ?? item).toList();
  }

  static Future<List<MarketInstrument>> _deriv() async {
    final socket = await WebSocket.connect(
      'wss://api.derivws.com/trading/v1/options/ws/public',
    ).timeout(const Duration(seconds: 12));
    try {
      socket.add(jsonEncode({'active_symbols': 'full'}));
      final raw = await socket.first.timeout(const Duration(seconds: 15));
      final decoded = _map(jsonDecode(raw.toString()));
      if (decoded == null || decoded['error'] != null) {
        throw const FormatException('دریافت نمادهای Deriv ناموفق بود.');
      }
      final rows = decoded['active_symbols'];
      if (rows is! List) throw const FormatException('فهرست نمادهای Deriv نامعتبر است.');
      final result = <MarketInstrument>[];
      for (final value in rows) {
        final row = _map(value);
        if (row == null) continue;
        final symbol = row['symbol']?.toString() ?? '';
        if (symbol.isEmpty) continue;
        result.add(_instrument(
          symbol: symbol,
          name: row['display_name']?.toString(),
          category: row['market_display_name']?.toString() ??
              row['market']?.toString() ?? 'سایر دارایی‌ها',
          marketType: 'deriv_market',
          marketOpen: row['exchange_is_open'] == 1 ||
              row['exchange_is_open'] == true,
        ));
      }
      if (result.isEmpty) throw const FormatException('فهرست نمادهای Deriv خالی است.');
      return result..sort((a, b) => a.symbol.compareTo(b.symbol));
    } finally {
      await socket.close();
    }
  }

  static Future<List<MarketInstrument>> _kucoin() async {
    final data = await _get(Uri.https('api-futures.kucoin.com',
      '/api/v1/contracts/active'));
    final root = _map(data);
    final rows = _rows(root?['data']);
    if (root?['code']?.toString() != '200000') {
      throw const FormatException('دریافت فهرست نمادهای KuCoin ناموفق بود.');
    }
    final result = <MarketInstrument>[];
    for (final value in rows) {
      final row = _map(value);
      if (row == null) continue;
      final contract = row['symbol']?.toString() ?? '';
      if (!contract.endsWith('USDTM')) continue;
      var base = contract.substring(0, contract.length - 5);
      if (base == 'XBT') base = 'BTC';
      final symbol = '${base}USDT';
      result.add(_instrument(
        symbol: symbol,
        name: contract,
        category: 'رمزارز',
        marketType: 'usdt_perpetual',
      ));
    }
    if (result.isEmpty) throw const FormatException('فهرست نمادهای KuCoin خالی است.');
    return result..sort((a, b) => a.symbol.compareTo(b.symbol));
  }
}
