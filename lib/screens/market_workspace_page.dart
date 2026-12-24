import 'dart:async';

import 'package:flutter/material.dart';

import '../core/market_data/lbank_metal_market_service.dart';
import '../core/market_data/lbank_stocks_market_service.dart';
import '../core/market_data/lbank_commodities_market_service.dart';
import '../core/market_data/lbank_indices_market_service.dart';
import '../core/market_data/lbank_forex_market_service.dart';
import '../widgets/lbank_candlestick_chart.dart';

/// Market workspace shown inside Market > Market.
class MarketWorkspacePage extends StatelessWidget {
  const MarketWorkspacePage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.surface,
            child: const TabBar(
              tabs: [
                Tab(text: 'قیمت‌ها', icon: Icon(Icons.price_change_outlined)),
                Tab(text: 'نمودار', icon: Icon(Icons.show_chart)),
              ],
            ),
          ),
          const Expanded(
            child: TabBarView(
              children: [_MarketPricesTab(), _MarketChartTab()],
            ),
          ),
        ],
      ),
    );
  }
}

/// The prices page intentionally exposes only the LBank Metals card.
class _MarketPricesTab extends StatefulWidget {
  const _MarketPricesTab();

  @override
  State<_MarketPricesTab> createState() => _MarketPricesTabState();
}

class _MarketPricesTabState extends State<_MarketPricesTab> {
  final LBankMetalMarketService _service = LBankMetalMarketService();
  List<LBankMetalQuote> _quotes = const [];
  Timer? _refreshTimer;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  DateTime? _lastUpdated;

  @override
  void initState() {
    super.initState();
    _refresh();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _refresh(silent: true),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _service.dispose();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    if (mounted && !silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final result = await _service.fetchQuotes();
      if (!mounted) return;
      setState(() {
        _quotes = result;
        _lastUpdated = DateTime.now();
        _error = result.isEmpty ? 'در حال حاضر داده‌ای برای فلزات دریافت نشد.' : null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    } finally {
      _refreshing = false;
    }
  }

  String _formatPrice(double? value) {
    if (value == null) return '—';
    return value.toStringAsFixed(value >= 100 ? 2 : 6);
  }

  String _formatPercent(double? ratio) {
    if (ratio == null) return '—';
    final percent = ratio * 100;
    final sign = percent > 0 ? '+' : '';
    return '$sign${percent.toStringAsFixed(4)}%';
  }

  Color _changeColor(BuildContext context, double? ratio) {
    if (ratio == null || ratio == 0) {
      return Theme.of(context).colorScheme.onSurface;
    }
    return ratio > 0 ? Colors.green : Theme.of(context).colorScheme.error;
  }

  Widget _buildQuotesTable(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 22,
        horizontalMargin: 12,
        columns: const [
          DataColumn(label: Text('دارایی')),
          DataColumn(label: Text('قیمت'), numeric: true),
          DataColumn(label: Text('تغییر ۲۴ ساعت'), numeric: true),
          DataColumn(label: Text('نرخ تأمین مالی'), numeric: true),
        ],
        rows: _quotes.map((quote) {
          return DataRow(
            cells: [
              DataCell(
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      quote.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      quote.symbol,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              DataCell(Text(_formatPrice(quote.lastPrice))),
              DataCell(
                Text(
                  _formatPercent(quote.change24h),
                  style: TextStyle(
                    color: _changeColor(context, quote.change24h),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              DataCell(Text(_formatPercent(quote.fundingRate))),
            ],
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const _ForexMarketCard(),
        const _IndicesMarketCard(),
        const _CommoditiesMarketCard(),
        const _StocksMarketCard(),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    const Icon(Icons.diamond_outlined),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Metal',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (_refreshing)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    IconButton(
                      tooltip: 'به‌روزرسانی قیمت‌ها',
                      onPressed: _refreshing ? null : () => _refresh(),
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (_loading && _quotes.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_quotes.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    _error ?? 'اطلاعاتی برای نمایش وجود ندارد.',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                )
              else
                _buildQuotesTable(context),
              if (_error != null && _quotes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    'خطای به‌روزرسانی: $_error',
                    style: TextStyle(
                      color: theme.colorScheme.error,
                      fontSize: 12,
                    ),
                  ),
                ),
              if (_lastUpdated != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    'آخرین به‌روزرسانی: '
                    '${TimeOfDay.fromDateTime(_lastUpdated!).format(context)}',
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.end,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}


class _ForexMarketCard extends StatefulWidget {
  const _ForexMarketCard();

  @override
  State<_ForexMarketCard> createState() => _ForexMarketCardState();
}

class _ForexMarketCardState extends State<_ForexMarketCard> {
  final LBankForexMarketService _service = LBankForexMarketService();
  List<LBankForexAsset> _assets = const [];
  bool _loading = false;
  String? _error;
  DateTime? _updatedAt;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final assets = await _service.fetchAssets();
      if (!mounted) return;
      setState(() {
        _assets = assets;
        _updatedAt = DateTime.now();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _price(double? value) {
    if (value == null) return '—';
    return value.toStringAsFixed(value >= 100 ? 2 : 6);
  }

  String _percent(double? value) {
    if (value == null) return '—';
    final percent = value * 100;
    return '${percent > 0 ? '+' : ''}${percent.toStringAsFixed(4)}%';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.currency_exchange_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Forex',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      )),
                ),
                Text('${_assets.length} جفت‌ارز',
                    style: theme.textTheme.bodySmall),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                IconButton(
                  tooltip: 'استخراج مجدد نمادهای فارکس و به‌روزرسانی قیمت‌ها',
                  onPressed: _loading ? null : _refresh,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_assets.isEmpty && _loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_assets.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error ?? 'برای دریافت فهرست فارکس، به‌روزرسانی را بزنید.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 22,
                columns: const [
                  DataColumn(label: Text('جفت‌ارز')),
                  DataColumn(label: Text('قیمت'), numeric: true),
                  DataColumn(label: Text('تغییر ۲۴ ساعت'), numeric: true),
                  DataColumn(label: Text('نرخ تأمین مالی'), numeric: true),
                ],
                rows: _assets.map((asset) => DataRow(cells: [
                  DataCell(
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(asset.name,
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text(asset.symbol, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  DataCell(Text(_price(asset.price))),
                  DataCell(Text(
                    _percent(asset.change24h),
                    style: TextStyle(
                      color: (asset.change24h ?? 0) > 0
                          ? Colors.green
                          : (asset.change24h ?? 0) < 0
                              ? theme.colorScheme.error
                              : null,
                    ),
                  )),
                  DataCell(Text(_percent(asset.fundingRate))),
                ])).toList(),
              ),
            ),
          if (_error != null && _assets.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text('به‌روزرسانی ناموفق: $_error',
                  style: TextStyle(color: theme.colorScheme.error)),
            ),
          if (_updatedAt != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'آخرین به‌روزرسانی: ${TimeOfDay.fromDateTime(_updatedAt!).format(context)}',
                textAlign: TextAlign.end,
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _IndicesMarketCard extends StatefulWidget {
  const _IndicesMarketCard();

  @override
  State<_IndicesMarketCard> createState() => _IndicesMarketCardState();
}

class _IndicesMarketCardState extends State<_IndicesMarketCard> {
  final LBankIndicesMarketService _service = LBankIndicesMarketService();
  List<LBankIndexAsset> _assets = const [];
  bool _loading = false;
  String? _error;
  DateTime? _updatedAt;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final assets = await _service.fetchAssets();
      if (!mounted) return;
      setState(() {
        _assets = assets;
        _updatedAt = DateTime.now();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _price(double? value) {
    if (value == null) return '—';
    return value.toStringAsFixed(value >= 100 ? 2 : 6);
  }

  String _percent(double? value) {
    if (value == null) return '—';
    final percent = value * 100;
    return '${percent > 0 ? '+' : ''}${percent.toStringAsFixed(4)}%';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.query_stats_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Indices',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      )),
                ),
                Text('${_assets.length} شاخص',
                    style: theme.textTheme.bodySmall),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                IconButton(
                  tooltip: 'استخراج مجدد فهرست شاخص‌ها و به‌روزرسانی قیمت‌ها',
                  onPressed: _loading ? null : _refresh,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_assets.isEmpty && _loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_assets.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error ?? 'برای دریافت فهرست شاخص‌ها، به‌روزرسانی را بزنید.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 22,
                columns: const [
                  DataColumn(label: Text('شاخص')),
                  DataColumn(label: Text('قیمت'), numeric: true),
                  DataColumn(label: Text('تغییر ۲۴ ساعت'), numeric: true),
                  DataColumn(label: Text('نرخ تأمین مالی'), numeric: true),
                ],
                rows: _assets.map((asset) => DataRow(cells: [
                  DataCell(
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(asset.name,
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text(asset.symbol, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  DataCell(Text(_price(asset.price))),
                  DataCell(Text(
                    _percent(asset.change24h),
                    style: TextStyle(
                      color: (asset.change24h ?? 0) > 0
                          ? Colors.green
                          : (asset.change24h ?? 0) < 0
                              ? theme.colorScheme.error
                              : null,
                    ),
                  )),
                  DataCell(Text(_percent(asset.fundingRate))),
                ])).toList(),
              ),
            ),
          if (_error != null && _assets.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text('به‌روزرسانی ناموفق: $_error',
                  style: TextStyle(color: theme.colorScheme.error)),
            ),
          if (_updatedAt != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'آخرین به‌روزرسانی: ${TimeOfDay.fromDateTime(_updatedAt!).format(context)}',
                textAlign: TextAlign.end,
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _CommoditiesMarketCard extends StatefulWidget {
  const _CommoditiesMarketCard();

  @override
  State<_CommoditiesMarketCard> createState() => _CommoditiesMarketCardState();
}

class _CommoditiesMarketCardState extends State<_CommoditiesMarketCard> {
  final LBankCommoditiesMarketService _service =
      LBankCommoditiesMarketService();
  List<LBankCommodityAsset> _assets = const [];
  bool _loading = false;
  String? _error;
  DateTime? _updatedAt;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final assets = await _service.fetchAssets();
      if (!mounted) return;
      setState(() {
        _assets = assets;
        _updatedAt = DateTime.now();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _price(double? value) {
    if (value == null) return '—';
    return value.toStringAsFixed(value >= 100 ? 2 : 6);
  }

  String _percent(double? value) {
    if (value == null) return '—';
    final percent = value * 100;
    return '${percent > 0 ? '+' : ''}${percent.toStringAsFixed(4)}%';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.agriculture_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Commodities',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      )),
                ),
                Text('${_assets.length} دارایی',
                    style: theme.textTheme.bodySmall),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                IconButton(
                  tooltip: 'استخراج مجدد فهرست کالاها و به‌روزرسانی قیمت‌ها',
                  onPressed: _loading ? null : _refresh,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_assets.isEmpty && _loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_assets.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error ?? 'برای دریافت فهرست کالاها، به‌روزرسانی را بزنید.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 22,
                columns: const [
                  DataColumn(label: Text('کالا')),
                  DataColumn(label: Text('قیمت'), numeric: true),
                  DataColumn(label: Text('تغییر ۲۴ ساعت'), numeric: true),
                  DataColumn(label: Text('نرخ تأمین مالی'), numeric: true),
                ],
                rows: _assets.map((asset) => DataRow(cells: [
                  DataCell(
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(asset.name,
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text(asset.symbol, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  DataCell(Text(_price(asset.price))),
                  DataCell(Text(
                    _percent(asset.change24h),
                    style: TextStyle(
                      color: (asset.change24h ?? 0) > 0
                          ? Colors.green
                          : (asset.change24h ?? 0) < 0
                              ? theme.colorScheme.error
                              : null,
                    ),
                  )),
                  DataCell(Text(_percent(asset.fundingRate))),
                ])).toList(),
              ),
            ),
          if (_error != null && _assets.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text('به‌روزرسانی ناموفق: $_error',
                  style: TextStyle(color: theme.colorScheme.error)),
            ),
          if (_updatedAt != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'آخرین به‌روزرسانی: ${TimeOfDay.fromDateTime(_updatedAt!).format(context)}',
                textAlign: TextAlign.end,
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _StocksMarketCard extends StatefulWidget {
  const _StocksMarketCard();

  @override
  State<_StocksMarketCard> createState() => _StocksMarketCardState();
}

class _StocksMarketCardState extends State<_StocksMarketCard> {
  final LBankStocksMarketService _service = LBankStocksMarketService();
  List<LBankStockAsset> _assets = const [];
  bool _loading = false;
  String? _error;
  DateTime? _updatedAt;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final assets = await _service.fetchAssets();
      if (!mounted) return;
      setState(() {
        _assets = assets;
        _updatedAt = DateTime.now();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _percent(double? value) {
    if (value == null) return '—';
    final percent = value * 100;
    return '${percent > 0 ? '+' : ''}${percent.toStringAsFixed(4)}%';
  }

  String _price(double? value) {
    if (value == null) return '—';
    return value.toStringAsFixed(value >= 100 ? 2 : 6);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.business_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Stocks',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      )),
                ),
                Text('${_assets.length} دارایی',
                    style: theme.textTheme.bodySmall),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                IconButton(
                  tooltip: 'استخراج مجدد ۱۴ صفحه و به‌روزرسانی قیمت‌ها',
                  onPressed: _loading ? null : _refresh,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_assets.isEmpty && _loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_assets.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error ?? 'برای نمایش دارایی‌ها، به‌روزرسانی را بزنید.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 18,
                columns: const [
                  DataColumn(label: Text('نماد و شرکت')),
                  DataColumn(label: Text('قیمت'), numeric: true),
                  DataColumn(label: Text('تغییر ۲۴ساعت'), numeric: true),
                  DataColumn(label: Text('Funding'), numeric: true),
                ],
                rows: _assets.map((asset) => DataRow(cells: [
                  DataCell(
                    SizedBox(
                      width: 190,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(asset.symbol,
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text(asset.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall),
                          if (asset.description.isNotEmpty)
                            Text(asset.description,
                                maxLines: 2, overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                )),
                        ],
                      ),
                    ),
                  ),
                  DataCell(Text(_price(asset.price))),
                  DataCell(Text(_percent(asset.change24h),
                      style: TextStyle(
                        color: (asset.change24h ?? 0) > 0
                            ? Colors.green
                            : (asset.change24h ?? 0) < 0
                                ? theme.colorScheme.error
                                : null,
                      ))),
                  DataCell(Text(_percent(asset.fundingRate))),
                ])).toList(),
              ),
            ),
          if (_error != null && _assets.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text('به‌روزرسانی ناموفق: $_error',
                  style: TextStyle(color: theme.colorScheme.error)),
            ),
          if (_updatedAt != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'آخرین به‌روزرسانی: ${TimeOfDay.fromDateTime(_updatedAt!).format(context)}',
                textAlign: TextAlign.end,
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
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
