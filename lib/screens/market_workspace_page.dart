import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/market_data/market_data_models.dart';
import '../core/market_data/market_data_registry.dart';
import '../core/market_data/market_data_provider.dart';
import '../core/market_data/market_instrument_service.dart';
import '../widgets/lbank_candlestick_chart.dart';

/// Market workspace shown inside Market > Market.
class MarketWorkspacePage extends StatefulWidget {
  const MarketWorkspacePage({super.key});

  @override
  State<MarketWorkspacePage> createState() => _MarketWorkspacePageState();
}

class _MarketWorkspacePageState extends State<MarketWorkspacePage> {
  int? _selectedSection;
  int _intervalAmount = 3;
  String _intervalUnit = 'seconds';
  int _refreshSignal = 0;

  Duration get _refreshInterval => _intervalUnit == 'minutes'
      ? Duration(minutes: _intervalAmount)
      : Duration(seconds: _intervalAmount);

  void _updateIntervalAmount(int? value) {
    if (value == null) return;
    setState(() => _intervalAmount = value);
  }

  void _updateIntervalUnit(String? value) {
    if (value == null || value == _intervalUnit) return;
    setState(() {
      _intervalUnit = value;
      _intervalAmount = value == 'minutes' ? 1 : 3;
    });
  }

  void _requestManualRefresh() {
    setState(() {
      _refreshSignal++;
      _selectedSection = 0;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('در حال به‌روزرسانی فهرست و قیمت‌ها…'),
        duration: Duration(seconds: 2),
      ),
    );
  }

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

  Widget _sectionsMenu() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionCard(
          icon: Icons.tune,
          title: 'تنظیمات مارکت',
          description: 'تنظیم فاصله به‌روزرسانی و دریافت دستی قیمت‌ها',
          section: 2,
        ),
        _sectionCard(
          icon: Icons.price_change_outlined,
          title: 'قیمت‌ها',
          description: 'فهرست ابزارهای معاملاتی هر منبع و قیمت‌های آن‌ها',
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

  @override
  Widget build(BuildContext context) {
    final section = _selectedSection;
    if (section == null) return _sectionsMenu();

    final title = switch (section) {
      0 => 'قیمت‌ها',
      1 => 'نمودار',
      _ => 'تنظیمات مارکت',
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 16, 4),
          child: Row(
            children: [
              IconButton(
                tooltip: 'بازگشت به بخش‌های مارکت',
                onPressed: () => setState(() => _selectedSection = null),
                icon: const Icon(Icons.arrow_back),
              ),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
        ),
        Expanded(
          child: switch (section) {
            0 => _MarketPricesTab(
                refreshInterval: _refreshInterval,
                refreshSignal: _refreshSignal,
              ),
            1 => const _MarketChartTab(),
            _ => _MarketSettingsTab(
                intervalAmount: _intervalAmount,
                intervalUnit: _intervalUnit,
                onAmountChanged: _updateIntervalAmount,
                onUnitChanged: _updateIntervalUnit,
                onManualRefresh: _requestManualRefresh,
              ),
          },
        ),
      ],
    );
  }
}

class _MarketSettingsTab extends StatelessWidget {
  const _MarketSettingsTab({
    required this.intervalAmount,
    required this.intervalUnit,
    required this.onAmountChanged,
    required this.onUnitChanged,
    required this.onManualRefresh,
  });

  final int intervalAmount;
  final String intervalUnit;
  final ValueChanged<int?> onAmountChanged;
  final ValueChanged<String?> onUnitChanged;
  final VoidCallback onManualRefresh;

  @override
  Widget build(BuildContext context) {
    final values = intervalUnit == 'minutes'
        ? List<int>.generate(5, (index) => index + 1)
        : List<int>.generate(60, (index) => index + 1);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('فاصله به‌روزرسانی خودکار',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<int>(
                        value: intervalAmount,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'مقدار',
                          border: OutlineInputBorder(),
                        ),
                        items: values.map((value) => DropdownMenuItem(
                          value: value,
                          child: Text(value.toString()),
                        )).toList(),
                        onChanged: onAmountChanged,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: DropdownButtonFormField<String>(
                        value: intervalUnit,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'واحد زمان',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'seconds',
                            child: Text('ثانیه'),
                          ),
                          DropdownMenuItem(
                            value: 'minutes',
                            child: Text('دقیقه'),
                          ),
                        ],
                        onChanged: onUnitChanged,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'بازه مجاز: ۱ ثانیه تا ۵ دقیقه. اگر دریافت اطلاعات از یک منبع بیشتر طول بکشد، درخواست بعدی تا پایان درخواست قبلی اجرا نمی‌شود.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('به‌روزرسانی دستی',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  'بدون انتظار برای تایمر، دریافت دوباره فهرست و قیمت‌های منبع انتخاب‌شده را درخواست می‌کند.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: onManualRefresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('به‌روزرسانی اکنون'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MarketPricesTab extends StatefulWidget {
  const _MarketPricesTab({
    required this.refreshInterval,
    required this.refreshSignal,
  });

  final Duration refreshInterval;
  final int refreshSignal;

  @override
  State<_MarketPricesTab> createState() => _MarketPricesTabState();
}

class _MarketPricesTabState extends State<_MarketPricesTab> {
  final TextEditingController _searchController = TextEditingController();
  String _sourceId = 'lbank_futures';
  List<MarketInstrument> _instruments = const [];
  MarketInstrument? _selectedInstrument;
  MarketPrice? _selectedPrice;
  String? _error;
  bool _loading = false;
  bool _refreshQueued = false;
  Timer? _timer;
  int _requestGeneration = 0;

  MarketPriceProvider get _provider =>
      MarketDataRegistry.priceById(_sourceId)!;

  @override
  void initState() {
    super.initState();
    _loadInstruments(forceReload: true);
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant _MarketPricesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshInterval != widget.refreshInterval) {
      _startTimer();
    }
    if (oldWidget.refreshSignal != widget.refreshSignal) {
      _loadInstruments(queueIfLoading: true, forceReload: true);
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(widget.refreshInterval, (_) {
      _loadInstruments();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInstruments({
    bool queueIfLoading = false,
    bool forceReload = false,
  }) async {
    if (_loading) {
      if (queueIfLoading) _refreshQueued = true;
      return;
    }
    final generation = ++_requestGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await MarketInstrumentService.fetch(
        _sourceId, forceReload: forceReload,
      );
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _instruments = result;
        if (_selectedInstrument != null) {
          for (final item in result) {
            if (item.symbol == _selectedInstrument!.symbol) {
              _selectedInstrument = item;
              break;
            }
          }
        }
      });
      if (_selectedInstrument != null &&
          _selectedInstrument!.price == null) {
        await _loadSelectedPrice(_selectedInstrument!, generation);
      }
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted && generation == _requestGeneration) {
        final runQueuedRefresh = _refreshQueued;
        _refreshQueued = false;
        setState(() => _loading = false);
        if (runQueuedRefresh) _loadInstruments();
      }
    }
  }

  Future<void> _loadSelectedPrice(
    MarketInstrument instrument,
    int generation,
  ) async {
    try {
      final price = await _provider.fetchPrice(instrument.symbol);
      if (!mounted || generation != _requestGeneration) return;
      setState(() => _selectedPrice = price);
    } catch (_) {
      // The instrument remains visible even if its individual ticker is
      // temporarily unavailable or the source is closed.
    }
  }

  Future<void> _selectInstrument(MarketInstrument instrument) async {
    setState(() {
      _selectedInstrument = instrument;
      _selectedPrice = null;
    });
    if (instrument.price == null) {
      await _loadSelectedPrice(instrument, _requestGeneration);
    }
  }

  void _changeSource(String? value) {
    if (value == null || value == _sourceId) return;
    setState(() {
      _sourceId = value;
      _instruments = const [];
      _selectedInstrument = null;
      _selectedPrice = null;
      _error = null;
      _loading = false;
      _requestGeneration++;
    });
    _loadInstruments(forceReload: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _searchController.text.trim().toLowerCase();
    final visible = _instruments.where((item) {
      return item.symbol.toLowerCase().contains(query) ||
          item.name.toLowerCase().contains(query) ||
          item.category.toLowerCase().contains(query);
    }).toList(growable: false);

    return Column(
      children: [
        _AllMarketSymbolsCard(
          refreshInterval: widget.refreshInterval,
          refreshSignal: widget.refreshSignal,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Column(
            children: [
              DropdownButtonFormField<String>(
                value: _sourceId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'منبع دریافت اطلاعات',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: MarketDataRegistry.priceProviders.map((provider) =>
                  DropdownMenuItem(
                    value: provider.id,
                    child: Text(provider.displayName),
                  )).toList(),
                onChanged: _changeSource,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'جست‌وجوی نماد یا نام دارایی',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    tooltip: 'پاک‌کردن جست‌وجو',
                    onPressed: () {
                      _searchController.clear();
                      setState(() {});
                    },
                    icon: const Icon(Icons.clear),
                  ),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_error!,
                style: TextStyle(color: theme.colorScheme.error)),
          ),
        if (_selectedInstrument != null)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: ListTile(
              title: Text(_selectedInstrument!.name),
              subtitle: Text(
                '${_selectedInstrument!.symbol} • ${_selectedInstrument!.category}',
              ),
              trailing: Text(
                _selectedInstrument!.price?.toString() ??
                    _selectedPrice?.price.toString() ?? '—',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Text(_loading
                      ? 'در حال دریافت فهرست دارایی‌ها…'
                      : 'دارایی‌ای برای نمایش پیدا نشد.'),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  itemCount: visible.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = visible[index];
                    final selected =
                        _selectedInstrument?.symbol == item.symbol;
                    return ListTile(
                      dense: true,
                      selected: selected,
                      title: Text(item.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${item.symbol} • ${item.category}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Text(
                        item.price?.toString() ??
                            (selected ? _selectedPrice?.price.toString() : null) ??
                            '—',
                        textDirection: TextDirection.ltr,
                      ),
                      onTap: () => _selectInstrument(item),
                    );
                  },
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Text(
            'تعداد ابزارهای این منبع: ${_instruments.length} • به‌روزرسانی خودکار طبق تنظیمات مارکت',
            style: theme.textTheme.bodySmall,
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

/// Aggregated symbols card. Duplicate symbols from different providers remain
/// separate so each source's quote is visible independently.
class _AllMarketSymbolsCard extends StatefulWidget {
  const _AllMarketSymbolsCard({
    required this.refreshInterval,
    required this.refreshSignal,
  });

  final Duration refreshInterval;
  final int refreshSignal;

  @override
  State<_AllMarketSymbolsCard> createState() => _AllMarketSymbolsCardState();
}

class _AllMarketSymbolsCardState extends State<_AllMarketSymbolsCard> {
  static const _preferenceKey = 'market_all_symbols_enabled_sources_v1';
  final TextEditingController _search = TextEditingController();
  final Map<String, List<MarketInstrument>> _data = {};
  final Map<String, String> _errors = {};
  final Set<String> _enabled = {};
  Timer? _timer;
  bool _expanded = true;
  bool _loading = false;
  bool _initialized = false;

  List<MarketPriceProvider> get _sources => MarketDataRegistry.priceProviders;

  @override
  void initState() {
    super.initState();
    _restoreSources();
    _timer = Timer.periodic(widget.refreshInterval, (_) {
      if (_initialized && _enabled.isNotEmpty) _refreshEnabled();
    });
  }

  @override
  void didUpdateWidget(covariant _AllMarketSymbolsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshInterval != widget.refreshInterval) {
      _timer?.cancel();
      _timer = Timer.periodic(widget.refreshInterval, (_) {
        if (_initialized && _enabled.isNotEmpty) _refreshEnabled();
      });
    }
    if (oldWidget.refreshSignal != widget.refreshSignal) {
      _refreshEnabled();
    }
  }

  Future<void> _restoreSources() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_preferenceKey);
    if (!mounted) return;
    setState(() {
      if (saved == null) {
        _enabled.addAll(_sources.map((source) => source.id));
      } else {
        _enabled.addAll(saved.where(
          (id) => _sources.any((source) => source.id == id),
        ));
      }
      _initialized = true;
    });
    if (_enabled.isNotEmpty) _refreshEnabled();
  }

  Future<void> _persistSources() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_preferenceKey, _enabled.toList());
  }

  Future<void> _toggleSource(String id, bool enabled) async {
    setState(() {
      if (enabled) {
        _enabled.add(id);
      } else {
        _enabled.remove(id);
        _data.remove(id);
        _errors.remove(id);
      }
    });
    await _persistSources();
    if (enabled) _refreshOne(id);
  }

  Future<void> _refreshOne(String id) async {
    try {
      final result = await MarketInstrumentService.fetch(id, forceReload: true);
      if (!mounted || !_enabled.contains(id)) return;
      setState(() {
        _data[id] = result;
        _errors.remove(id);
      });
    } catch (error) {
      if (!mounted || !_enabled.contains(id)) return;
      setState(() => _errors[id] = error.toString());
    }
  }

  Future<void> _refreshEnabled() async {
    if (_loading || !_initialized) return;
    setState(() => _loading = true);
    try {
      final ids = _enabled.toList(growable: false);
      await Future.wait(ids.map(_refreshOne));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final rows = <({MarketInstrument instrument, String sourceName})>[];
    for (final source in _sources) {
      if (!_enabled.contains(source.id)) continue;
      for (final instrument in _data[source.id] ?? const <MarketInstrument>[]) {
        if (query.isNotEmpty &&
            !instrument.symbol.toLowerCase().contains(query) &&
            !instrument.name.toLowerCase().contains(query) &&
            !instrument.category.toLowerCase().contains(query)) {
          continue;
        }
        rows.add((instrument: instrument, sourceName: source.displayName));
      }
    }
    rows.sort((a, b) {
      final bySymbol = a.instrument.symbol.compareTo(b.instrument.symbol);
      return bySymbol != 0 ? bySymbol : a.sourceName.compareTo(b.sourceName);
    });
    final total = _enabled.fold<int>(
      0, (sum, id) => sum + (_data[id]?.length ?? 0),
    );

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            title: const Text('همه نمادها'),
            subtitle: Text('${_enabled.length} منبع فعال • $total نماد دریافت‌شده'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'به‌روزرسانی همه منابع فعال',
                  onPressed: _loading ? null : _refreshEnabled,
                  icon: const Icon(Icons.refresh),
                ),
                IconButton(
                  tooltip: _expanded ? 'جمع‌کردن کارت' : 'بازکردن کارت',
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
                ),
              ],
            ),
          ),
          if (_expanded) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'جست‌وجوی نماد، نام یا دسته‌بندی',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    tooltip: 'پاک‌کردن جست‌وجو',
                    onPressed: () {
                      _search.clear();
                      setState(() {});
                    },
                    icon: const Icon(Icons.clear),
                  ),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text('منابع دریافت اطلاعات',
                    style: Theme.of(context).textTheme.titleSmall),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 0,
                children: _sources.map((source) => FilterChip(
                  label: Text(source.displayName),
                  selected: _enabled.contains(source.id),
                  onSelected: (value) => _toggleSource(source.id, value),
                )).toList(),
              ),
            ),
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            ..._errors.entries.map((entry) => Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  '${_sources.firstWhere((source) => source.id == entry.key).displayName}: دریافت ناموفق',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            )),
            const Divider(height: 16),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_enabled.isEmpty
                    ? 'حداقل یک منبع را فعال کن.'
                    : _loading
                        ? 'در حال دریافت نمادها…'
                        : 'نمادی برای نمایش پیدا نشد.'),
              )
            else
              SizedBox(
                height: 360,
                child: ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    final item = row.instrument;
                    final change = item.changePercent;
                    return ListTile(
                      dense: true,
                      title: Text(item.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${item.symbol} • ${row.sourceName} • ${item.category}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            item.price?.toString() ?? '—',
                            textDirection: TextDirection.ltr,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          Text(
                            change == null
                                ? '—'
                                : '${change >= 0 ? '+' : ''}${change.toStringAsFixed(2)}%',
                            style: TextStyle(
                              fontSize: 12,
                              color: change == null
                                  ? Theme.of(context).colorScheme.onSurfaceVariant
                                  : change >= 0 ? Colors.green : Colors.red,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }
}
