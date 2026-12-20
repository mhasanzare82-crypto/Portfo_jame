import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Retrieves the instruments actually published by each exchange.
/// Results are normalized only for display; exchange-native identifiers are kept.
class MarketSymbolRegistry {
  MarketSymbolRegistry._();

  static Future<List<String>> fetch(String sourceId) async {
    switch (sourceId) {
      case 'lbank_futures':
        return _lbank();
      case 'binance_usdt_futures':
        return _binance();
      case 'bybit_linear':
        return _bybit();
      case 'okx_swap':
        return _okx();
      case 'bitget_usdt_futures':
        return _bitget();
      case 'coinbase_spot':
        return _coinbase();
      case 'kraken_spot':
        return _kraken();
      case 'kucoin_usdt_futures':
        return _kucoin();
      case 'deriv_public':
        return _deriv();
      case 'biquote':
        throw UnsupportedError(
          'این منبع API عمومی مستندشده‌ای برای فهرست کامل نمادها ارائه نمی‌کند.',
        );
      default:
        throw ArgumentError('Unknown market source: $sourceId');
    }
  }

  static Future<dynamic> _get(Uri uri) async {
    final response = await http.get(uri, headers: const {
      'Accept': 'application/json',
      'User-Agent': 'PortfoAsli-Terminal/1.0',
    }).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode} from ${uri.host}');
    }
    return jsonDecode(response.body);
  }

  static List<String> _unique(Iterable<dynamic> values) {
    final result = <String>{};
    for (final value in values) {
      final symbol = value?.toString().trim().toUpperCase() ?? '';
      if (symbol.isNotEmpty) result.add(symbol);
    }
    final list = result.toList()..sort();
    return list;
  }

  static Future<List<String>> _lbank() async {
    final data = await _get(Uri.https(
      'lbkperp.lbank.com',
      '/cfd/openApi/v1/pub/marketData',
      {'productGroup': 'SwapU'},
    ));
    final values = <dynamic>[];
    void walk(dynamic node) {
      if (node is List) {
        for (final item in node) {
          if (item is Map && item['symbol'] != null) {
            values.add(item['symbol']);
          } else {
            walk(item);
          }
        }
      } else if (node is Map) {
        if (node['symbol'] != null) values.add(node['symbol']);
        for (final entry in node.entries) {
          if (entry.value is Map || entry.value is List) walk(entry.value);
        }
      }
    }
    walk(data);
    final symbols = _unique(values);
    if (symbols.isEmpty) throw const FormatException('LBank returned no instruments');
    return symbols;
  }

  static Future<List<String>> _binance() async {
    final data = await _get(Uri.https('fapi.binance.com', '/fapi/v1/exchangeInfo'));
    if (data is! Map || data['symbols'] is! List) {
      throw const FormatException('Invalid Binance exchangeInfo response');
    }
    return _unique((data['symbols'] as List).whereType<Map>()
        .where((row) => row['status'] == 'TRADING' &&
            row['quoteAsset'] == 'USDT' && row['contractType'] == 'PERPETUAL')
        .map((row) => row['symbol']));
  }

  static Future<List<String>> _bybit() async {
    final symbols = <String>[];
    String? cursor;
    for (var page = 0; page < 10; page++) {
      final query = <String, String>{'category': 'linear', 'limit': '1000'};
      if (cursor != null && cursor.isNotEmpty) query['cursor'] = cursor;
      final data = await _get(Uri.https('api.bybit.com', '/v5/market/instruments-info', query));
      if (data is! Map || data['retCode']?.toString() != '0' ||
          data['result'] is! Map || data['result']['list'] is! List) {
        throw const FormatException('Invalid Bybit instruments response');
      }
      final result = data['result'] as Map;
      symbols.addAll((result['list'] as List).whereType<Map>()
          .where((row) => row['status'] == 'Trading' && row['quoteCoin'] == 'USDT')
          .map((row) => row['symbol']));
      cursor = result['nextPageCursor']?.toString();
      if (cursor == null || cursor.isEmpty) break;
    }
    return _unique(symbols);
  }

  static Future<List<String>> _okx() async {
    final data = await _get(Uri.https('www.okx.com', '/api/v5/public/instruments', {'instType': 'SWAP'}));
    if (data is! Map || data['code']?.toString() != '0' || data['data'] is! List) {
      throw const FormatException('Invalid OKX instruments response');
    }
    return _unique((data['data'] as List).whereType<Map>()
        .where((row) => row['state'] == 'live' && row['settleCcy'] == 'USDT')
        .map((row) => (row['instId']?.toString() ?? '').replaceAll('-', '')));
  }

  static Future<List<String>> _bitget() async {
    final data = await _get(Uri.https('api.bitget.com', '/api/v2/mix/market/contracts',
        {'productType': 'USDT-FUTURES'}));
    if (data is! Map || data['code']?.toString() != '00000' || data['data'] is! List) {
      throw const FormatException('Invalid Bitget contracts response');
    }
    return _unique((data['data'] as List).whereType<Map>()
        .where((row) => row['symbolStatus'] == 'normal')
        .map((row) => row['symbol']));
  }

  static Future<List<String>> _coinbase() async {
    final data = await _get(Uri.https('api.exchange.coinbase.com', '/products'));
    if (data is! List) throw const FormatException('Invalid Coinbase products response');
    return _unique(data.whereType<Map>()
        .where((row) => row['status'] == 'online' && row['quote_currency'] == 'USDT')
        .map((row) => '${row['base_currency']}${row['quote_currency']}'));
  }

  static Future<List<String>> _kraken() async {
    final data = await _get(Uri.https('api.kraken.com', '/0/public/AssetPairs'));
    if (data is! Map || data['error'] is! List ||
        (data['error'] as List).isNotEmpty || data['result'] is! Map) {
      throw const FormatException('Invalid Kraken AssetPairs response');
    }
    return _unique((data['result'] as Map).values.whereType<Map>()
        .where((row) => row['quote'] == 'USDT' && row['status'] != 'cancel_only')
        .map((row) => row['wsname']?.toString().replaceAll('/', '') ?? row['altname']));
  }

  static Future<List<String>> _kucoin() async {
    final data = await _get(Uri.https('api-futures.kucoin.com', '/api/v1/contracts/active'));
    if (data is! Map || data['code']?.toString() != '200000' || data['data'] is! List) {
      throw const FormatException('Invalid KuCoin active contracts response');
    }
    return _unique((data['data'] as List).whereType<Map>()
        .where((row) => row['quoteCurrency'] == 'USDT' && row['status'] == 'Open')
        .map((row) => row['symbol']?.toString().replaceAll('-', '')));
  }

  static Future<List<String>> _deriv() async {
    final socket = await WebSocket.connect(
      'wss://api.derivws.com/trading/v1/options/ws/public',
    ).timeout(const Duration(seconds: 12));
    try {
      socket.add(jsonEncode({'active_symbols': 'brief', 'product_type': 'basic'}));
      final raw = await socket.first.timeout(const Duration(seconds: 20));
      final data = jsonDecode(raw.toString());
      if (data is! Map || data['error'] != null || data['active_symbols'] is! List) {
        throw const FormatException('Invalid Deriv active-symbols response');
      }
      return _unique((data['active_symbols'] as List).whereType<Map>()
          .map((row) => row['symbol']));
    } finally {
      await socket.close();
    }
  }
}
