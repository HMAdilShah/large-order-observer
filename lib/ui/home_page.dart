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
    final held = c.focusSince == null ? null : MoneyFormat.clock(c.focusSince!);
    final alerts = c.focusAlerts;
    final orders = c.orders.take(24).toList();
    final rows = c.pairStats;
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 760;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(narrow ? 8 : 10, 8, narrow ? 8 : 10, 8),
          child: Column(
            children: [
              _DecisionBar(
                direction: direction,
                directionColor: directionColor,
                asOf: asOf,
                ageSec: ageSec,
                heldSince: held,
                top: top,
                covered: c.coveredPairs,
                total: ExnessPairs.allPairs.length,
                loading: c.loading,
                error: c.error,
                notificationsOn: c.notificationsOn,
                onToggleNotify: (v) => c.saveSettings(notify: v),
                onRefresh: c.loading ? null : c.refresh,
                narrow: narrow,
              ),
              const SizedBox(height: 8),
              _FocusStrip(
                alerts: alerts,
                dirColor: _dirColor,
                narrow: narrow,
              ),
              const SizedBox(height: 8),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 920;
                    final board = _PairBoard(rows: rows);
                    final bigOrders = _BigOrderStrip(orders: orders);
                    if (!wide) {
                      return Column(
                        children: [
                          Expanded(flex: 3, child: board),
                          const SizedBox(height: 8),
                          Expanded(flex: 2, child: bigOrders),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(flex: 7, child: board),
                        const SizedBox(width: 8),
                        Expanded(flex: 3, child: bigOrders),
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
    required this.heldSince,
    required this.top,
    required this.covered,
    required this.total,
    required this.loading,
    required this.error,
    required this.notificationsOn,
    required this.onToggleNotify,
    required this.onRefresh,
    required this.narrow,
  });

  final String direction;
  final Color directionColor;
  final String asOf;
  final int? ageSec;
  final String? heldSince;
  final PairVolumeStat? top;
  final int covered;
  final int total;
  final bool loading;
  final String? error;
  final bool notificationsOn;
  final ValueChanged<bool> onToggleNotify;
  final VoidCallback? onRefresh;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final badge = Container(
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
          fontSize: narrow ? 16 : 18,
          letterSpacing: 0.4,
        ),
      ),
    );

    final detail = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'As of $asOf · ${ageSec == null ? 'warming' : '${ageSec}s ago'}'
          '${heldSince == null ? '' : ' · held since $heldSince'}',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        const SizedBox(height: 2),
        Text(
          top == null
              ? 'Waiting for live books'
              : 'Trade ${top!.pair} (${ExnessPairs.label(top!.pair)}) · '
                  '${ExnessPairs.groupOf(top!.pair)} · '
                  'Day ${MoneyFormat.usd(top!.dayVolumeUsd)} · '
                  'Large buy ${MoneyFormat.usd(top!.buyUsd)} / '
                  'Large sell ${MoneyFormat.usd(top!.sellUsd)} · '
                  '$covered/$total pairs',
          style: const TextStyle(color: AppTheme.muted, fontSize: 12, height: 1.25),
        ),
        const SizedBox(height: 2),
        const Text(
          'Decision holds ~3 minutes. It flips only if the other side becomes clearly stronger.',
          style: TextStyle(color: AppTheme.accent, fontSize: 11),
        ),
        if (error != null)
          Text(error!, style: const TextStyle(color: AppTheme.sell, fontSize: 11)),
      ],
    );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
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
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppTheme.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.line),
      ),
      child: narrow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    badge,
                    const Spacer(),
                    actions,
                  ],
                ),
                const SizedBox(height: 8),
                detail,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                badge,
                const SizedBox(width: 10),
                Expanded(child: detail),
                actions,
              ],
            ),
    );
  }
}

class _FocusStrip extends StatelessWidget {
  const _FocusStrip({
    required this.alerts,
    required this.dirColor,
    required this.narrow,
  });

  final List<FocusAlert> alerts;
  final Color Function(String) dirColor;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      decoration: BoxDecoration(
        color: AppTheme.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Top pairs to watch',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
          ),
          const SizedBox(height: 2),
          const Text(
            'Large buy/sell orders = big resting orders in the book (not day volume).',
            style: TextStyle(color: AppTheme.muted, fontSize: 11),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth < 520
                  ? 2
                  : constraints.maxWidth < 860
                      ? 3
                      : 4;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: alerts.length.clamp(0, cols * (narrow ? 3 : 2)),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisExtent: narrow ? 74 : 68,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                ),
                itemBuilder: (context, index) {
                  final alert = alerts[index];
                  final color = dirColor(alert.direction);
                  return Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF101821),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: color.withValues(alpha: 0.55)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '#${index + 1} ${alert.pair}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ),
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
                        const SizedBox(height: 4),
                        Text(
                          ExnessPairs.label(alert.pair),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.muted,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Day ${MoneyFormat.usd(alert.dayVolumeUsd)} · Big orders ${MoneyFormat.usd(alert.flowUsd)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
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
            padding: EdgeInsets.fromLTRB(10, 8, 10, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'All Exness pairs · DIR stays until the other side is clearly stronger',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(10, 0, 10, 6),
            child: Row(
              children: [
                Expanded(flex: 3, child: Text('PAIR', style: _head)),
                Expanded(flex: 2, child: Text('GROUP', style: _head)),
                Expanded(child: Text('DIR', style: _head, textAlign: TextAlign.center)),
                Expanded(
                  flex: 2,
                  child: Text('LARGE BUY', style: _head, textAlign: TextAlign.right),
                ),
                Expanded(
                  flex: 2,
                  child: Text('LARGE SELL', style: _head, textAlign: TextAlign.right),
                ),
                Expanded(
                  flex: 2,
                  child: Text('DAY VOL', style: _head, textAlign: TextAlign.right),
                ),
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
                final label = row.heldSide ?? row.directionLabel;
                final color = label == 'Buy'
                    ? AppTheme.buy
                    : label == 'Sell'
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
                            live ? label : '—',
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

class _BigOrderStrip extends StatelessWidget {
  const _BigOrderStrip({required this.orders});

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
            padding: EdgeInsets.fromLTRB(10, 8, 10, 2),
            child: Text(
              'BIG BUY / SELL ORDERS NOW',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12,
                letterSpacing: 0.3,
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(10, 0, 10, 6),
            child: Text(
              'These are large resting orders in the book.',
              style: TextStyle(color: AppTheme.muted, fontSize: 11),
            ),
          ),
          const Divider(height: 1, color: AppTheme.line),
          Expanded(
            child: orders.isEmpty
                ? const Center(
                    child: Text(
                      'Loading big orders…',
                      style: TextStyle(color: AppTheme.muted, fontSize: 12),
                    ),
                  )
                : ListView.builder(
                    itemCount: orders.length,
                    itemExtent: 32,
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
                                order.isBuy ? 'BUY' : 'SELL',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 11,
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
  letterSpacing: 0.4,
);
