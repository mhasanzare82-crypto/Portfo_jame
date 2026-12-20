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
  final TextEditingController _symbolController =
      TextEditingController(text: 'BTCUSDT');
  final TextEditingController _refreshValueController =
      TextEditingController(text: '3');

  String _sourceId = 'lbank_futures';
  String _refreshUnit = 's';
  MarketPrice? _price;
  String? _error;
  bool _loading = false;
  Timer? _timer;
  int _requestGeneration = 0;
  final Set<String> _enabledSourceIds = {'lbank_futures'};
  final Map<String, List<String>> _sourceSymbols = {};
  final Map<String, String> _sourceErrors = {};
  final Set<String> _loadingSources = {};

  MarketPriceProvider get _provider =>
      MarketDataRegistry.priceById(_sourceId)!;

  Duration get _refreshDuration {
    final value = int.tryParse(_refreshValueController.text.trim()) ?? 3;
    final bounded = value.clamp(1, 1440).toInt();
    return _refreshUnit == 'm'
        ? Duration(minutes: bounded)
        : Duration(seconds: bounded);
  }

  @override
  void initState() {
    super.initState();
    _refresh();
    _restartTimer();
    _loadSourceSymbols('lbank_futures');
  }

  @override
  void dispose() {
    _timer?.cancel();
    _symbolController.dispose();
    _refreshValueController.dispose();
    super.dispose();
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(_refreshDuration, (_) => _refresh());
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

  Future<void> _loadSourceSymbols(String sourceId) async {
    if (_loadingSources.contains(sourceId)) return;
    setState(() {
      _loadingSources.add(sourceId);
      _sourceErrors.remove(sourceId);
    });
    try {
      final symbols = await MarketSymbolRegistry.fetch(sourceId);
      if (!mounted) return;
      setState(() => _sourceSymbols[sourceId] = symbols);
    } catch (error) {
      if (!mounted) return;
      setState(() => _sourceErrors[sourceId] = error.toString());
    } finally {
      if (mounted) setState(() => _loadingSources.remove(sourceId));
    }
  }

  void _toggleSource(String sourceId, bool enabled) {
    setState(() {
      if (enabled) {
        _enabledSourceIds.add(sourceId);
      } else {
        _enabledSourceIds.remove(sourceId);
      }
    });
    if (enabled) _loadSourceSymbols(sourceId);
  }

  Future<void> _refresh() async {
    final symbol = _symbolController.text.trim().toUpperCase();
    if (symbol.isEmpty || _loading) return;
    final generation = ++_requestGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _provider.fetchPrice(symbol);
      if (!mounted || generation != _requestGeneration) return;
      setState(() => _price = result);
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted && generation == _requestGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  Widget _buildSourceCard(MarketPriceProvider provider, ThemeData theme) {
    final id = provider.id;
    final enabled = _enabledSourceIds.contains(id);
    final symbols = _sourceSymbols[id] ?? const <String>[];
    final error = _sourceErrors[id];
    final loading = _loadingSources.contains(id);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Checkbox(
                  value: enabled,
                  onChanged: (value) => _toggleSource(id, value ?? false),
                ),
                Expanded(
                  child: Text(provider.displayName,
                      style: theme.textTheme.titleSmall),
                ),
                if (enabled)
                  IconButton(
                    tooltip: 'دریافت دوباره نمادها',
                    visualDensity: VisualDensity.compact,
                    onPressed: loading ? null : () => _loadSourceSymbols(id),
                    icon: const Icon(Icons.refresh, size: 19),
                  ),
                Text(
                  enabled ? '${symbols.length} نماد' : 'غیرفعال',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            if (enabled) ...[
              if (loading && symbols.isEmpty)
                const LinearProgressIndicator(minHeight: 2)
              else if (error != null && symbols.isEmpty)
                Text(error,
                    style: TextStyle(color: theme.colorScheme.error)),
              if (symbols.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: SelectableText(
                    symbols.join('  •  '),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              if (error != null && symbols.isNotEmpty)
                Text('خطای به‌روزرسانی فهرست: $error',
                    style: TextStyle(
                        color: theme.colorScheme.error,
                        fontSize: 11)),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final providers = MarketDataRegistry.priceProviders;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          children: [
            IconButton.filledTonal(
              tooltip: 'به‌روزرسانی قیمت',
              visualDensity: VisualDensity.compact,
              onPressed: _loading ? null : _refresh,
              icon: const Icon(Icons.refresh, size: 20),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 76,
              child: TextField(
                controller: _refreshValueController,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(
                  labelText: 'فاصله',
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8, vertical: 10,
                  ),
                ),
                onSubmitted: (_) => _applyRefreshSettings(),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 68,
              child: DropdownButtonFormField<String>(
                value: _refreshUnit,
                isExpanded: true,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8, vertical: 10,
                  ),
                ),
                items: const [
                  DropdownMenuItem(value: 's', child: Text('s')),
                  DropdownMenuItem(value: 'm', child: Text('m')),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _refreshUnit = value);
                  _applyRefreshSettings();
                },
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'اعمال فاصله به‌روزرسانی',
              visualDensity: VisualDensity.compact,
              onPressed: _applyRefreshSettings,
              icon: const Icon(Icons.check, size: 20),
            ),
            const Spacer(),
            if (_loading)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _symbolController,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: 'نماد بازار',
            hintText: 'BTCUSDT',
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: IconButton(
              tooltip: 'اعمال نماد',
              onPressed: _refresh,
              icon: const Icon(Icons.check),
            ),
          ),
          onSubmitted: (_) => _refresh(),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _sourceId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'منبع قیمت نمایشی',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          items: providers
              .map((provider) => DropdownMenuItem(
                    value: provider.id,
                    child: Text(provider.displayName),
                  ))
              .toList(),
          onChanged: (value) {
            if (value == null) return;
            setState(() {
              _sourceId = value;
              _price = null;
              _error = null;
              _requestGeneration++;
              _loading = false;
            });
            _refresh();
          },
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('قیمت لحظه‌ای', style: theme.textTheme.titleMedium),
                const SizedBox(height: 10),
                if (_loading && _price == null)
                  const LinearProgressIndicator()
                else if (_error != null && _price == null)
                  Text(_error!,
                      style: TextStyle(color: theme.colorScheme.error))
                else
                  Text(
                    _price == null ? '—' : _price!.price.toString(),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                if (_price != null) ...[
                  const SizedBox(height: 8),
                  Text('نماد: ${_price!.symbol}'),
                  Text('منبع: ${_provider.displayName}'),
                  Text('نوع بازار: ${_price!.marketType}'),
                  Text('آخرین دریافت: ${_price!.timestamp.toLocal()}',
                      style: theme.textTheme.bodySmall),
                ],
                if (_error != null && _price != null) ...[
                  const SizedBox(height: 8),
                  Text('خطای دریافت جدید: $_error',
                      style: TextStyle(color: theme.colorScheme.error)),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text('منابع و نمادهای معاملاتی',
            style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        ...providers.map((provider) => _buildSourceCard(provider, theme)),
        Text(
          'نمادها از فهرست ابزارهای معاملاتی منتشرشده توسط هر منبع دریافت می‌شوند. فهرست نمادها با دریافت قیمت مستقل است.',
          style: theme.textTheme.bodySmall,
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
