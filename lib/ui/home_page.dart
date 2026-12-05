import 'dart:async';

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
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    c.addListener(_onChange);
    c.loadSettings().then((_) => c.start());
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _clock?.cancel();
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
    final age = c.lastSync == null
        ? ''
        : '${DateTime.now().difference(c.lastSync!).inSeconds}s ago';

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
                  situation: c.situationLine,
                  topPair: top,
                  age: age,
                  coveredPairs: c.coveredPairs,
                  totalPairs: ExnessPairs.allPairs.length,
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
                            SizedBox(height: 320, child: alerts),
                            const SizedBox(height: 12),
                            SizedBox(height: 360, child: feed),
                            const SizedBox(height: 12),
                            SizedBox(height: 420, child: stats),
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
    required this.situation,
    required this.topPair,
    required this.age,
    required this.coveredPairs,
    required this.totalPairs,
    required this.error,
  });

  final String direction;
  final Color directionColor;
  final String situation;
  final PairVolumeStat? topPair;
  final String age;
  final int coveredPairs;
  final int totalPairs;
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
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
              Text(
                age.isEmpty ? 'Updating…' : 'Updated $age · every 10s',
                style: const TextStyle(color: AppTheme.accent, fontSize: 13),
              ),
              Text(
                '$coveredPairs live / $totalPairs Exness pairs',
                style: const TextStyle(color: AppTheme.muted, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            situation,
            style: const TextStyle(
              color: AppTheme.text,
              fontSize: 15,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (topPair != null) ...[
            const SizedBox(height: 6),
            Text(
              'Lead pair · ${topPair!.pair} · ${ExnessPairs.label(topPair!.pair)} · ${ExnessPairs.groupOf(topPair!.pair)} · Day ${MoneyFormat.usd(topPair!.dayVolumeUsd)} · B ${MoneyFormat.usd(topPair!.buyUsd)} / S ${MoneyFormat.usd(topPair!.sellUsd)}',
              style: const TextStyle(color: AppTheme.muted, fontSize: 13),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 6),
            Text(
              error!,
              style: const TextStyle(color: AppTheme.sell, fontSize: 13),
            ),
          ],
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
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Text(
              'All Exness pairs · ${rows.length}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Text(
              'Full Exness list. Live volume pairs rise to the top.',
              style: TextStyle(color: AppTheme.muted, fontSize: 12),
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
                      final live = row.dayVolumeUsd > 0 || row.totalFlow > 0;
                      return ListTile(
                        dense: true,
                        title: Text(
                          '${row.pair} · ${ExnessPairs.label(row.pair)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: live ? AppTheme.text : AppTheme.muted,
                          ),
                        ),
                        subtitle: Text(
                          '${ExnessPairs.groupOf(row.pair)} · B ${MoneyFormat.usd(row.buyUsd)} · S ${MoneyFormat.usd(row.sellUsd)} · Day ${MoneyFormat.usd(row.dayVolumeUsd)}',
                          style: const TextStyle(
                            color: AppTheme.muted,
                            fontSize: 12,
                          ),
                        ),
                        trailing: Text(
                          live ? row.directionLabel : '—',
                          style: TextStyle(
                            color: live ? color : AppTheme.muted,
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
