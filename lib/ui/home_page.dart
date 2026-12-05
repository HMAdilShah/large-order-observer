import 'package:flutter/material.dart';

import '../data/exness_pairs.dart';
import '../models/large_order.dart';
import '../services/money_format.dart';
import '../state/observer_controller.dart';
import '../theme/app_theme.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.controller});

  final ObserverController controller;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  ObserverController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.addListener(_onChange);
    c.loadSettings().then((_) => c.start());
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    c.removeListener(_onChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = c.topPair;
    final direction = c.overallDirection;
    final directionColor = direction == 'Buy'
        ? AppTheme.buy
        : direction == 'Sell'
            ? AppTheme.sell
            : AppTheme.muted;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Exness large order desk'),
        actions: [
          Switch(
            value: c.notificationsOn,
            onChanged: (value) => c.saveSettings(notify: value),
          ),
          const Padding(
            padding: EdgeInsets.only(right: 8),
            child: Center(
              child: Text('Alerts', style: TextStyle(fontSize: 12)),
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: c.loading ? null : c.refresh,
            icon: c.loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1040;
          final alerts = _FocusAlerts(controller: c);
          final feed = _OrderFeed(controller: c);
          final stats = _StatsColumn(controller: c);
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _HeroStrip(
                  direction: direction,
                  directionColor: directionColor,
                  topPair: top,
                  lastSync: c.lastSync,
                  error: c.error,
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(flex: 4, child: alerts),
                            const SizedBox(width: 12),
                            Expanded(flex: 5, child: feed),
                            const SizedBox(width: 12),
                            Expanded(flex: 4, child: stats),
                          ],
                        )
                      : ListView(
                          children: [
                            SizedBox(height: 280, child: alerts),
                            const SizedBox(height: 12),
                            SizedBox(height: 360, child: feed),
                            const SizedBox(height: 12),
                            SizedBox(height: 360, child: stats),
                          ],
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _HeroStrip extends StatelessWidget {
  const _HeroStrip({
    required this.direction,
    required this.directionColor,
    required this.topPair,
    required this.lastSync,
    required this.error,
  });

  final String direction;
  final Color directionColor;
  final PairVolumeStat? topPair;
  final DateTime? lastSync;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A2433), Color(0xFF101821)],
        ),
        border: Border.all(color: AppTheme.line),
      ),
      child: Wrap(
        spacing: 18,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Focus $direction',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: directionColor,
            ),
          ),
          if (topPair != null)
            Text(
              'Highest volume · ${topPair!.pair} · ${ExnessPairs.label(topPair!.pair)} · ${MoneyFormat.usd(topPair!.dayVolumeUsd)} day',
              style: const TextStyle(color: AppTheme.muted, fontSize: 14),
            ),
          if (lastSync != null)
            Text(
              'Live ${MoneyFormat.clock(lastSync!)}',
              style: const TextStyle(color: AppTheme.muted, fontSize: 13),
            ),
          if (error != null)
            Text(
              error!,
              style: const TextStyle(color: AppTheme.sell, fontSize: 13),
            ),
        ],
      ),
    );
  }
}

class _FocusAlerts extends StatelessWidget {
  const _FocusAlerts({required this.controller});

  final ObserverController controller;

  @override
  Widget build(BuildContext context) {
    final alerts = controller.focusAlerts;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Text(
              'Pairs to focus',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Text(
              'Auto-ranked Exness pairs by day volume and large-order direction.',
              style: TextStyle(color: AppTheme.muted, fontSize: 12),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: alerts.isEmpty
                ? const Center(
                    child: Text(
                      'Loading focus pairs…',
                      style: TextStyle(color: AppTheme.muted),
                    ),
                  )
                : ListView.separated(
                    itemCount: alerts.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final alert = alerts[index];
                      final color = alert.direction == 'Buy'
                          ? AppTheme.buy
                          : alert.direction == 'Sell'
                              ? AppTheme.sell
                              : AppTheme.muted;
                      return ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          radius: 14,
                          backgroundColor: AppTheme.accent.withValues(alpha: 0.2),
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              color: AppTheme.accent,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        title: Text(
                          '${alert.pair} · ${ExnessPairs.label(alert.pair)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${alert.reason}\nDay ${MoneyFormat.usd(alert.dayVolumeUsd)} · Walls ${MoneyFormat.usd(alert.flowUsd)}',
                          style: const TextStyle(
                            color: AppTheme.muted,
                            fontSize: 12,
                          ),
                        ),
                        isThreeLine: true,
                        trailing: Text(
                          alert.direction,
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _OrderFeed extends StatelessWidget {
  const _OrderFeed({required this.controller});

  final ObserverController controller;

  @override
  Widget build(BuildContext context) {
    final orders = controller.orders;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Text(
              'Large orders live',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: orders.isEmpty
                ? const Center(
                    child: Text(
                      'Scanning Exness-mapped books…',
                      style: TextStyle(color: AppTheme.muted),
                    ),
                  )
                : ListView.separated(
                    itemCount: orders.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final order = orders[index];
                      final color =
                          order.isBuy ? AppTheme.buy : AppTheme.sell;
                      return ListTile(
                        dense: true,
                        title: Text(
                          '${order.pair} · ${ExnessPairs.label(order.pair)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${order.sourceCoin} · ${order.exchange} · ${MoneyFormat.price(order.price)}',
                          style: const TextStyle(color: AppTheme.muted),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              MoneyFormat.usd(order.displayUsd),
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              order.isBuy ? 'BUY' : 'SELL',
                              style: TextStyle(
                                color: color,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _StatsColumn extends StatelessWidget {
  const _StatsColumn({required this.controller});

  final ObserverController controller;

  @override
  Widget build(BuildContext context) {
    final rows = controller.pairStats;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Text(
              'Volume & direction',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: rows.isEmpty
                ? const Center(
                    child: Text(
                      'Loading volume board…',
                      style: TextStyle(color: AppTheme.muted),
                    ),
                  )
                : ListView.separated(
                    itemCount: rows.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      final color = row.direction == OrderSide.buy
                          ? AppTheme.buy
                          : row.direction == OrderSide.sell
                              ? AppTheme.sell
                              : AppTheme.muted;
                      return ListTile(
                        dense: true,
                        title: Text(
                          '${row.pair} · ${ExnessPairs.label(row.pair)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          'B ${MoneyFormat.usd(row.buyUsd)} · S ${MoneyFormat.usd(row.sellUsd)} · Day ${MoneyFormat.usd(row.dayVolumeUsd)}',
                          style: const TextStyle(
                            color: AppTheme.muted,
                            fontSize: 12,
                          ),
                        ),
                        trailing: Text(
                          row.directionLabel,
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
