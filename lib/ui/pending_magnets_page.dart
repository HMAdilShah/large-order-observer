import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/exness_pairs.dart';
import '../services/money_format.dart';
import '../services/pending_magnet_log.dart';
import '../state/observer_controller.dart';
import '../theme/app_theme.dart';

/// Hidden pending walls — large resting buy/sell levels for decisions.
class PendingMagnetsPage extends StatefulWidget {
  const PendingMagnetsPage({super.key, required this.controller});

  final ObserverController controller;

  @override
  State<PendingMagnetsPage> createState() => _PendingMagnetsPageState();
}

class _PendingMagnetsPageState extends State<PendingMagnetsPage> {
  ObserverController get c => widget.controller;
  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';
  /// 0 all large, 1 aged 6h+, 2 >1 day, 3 biggest
  int _filter = 0;

  @override
  void initState() {
    super.initState();
    c.addListener(_onChange);
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    c.removeListener(_onChange);
    _scroll.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  List<PendingMagnet> _rows() {
    var list = c.listablePendingOrders.toList();
    final q = _query.trim().toUpperCase();
    if (q.isNotEmpty) {
      list = list.where((m) {
        final label = ExnessPairs.label(m.pair).toUpperCase();
        return m.pair.contains(q) ||
            label.contains(q) ||
            m.side.toUpperCase().contains(q);
      }).toList();
    }
    switch (_filter) {
      case 1:
        list = list.where((m) => m.isAged || m.isOldAndLarge).toList()
          ..sort((a, b) => b.ageHours.compareTo(a.ageHours));
      case 2:
        list = list.where((m) => m.isOldAndLarge).toList()
          ..sort((a, b) => b.ageHours.compareTo(a.ageHours));
      case 3:
        list.sort((a, b) => b.effectiveSize.compareTo(a.effectiveSize));
      default:
        list.sort((a, b) {
          final score = b.decisionScore.compareTo(a.decisionScore);
          if (score != 0) return score;
          return b.effectiveSize.compareTo(a.effectiveSize);
        });
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows();
    final allCount = c.listablePendingOrders.length;
    final agedCount =
        c.listablePendingOrders.where((m) => m.isAged || m.isOldAndLarge).length;
    final focus = rows.isNotEmpty ? rows.first : null;
    final takeReady = c.focusActionable;
    final narrow = MediaQuery.sizeOf(context).width < 760;

    return Scaffold(
      backgroundColor: AppTheme.ink,
      appBar: AppBar(
        title: const Text('Hidden pending orders'),
        leading: IconButton(
          tooltip: 'Back to desk',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Text(
                '$allCount',
                style: const TextStyle(
                  color: AppTheme.accent,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(narrow ? 8 : 12, 8, narrow ? 8 : 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (takeReady)
                _TakeAttentionBanner(
                  side: c.latchedSide,
                  pair: c.focusPair,
                  grade: c.focusGrade,
                  confidence: c.focusConfidence,
                  onBack: () => Navigator.of(context).pop(),
                ),
              if (takeReady) const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(
                  color: AppTheme.panel,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.line),
                ),
                child: Text(
                  'Large resting walls (≥${MoneyFormat.usd(PendingMagnet.largeMinUsd)}). '
                  'Aged / >1 day walls are highlighted — those usually wait to be filled. '
                  '$agedCount aged · $allCount total.',
                  style: const TextStyle(
                    color: AppTheme.muted,
                    fontSize: 12,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (focus != null) ...[
                const SizedBox(height: 8),
                _TopPending(magnet: focus),
              ],
              const SizedBox(height: 8),
              TextField(
                controller: _search,
                focusNode: _searchFocus,
                onChanged: (v) => setState(() => _query = v),
                style: const TextStyle(fontWeight: FontWeight.w700),
                decoration: InputDecoration(
                  hintText: 'Search pair (XAU, gold, EURUSD…)',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          onPressed: () {
                            _search.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close, size: 18),
                        ),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final entry in const [
                    (0, 'All large'),
                    (1, 'Aged 6h+'),
                    (2, '>1 day'),
                    (3, 'Biggest'),
                  ])
                    _SortChip(
                      label: entry.$2,
                      selected: _filter == entry.$1,
                      onTap: () => setState(() => _filter = entry.$1),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${rows.length} shown',
                style: const TextStyle(
                  color: AppTheme.muted,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppTheme.panel,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.line),
                  ),
                  child: rows.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              allCount == 0
                                  ? 'Scanning books for large walls…\n'
                                      'Leave the desk open — levels appear as books load.'
                                  : 'Nothing matches this search/filter.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppTheme.muted,
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                          ),
                        )
                      : Scrollbar(
                          controller: _scroll,
                          thumbVisibility: kIsWeb,
                          child: ListView.separated(
                            controller: _scroll,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            itemCount: rows.length,
                            separatorBuilder: (_, _) => const Divider(
                              height: 1,
                              color: AppTheme.line,
                            ),
                            itemBuilder: (context, index) {
                              return _PendingRow(
                                magnet: rows[index],
                                rank: index + 1,
                              );
                            },
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TakeAttentionBanner extends StatelessWidget {
  const _TakeAttentionBanner({
    required this.side,
    required this.pair,
    required this.grade,
    required this.confidence,
    required this.onBack,
  });

  final String side;
  final String pair;
  final String grade;
  final int confidence;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final color = side == 'Buy' ? AppTheme.buy : AppTheme.sell;
    return Material(
      color: color.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onBack,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color, width: 2),
          ),
          child: Row(
            children: [
              Icon(Icons.campaign, color: color, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'TAKE READY · $side $pair · $grade $confidence% · tap to return',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopPending extends StatelessWidget {
  const _TopPending({required this.magnet});

  final PendingMagnet magnet;

  @override
  Widget build(BuildContext context) {
    final color = magnet.side == 'Buy' ? AppTheme.buy : AppTheme.sell;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color, width: 1.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            magnet.isOldAndLarge
                ? 'TOP · OPEN >1 DAY'
                : magnet.isAged
                    ? 'TOP · AGED WALL'
                    : 'TOP · LARGEST / BEST',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 12,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${magnet.side.toUpperCase()} ${magnet.pair}',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 24,
              height: 1.1,
            ),
          ),
          Text(
            '@ ${MoneyFormat.price(magnet.price)} · ${MoneyFormat.usd(magnet.effectiveSize)} · ${magnet.ageLabel}',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }
}

class _SortChip extends StatelessWidget {
  const _SortChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppTheme.accent.withValues(alpha: 0.18) : AppTheme.panel,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected ? AppTheme.accent : AppTheme.line,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppTheme.accent : AppTheme.muted,
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }
}

class _PendingRow extends StatelessWidget {
  const _PendingRow({
    required this.magnet,
    required this.rank,
  });

  final PendingMagnet magnet;
  final int rank;

  @override
  Widget build(BuildContext context) {
    final color = magnet.side == 'Buy' ? AppTheme.buy : AppTheme.sell;
    final dist = magnet.absDistancePct;
    final mark =
        magnet.markPx > 0 ? MoneyFormat.price(magnet.markPx) : '—';
    final badge = magnet.isOldAndLarge
        ? '>1d'
        : magnet.isAged
            ? 'AGED'
            : 'LIVE';
    final badgeColor = magnet.isOldAndLarge || magnet.isAged
        ? AppTheme.accent
        : AppTheme.muted;

    return Container(
      color: (magnet.isOldAndLarge || magnet.isAged)
          ? color.withValues(alpha: 0.05)
          : Colors.transparent,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '#$rank',
              style: const TextStyle(
                color: AppTheme.muted,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        magnet.pair,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      badge,
                      style: TextStyle(
                        color: badgeColor,
                        fontWeight: FontWeight.w900,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${magnet.side} · ${magnet.ageLabel}'
                  ' · ${magnet.live ? 'on book' : 'remembered'}'
                  ' · now $mark',
                  style: TextStyle(
                    color: magnet.live ? color : AppTheme.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
                if (dist != null)
                  Text(
                    '${dist.toStringAsFixed(1)}% from mark',
                    style: const TextStyle(
                      color: AppTheme.muted,
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                MoneyFormat.price(magnet.price),
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w900,
                  fontSize: 20,
                  height: 1.05,
                ),
              ),
              Text(
                MoneyFormat.usd(magnet.effectiveSize),
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
