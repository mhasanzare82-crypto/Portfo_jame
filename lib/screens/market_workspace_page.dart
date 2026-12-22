import 'dart:async';

import 'package:flutter/material.dart';

import '../core/market_data/market_data_models.dart';
import '../core/market_data/market_data_registry.dart';
import '../core/market_data/market_data_provider.dart';
import '../core/market_data/market_symbol_registry.dart';
import '../widgets/lbank_candlestick_chart.dart';

/// Market workspace shown inside Market > Market.
class MarketWorkspacePage extends StatefulWidget {
  const MarketWorkspacePage({super.key});

  @override
  State<MarketWorkspacePage> createState() => _MarketWorkspacePageState();
}

class _MarketWorkspacePageState extends State<MarketWorkspacePage> {
  int? _selectedSection;

  Widget _sectionCard({
    required IconData icon,
    required String title,
    required String description,
    required int section,
  }) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _selectedSection = section),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          child: Row(
            children: [
              Icon(icon, size: 30, color: theme.colorScheme.primary),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(description, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final section = _selectedSection;
    if (section == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionCard(
            icon: Icons.price_change_outlined,
            title: 'قیمت‌ها',
            description: 'قیمت لحظه‌ای، کنترل به‌روزرسانی و نمادهای منابع',
            section: 0,
          ),
          _sectionCard(
            icon: Icons.show_chart,
            title: 'نمودار',
            description: 'نمایش نمودار بازار و انتخاب نماد',
            section: 1,
          ),
        ],
      );
    }

    return Column(
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => setState(() => _selectedSection = null),
            icon: const Icon(Icons.arrow_back),
            label: const Text('بازگشت به بخش‌های مارکت'),
          ),
        ),
        Expanded(
          child: section == 0
              ? const _MarketPricesTab()
              : const _MarketChartTab(),
        ),
      ],
    );
  }
}

class _MarketPricesTab extends StatefulWidget {
  const _MarketPricesTab();

  @override
  State<_MarketPricesTab> createState() => _MarketPricesTabState();
}

class _MarketPricesTabState extends State<_MarketPricesTab> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _refreshValueController =
      TextEditingController(text: '3');

  String _sourceId = 'lbank_futures';
  String _refreshUnit = 's';
  Timer? _timer;
  bool _loadingSymbols = false;
  bool _refreshingPrices = false;
  List<String> _symbols = const [];
  String? _sourceError;
  int _requestGeneration = 0;
  final Map<String, Future<MarketPrice>> _priceRequests = {};
  Future<Map<String, MarketPrice>>? _bulkPriceRequest;

  List<MarketPriceProvider> get _providers => MarketDataRegistry.priceProviders;
  MarketPriceProvider get _provider =>
      MarketDataRegistry.priceById(_sourceId)!;

  Duration get _refreshDuration {
    final value = int.tryParse(_refreshValueController.text.trim()) ?? 3;
    final bounded = value.clamp(1, 1440).toInt();
    return _refreshUnit == 'm'
        ? Duration(minutes: bounded)
        : Duration(seconds: bounded);
  }

  List<String> get _visibleSymbols {
    final query = _searchController.text.trim().toUpperCase();
    if (query.isEmpty) return _symbols;
    return _symbols.where((symbol) => symbol.contains(query)).toList();
  }

  @override
  void initState() {
    super.initState();
    _loadingSymbols = true;
    Future<void>.microtask(_loadSourceSymbols);
    _restartTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchController.dispose();
    _refreshValueController.dispose();
    super.dispose();
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(_refreshDuration, (_) => _refreshPrices());
  }

  void _applyRefreshSettings() {
    final value = int.tryParse(_refreshValueController.text.trim());
    if (value == null || value < 1 || value > 1440) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('عدد فاصله باید بین ۱ تا ۱۴۴۰ باشد.')),
      );
      return;
    }
    _restartTimer();
  }

  Future<void> _loadSourceSymbols() async {
    final generation = ++_requestGeneration;
    setState(() {
      _loadingSymbols = true;
      _sourceError = null;
      _symbols = const [];
      _priceRequests.clear();
      _bulkPriceRequest = null;
    });
    try {
      final symbols = await MarketSymbolRegistry.fetch(_sourceId);
      if (!mounted || generation != _requestGeneration) return;
      setState(() => _symbols = symbols);
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() => _sourceError = error.toString());
    } finally {
      if (mounted && generation == _requestGeneration) {
        setState(() => _loadingSymbols = false);
      }
    }
  }

  void _selectSource(String sourceId) {
    if (sourceId == _sourceId) return;
    setState(() {
      _sourceId = sourceId;
      _symbols = const [];
      _sourceError = null;
      _priceRequests.clear();
    });
    _loadSourceSymbols();
  }

  Future<MarketPrice> _priceFor(String symbol) {
    final provider = _provider;
    if (provider is MarketBulkPriceProvider) {
      _bulkPriceRequest ??= provider.fetchPrices(_symbols.toSet());
      return _bulkPriceRequest!.then((prices) {
        final price = prices[symbol];
        if (price == null) {
          throw StateError('قیمت $symbol از این منبع دریافت نشد.');
        }
        return price;
      });
    }
    return _priceRequests.putIfAbsent(
      symbol,
      () => provider.fetchPrice(symbol),
    );
  }

  void _refreshPrices() {
    if (_symbols.isEmpty || _refreshingPrices) return;
    setState(() {
      _refreshingPrices = true;
      _priceRequests.clear();
      _bulkPriceRequest = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _refreshingPrices = false);
    });
  }

  Widget _sourceSelector() {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _providers.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final provider = _providers[index];
          return ChoiceChip(
            label: Text(provider.displayName),
            selected: provider.id == _sourceId,
            onSelected: (_) => _selectSource(provider.id),
          );
        },
      ),
    );
  }

  String _displayValue(dynamic value) {
    if (value == null) return '—';
    if (value is List) {
      return value.map((item) => item?.toString() ?? '—').join('، ');
    }
    if (value is Map) {
      return value.entries
          .map((entry) => '${entry.key}: ${entry.value}')
          .join('، ');
    }
    return value.toString();
  }

  List<MapEntry<String, dynamic>> _flattenDetails(
    Map<String, dynamic> details,
  ) {
    final result = <MapEntry<String, dynamic>>[];

    void visit(String path, dynamic value) {
      if (value == null) return;
      if (value is Map) {
        for (final entry in value.entries) {
          final key = path.isEmpty
              ? entry.key.toString()
              : '$path.${entry.key}';
          visit(key, entry.value);
        }
        return;
      }
      if (value is List && value.any((item) => item is Map || item is List)) {
        for (var index = 0; index < value.length; index++) {
          visit('$path[$index]', value[index]);
        }
        return;
      }
      result.add(MapEntry(path, value));
    }

    for (final entry in details.entries) {
      visit(entry.key, entry.value);
    }
    return result;
  }

  String _labelFor(String key) {
    const labels = <String, String>{
      'lastPrice': 'قیمت آخر',
      'lastPr': 'قیمت آخر',
      'price': 'قیمت',
      'markedPrice': 'قیمت مارک',
      'markPrice': 'قیمت مارک',
      'indexPrice': 'قیمت شاخص',
      'highestPrice': 'بیشترین قیمت ۲۴ساعت',
      'lowestPrice': 'کمترین قیمت ۲۴ساعت',
      'high24h': 'بیشترین قیمت ۲۴ساعت',
      'low24h': 'کمترین قیمت ۲۴ساعت',
      'openPrice': 'قیمت آغاز ۲۴ساعت',
      'open24h': 'قیمت آغاز ۲۴ساعت',
      'prePositionFeeRate': 'نرخ فاندینگ',
      'fundingRate': 'نرخ فاندینگ',
      'nextFundingTime': 'زمان فاندینگ بعدی',
      'turnover': 'ارزش معاملات ۲۴ساعت',
      'turnover24h': 'ارزش معاملات ۲۴ساعت',
      'quoteVolume': 'ارزش معاملات',
      'usdtVolume': 'حجم معادل USDT',
      'baseVolume': 'حجم دارایی پایه',
      'volume': 'حجم',
      'volume24h': 'حجم ۲۴ساعته',
      'bidPr': 'بهترین قیمت خرید',
      'askPr': 'بهترین قیمت فروش',
      'bid1Price': 'بهترین قیمت خرید',
      'ask1Price': 'بهترین قیمت فروش',
      'bidSz': 'حجم سفارش خرید',
      'askSz': 'حجم سفارش فروش',
      'bid1Size': 'حجم سفارش خرید',
      'ask1Size': 'حجم سفارش فروش',
      'priceChangePercent': 'تغییر ۲۴ساعته٪',
      'price24hPcnt': 'تغییر ۲۴ساعته',
      'change24h': 'تغییر ۲۴ساعته',
      'changeUtc24h': 'تغییر ۲۴ساعته UTC',
      'changePercent': 'درصد تغییر',
      'dayDiffPercent': 'تغییر روزانه٪',
      'openUtc': 'قیمت آغاز UTC',
      'holdingAmount': 'مقدار موقعیت‌های باز',
      'openInterest': 'موقعیت‌های باز',
      'symbolName': 'نام دارایی',
      'baseCurrency': 'ارز پایه',
      'priceCurrency': 'ارز قیمت‌گذاری',
      'clearCurrency': 'ارز تسویه',
      'priceTick': 'حداقل تغییر قیمت',
      'volumeTick': 'حداقل تغییر حجم',
      'defaultLeverage': 'اهرم پیش‌فرض',
      'minOrderVolume': 'حداقل حجم سفارش',
      'maxOrderVolume': 'حداکثر حجم سفارش',
      'last': 'آخرین قیمت',
      'highPrice': 'بیشترین قیمت',
      'lowPrice': 'کمترین قیمت',
      'open': 'قیمت آغاز',
      'close': 'قیمت پایانی',
      'ts': 'زمان داده (میلی‌ثانیه)',
      'timestamp': 'زمان داده',
      'sequence': 'شماره توالی',
      'lastSz': 'حجم آخرین معامله',
      'volCcy24h': 'حجم ارزی ۲۴ساعته',
      'vol24h': 'حجم قراردادی ۲۴ساعته',
      'bestBidPrice': 'بهترین قیمت خرید',
      'bestBidSize': 'حجم بهترین خرید',
      'bestAskPrice': 'بهترین قیمت فروش',
      'bestAskSize': 'حجم بهترین فروش',
      'mid': 'قیمت میانی',
    };
    return labels[key] ?? key;
  }

  Widget _detailCell(String label, String value, ThemeData theme) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 18),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelSmall),
          const SizedBox(height: 3),
          Text(value, style: theme.textTheme.bodySmall,
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _buildTickerRow(String symbol, ThemeData theme) {
    return FutureBuilder<MarketPrice>(
      future: _priceFor(symbol),
      builder: (context, snapshot) {
        final price = snapshot.data;
        final details = price?.details ?? const <String, dynamic>{};
        return Card(
          margin: const EdgeInsets.only(bottom: 6),
          child: SizedBox(
            height: 76,
            child: Row(
              children: [
                SizedBox(
                  width: 112,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(symbol, style: theme.textTheme.titleSmall,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 4),
                        if (snapshot.connectionState == ConnectionState.waiting)
                          const SizedBox(
                            width: 54,
                            child: LinearProgressIndicator(minHeight: 2),
                          )
                        else if (snapshot.hasError)
                          Text('خطا', style: TextStyle(
                            color: theme.colorScheme.error, fontSize: 11,
                          ))
                        else
                          Text(price?.price.toString() ?? '—',
                              style: theme.textTheme.bodySmall,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ),
                const VerticalDivider(width: 1, indent: 10, endIndent: 10),
                Expanded(
                  child: snapshot.hasError
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(snapshot.error.toString(),
                              maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: theme.colorScheme.error, fontSize: 11,
                              )),
                        )
                      : SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _detailCell('۱ساعت٪',
                                  price?.changePercent1h?.toString() ?? '—', theme),
                              _detailCell('۴ساعت٪',
                                  price?.changePercent4h?.toString() ?? '—', theme),
                              _detailCell('۱۲ساعت٪',
                                  price?.changePercent12h?.toString() ?? '—', theme),
                              _detailCell('۲۴ساعت٪',
                                  price?.changePercent24h?.toString() ??
                                      price?.changePercent?.toString() ?? '—', theme),
                              _detailCell('نوع بازار', price?.marketType ?? '—', theme),
                              ..._flattenDetails(details).map((entry) => _detailCell(
                                    _labelFor(entry.key.split('.').last),
                                    _displayValue(entry.value),
                                    theme,
                                  )),
                              _detailCell('زمان دریافت',
                                  price?.timestamp.toLocal().toString() ?? '—', theme),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visibleSymbols = _visibleSymbols;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              IconButton.filledTonal(
                tooltip: 'به‌روزرسانی قیمت‌ها',
                visualDensity: VisualDensity.compact,
                onPressed: _refreshingPrices ? null : _refreshPrices,
                icon: const Icon(Icons.refresh, size: 20),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 68,
                child: TextField(
                  controller: _refreshValueController,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(
                    labelText: 'فاصله',
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 6, vertical: 10,
                    ),
                  ),
                  onSubmitted: (_) => _applyRefreshSettings(),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 64,
                child: DropdownButtonFormField<String>(
                  value: _refreshUnit,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 6, vertical: 10,
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(value: 's', child: Text('ثانیه')),
                    DropdownMenuItem(value: 'm', child: Text('دقیقه')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _refreshUnit = value);
                    _applyRefreshSettings();
                  },
                ),
              ),
              IconButton(
                tooltip: 'اعمال فاصله',
                visualDensity: VisualDensity.compact,
                onPressed: _applyRefreshSettings,
                icon: const Icon(Icons.check, size: 20),
              ),
              const Spacer(),
              Text('\${visibleSymbols.length} نماد',
                  style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'جست‌وجوی نماد',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: 'پاک‌کردن جست‌وجو',
                onPressed: () {
                  _searchController.clear();
                  setState(() {});
                },
                icon: const Icon(Icons.close),
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: _sourceSelector(),
        ),
        if (_loadingSymbols)
          const LinearProgressIndicator(minHeight: 2)
        else if (_sourceError != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_sourceError!,
                style: TextStyle(color: theme.colorScheme.error)),
          )
        else if (_symbols.isEmpty)
          const Expanded(child: Center(child: Text('نمادی برای این منبع دریافت نشد.')))
        else
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                _refreshPrices();
                await _loadSourceSymbols();
              },
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                itemCount: visibleSymbols.length,
                itemBuilder: (context, index) =>
                    _buildTickerRow(visibleSymbols[index], theme),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              'داده‌های اختصاصی هر منبع در ادامه اطلاعات همان نماد نمایش داده می‌شوند؛ فیلدهای پشتیبانی‌نشده با خط تیره مشخص‌اند.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ),
      ],
    );
  }
}

class _MarketChartTab extends StatefulWidget {
  const _MarketChartTab();

  @override
  State<_MarketChartTab> createState() => _MarketChartTabState();
}

class _MarketChartTabState extends State<_MarketChartTab> {
  final TextEditingController _symbolController =
      TextEditingController(text: 'BTCUSDT');
  String _activeSymbol = 'BTCUSDT';

  @override
  void dispose() {
    _symbolController.dispose();
    super.dispose();
  }

  void _applySymbol() {
    final symbol = _symbolController.text.trim().toUpperCase();
    if (symbol.isEmpty || symbol == _activeSymbol) return;
    setState(() => _activeSymbol = symbol);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _symbolController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'نماد نمودار',
                    hintText: 'BTCUSDT',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (_) => _applySymbol(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'نمایش نمودار',
                onPressed: _applySymbol,
                icon: const Icon(Icons.check),
              ),
            ],
          ),
        ),
        Expanded(
          child: LBankCandlestickChart(
            key: ValueKey(_activeSymbol),
            symbol: _activeSymbol,
            expanded: true,
          ),
        ),
      ],
    );
  }
}
