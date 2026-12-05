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

  Color _dirColor(String direction) {
    if (direction == 'Buy') return AppTheme.buy;
    if (direction == 'Sell') return AppTheme.sell;
    return AppTheme.muted;
  }

  @override
  Widget build(BuildContext context) {
    final direction = c.overallDirection;
    final directionColor = _dirColor(direction);
    final top = c.topPair;
    final ageSec = c.lastSync == null
        ? null
        : DateTime.now().difference(c.lastSync!).inSeconds;
    final asOf = c.lastSync == null ? '—' : MoneyFormat.asOf(c.lastSync!);
    final alerts = c.focusAlerts;
    final orders = c.orders.take(24).toList();
    final rows = c.pairStats;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Column(
            children: [
              _DecisionBar(
                direction: direction,
                directionColor: directionColor,
                asOf: asOf,
                ageSec: ageSec,
                top: top,
                covered: c.coveredPairs,
                total: ExnessPairs.allPairs.length,
                loading: c.loading,
                error: c.error,
                notificationsOn: c.notificationsOn,
                onToggleNotify: (v) => c.saveSettings(notify: v),
                onRefresh: c.loading ? null : c.refresh,
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 52,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: alerts.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final alert = alerts[index];
                    final color = _dirColor(alert.direction);
                    return Container(
                      width: 148,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.panel,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: color.withValues(alpha: 0.55)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            children: [
                              Text(
                                '#${index + 1} ${alert.pair}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                alert.direction.toUpperCase(),
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Day ${MoneyFormat.usd(alert.dayVolumeUsd)} · Wall ${MoneyFormat.usd(alert.flowUsd)}',
                            style: const TextStyle(
                              color: AppTheme.muted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 900;
                    final board = _PairBoard(rows: rows);
                    final walls = _WallStrip(orders: orders);
                    if (!wide) {
                      return Column(
                        children: [
                          Expanded(flex: 3, child: board),
                          const SizedBox(height: 8),
                          Expanded(flex: 2, child: walls),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(flex: 7, child: board),
                        const SizedBox(width: 8),
                        Expanded(flex: 3, child: walls),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DecisionBar extends StatelessWidget {
  const _DecisionBar({
    required this.direction,
    required this.directionColor,
    required this.asOf,
    required this.ageSec,
    required this.top,
    required this.covered,
    required this.total,
    required this.loading,
    required this.error,
    required this.notificationsOn,
    required this.onToggleNotify,
    required this.onRefresh,
  });

  final String direction;
  final Color directionColor;
  final String asOf;
  final int? ageSec;
  final PairVolumeStat? top;
  final int covered;
  final int total;
  final bool loading;
  final String? error;
  final bool notificationsOn;
  final ValueChanged<bool> onToggleNotify;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final call = top == null
        ? 'Scanning…'
        : '${top!.pair} ${top!.directionLabel.toUpperCase()}';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppTheme.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.line),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: directionColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: directionColor),
            ),
            child: Text(
              'FOCUS ${direction.toUpperCase()}',
              style: TextStyle(
                color: directionColor,
                fontWeight: FontWeight.w900,
                fontSize: 18,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'As of $asOf · ${ageSec == null ? 'warming' : '${ageSec}s ago'} · Trade $call',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  top == null
                      ? 'Waiting for live books'
                      : '${top!.pair} ${ExnessPairs.label(top!.pair)} · ${ExnessPairs.groupOf(top!.pair)} · Day ${MoneyFormat.usd(top!.dayVolumeUsd)} · B ${MoneyFormat.usd(top!.buyUsd)} / S ${MoneyFormat.usd(top!.sellUsd)} · $covered/$total pairs live',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.muted, fontSize: 12),
                ),
                if (error != null)
                  Text(
                    error!,
                    style: const TextStyle(color: AppTheme.sell, fontSize: 11),
                  ),
              ],
            ),
          ),
          const Text('Alerts', style: TextStyle(fontSize: 11, color: AppTheme.muted)),
          Switch(
            value: notificationsOn,
            onChanged: onToggleNotify,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          IconButton(
            tooltip: 'Refresh now',
            onPressed: onRefresh,
            icon: loading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh, size: 20),
          ),
        ],
      ),
    );
  }
}

class _PairBoard extends StatelessWidget {
  const _PairBoard({required this.rows});

  final List<PairVolumeStat> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(10, 8, 10, 6),
            child: Row(
              children: [
                Expanded(flex: 3, child: Text('PAIR', style: _head)),
                Expanded(flex: 2, child: Text('GROUP', style: _head)),
                Expanded(child: Text('DIR', style: _head, textAlign: TextAlign.center)),
                Expanded(flex: 2, child: Text('BUY', style: _head, textAlign: TextAlign.right)),
                Expanded(flex: 2, child: Text('SELL', style: _head, textAlign: TextAlign.right)),
                Expanded(flex: 2, child: Text('DAY VOL', style: _head, textAlign: TextAlign.right)),
                Expanded(flex: 2, child: Text('WALL', style: _head, textAlign: TextAlign.right)),
              ],
            ),
          ),
          const Divider(height: 1, color: AppTheme.line),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemExtent: 28,
              itemBuilder: (context, index) {
                final row = rows[index];
                final live = row.dayVolumeUsd > 0 || row.totalFlow > 0;
                final color = row.direction == OrderSide.buy
                    ? AppTheme.buy
                    : row.direction == OrderSide.sell
                        ? AppTheme.sell
                        : AppTheme.muted;
                final textColor = live ? AppTheme.text : AppTheme.muted;
                return ColoredBox(
                  color: index.isEven
                      ? Colors.transparent
                      : const Color(0xFF121925),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            row.pair,
                            style: TextStyle(
                              color: textColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            ExnessPairs.groupOf(row.pair),
                            style: const TextStyle(
                              color: AppTheme.muted,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            live ? row.directionLabel : '—',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: live ? color : AppTheme.muted,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            MoneyFormat.usd(row.buyUsd),
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: row.buyUsd > 0 ? AppTheme.buy : AppTheme.muted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            MoneyFormat.usd(row.sellUsd),
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: row.sellUsd > 0 ? AppTheme.sell : AppTheme.muted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            MoneyFormat.usd(row.dayVolumeUsd),
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            MoneyFormat.usd(row.totalFlow),
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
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

class _WallStrip extends StatelessWidget {
  const _WallStrip({required this.orders});

  final List<LargeOrder> orders;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(10, 8, 10, 6),
            child: Text(
              'LARGE WALLS NOW',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const Divider(height: 1, color: AppTheme.line),
          Expanded(
            child: orders.isEmpty
                ? const Center(
                    child: Text(
                      'Loading walls…',
                      style: TextStyle(color: AppTheme.muted, fontSize: 12),
                    ),
                  )
                : ListView.builder(
                    itemCount: orders.length,
                    itemExtent: 30,
                    itemBuilder: (context, index) {
                      final order = orders[index];
                      final color =
                          order.isBuy ? AppTheme.buy : AppTheme.sell;
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Text(
                                order.pair,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                order.isBuy ? 'B' : 'S',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                MoneyFormat.usd(order.displayUsd),
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                MoneyFormat.price(order.price),
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  color: AppTheme.muted,
                                  fontSize: 11,
                                ),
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

const _head = TextStyle(
  color: AppTheme.muted,
  fontSize: 10,
  fontWeight: FontWeight.w800,
  letterSpacing: 0.5,
);
