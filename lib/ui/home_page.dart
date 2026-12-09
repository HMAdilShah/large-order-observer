import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../data/exness_pairs.dart';
import '../models/large_order.dart';
import '../services/apex_signal_log.dart';
import '../services/boot_status.dart';
import '../services/install_app_service.dart';
import '../services/money_format.dart';
import '../services/pair_memory.dart';
import '../state/observer_controller.dart';
import '../theme/app_theme.dart';
import 'pending_magnets_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.controller});

  final ObserverController controller;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  ObserverController get c => widget.controller;
  final _pageScroll = ScrollController();
  final _pairScroll = ScrollController();
  final _orderScroll = ScrollController();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';
  String? _selectedPair;
  late final InstallAppService _install;

  @override
  void initState() {
    super.initState();
    _install = InstallAppService()..addListener(_onChange);
    c.addListener(_onChange);
    c.loadSettings().then((_) => c.start());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      BootStatus.hideSplash();
    });
    // Safety: never leave the HTML splash covering a live desk.
    Future<void>.delayed(const Duration(milliseconds: 800), BootStatus.hideSplash);
    Future<void>.delayed(const Duration(seconds: 3), BootStatus.hideSplash);
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  Future<void> _onInstallApp() async {
    final result = await _install.install();
    if (!mounted) return;
    final message = switch (result) {
      InstallAppResult.accepted => 'Installed as a web app.',
      InstallAppResult.alreadyInstalled => 'Already running as a web app.',
      InstallAppResult.dismissed => 'Install canceled.',
      InstallAppResult.manualNeeded =>
        'Use your browser menu: Install app / Add to Home Screen / Add to Dock.',
      InstallAppResult.unsupported => 'Install is available in Chrome, Edge, or Safari.',
    };
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  void dispose() {
    _pageScroll.dispose();
    _pairScroll.dispose();
    _orderScroll.dispose();
    _search.dispose();
    _searchFocus.dispose();
    _install.removeListener(_onChange);
    c.removeListener(_onChange);
    super.dispose();
  }

  void _onSearchChanged(String value) {
    final q = value.trim();
    setState(() {
      _query = q;
      if (q.isEmpty) {
        _selectedPair = null;
        return;
      }
      final matches = c.searchPairs(q);
      if (matches.length == 1 ||
          (matches.isNotEmpty && matches.first.toUpperCase() == q.toUpperCase())) {
        _selectedPair = matches.first;
      }
    });
  }

  void _selectPair(String pair) {
    setState(() {
      _selectedPair = pair;
      _query = pair;
      _search.value = TextEditingValue(
        text: pair,
        selection: TextSelection.collapsed(offset: pair.length),
      );
    });
    _searchFocus.unfocus();
  }

  Color _dirColor(String direction) {
    if (direction == 'Buy') return AppTheme.buy;
    if (direction == 'Sell') return AppTheme.sell;
    return AppTheme.muted;
  }

  void _openPendingMagnets() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PendingMagnetsPage(controller: c),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final direction = c.overallDirection;
    final directionColor = _dirColor(direction);
    final top = c.topPair;
    final asOf = c.lastSync == null ? '—' : MoneyFormat.asOf(c.lastSync!);
    final held = c.focusSince == null ? null : MoneyFormat.clock(c.focusSince!);
    final confirmed = c.confirmedSetups;
    final confirmedTakes = c.confirmedTakesSoFar;
    final orders = c.fillSignals.take(36).toList();
    final pendingCount = c.listablePendingOrders.length;
    final parkedCount = c.intentionalPendingOrders.length;
    final rows = c.filteredPairStats(_query);
    final suggestions = _query.isEmpty ? const <String>[] : c.searchPairs(_query);
    final insight =
        _selectedPair == null ? null : c.insightFor(_selectedPair!);
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 760;

    final showLoadBar = c.loadActive ||
        c.loading ||
        c.lastSync == null ||
        c.loadStep == 'Connecting' ||
        c.error != null ||
        (c.loadStep == 'Ready' && c.loadElapsedSec > 0 && c.loadElapsedSec < 8);

    return Scaffold(
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) {
          unawaited(c.unlockAudio());
          unawaited(c.ensureAlertsInevitable());
        },
        child: SafeArea(
        child: ScrollConfiguration(
          behavior: const _DeskScrollBehavior(),
          child: Padding(
            padding: EdgeInsets.fromLTRB(narrow ? 8 : 10, 8, narrow ? 8 : 10, 8),
            child: Column(
              children: [
                _DecisionBar(
                  direction: direction,
                  directionColor: directionColor,
                  grade: c.focusGrade,
                  confidence: c.focusConfidence,
                  actionable: c.focusActionable,
                  confirming: c.isConfirming,
                  confirmingSide: c.confirmingSide,
                  confirmingCount: c.confirmingCount,
                  confirmingNeeded: c.confirmingNeeded,
                  latchedSide: c.latchedSide,
                  reason: c.decisionReason,
                  instruction: c.instruction,
                  topAgree: c.topAgree,
                  groupAgree: c.groupAgree,
                  sessionQuality: c.sessionQuality,
                  battle: c.battle,
                  asOf: asOf,
                  heldSince: held,
                  holdMinutes: c.holdMinutes,
                  top: top,
                  covered: c.coveredPairs,
                  total: ExnessPairs.allPairs.length,
                  loading: c.loading,
                  error: c.error,
                  notificationsAllowed: c.notificationsAllowed,
                  notificationHint: c.notificationHint,
                  onEnableAlerts: () async {
                    await c.unlockAudio();
                    await c.ensureAlertsInevitable();
                  },
                  onRefresh: () async {
                    await c.unlockAudio();
                    await c.ensureAlertsInevitable();
                    await c.refresh(force: true);
                  },
                  showInstall: _install.showInstallAction,
                  installBusy: _install.busy,
                  onInstall: _onInstallApp,
                  onOpenPending: _openPendingMagnets,
                  pendingParkedCount: parkedCount,
                  narrow: narrow,
                ),
                const SizedBox(height: 8),
                if (c.focusActionable)
                  _ReadyAttentionStrip(
                    side: c.latchedSide,
                    pair: c.focusPair,
                    grade: c.focusGrade,
                    confidence: c.focusConfidence,
                    instruction: c.instruction,
                    dirColor: _dirColor,
                  ),
                if (c.focusActionable) const SizedBox(height: 8),
                if (c.latestOrderAlert != null) ...[
                  _OrderPrintStrip(alert: c.latestOrderAlert!, dirColor: _dirColor),
                  const SizedBox(height: 8),
                ],
                _ConfirmedFocusPanel(
                  actionable: c.focusActionable,
                  confirming: c.isConfirming,
                  confirmingSide: c.confirmingSide,
                  confirmingCount: c.confirmingCount,
                  confirmingNeeded: c.confirmingNeeded,
                  side: c.focusActionable ? c.latchedSide : 'Neutral',
                  pair: c.focusActionable ? c.focusPair : '',
                  grade: c.focusGrade,
                  confidence: c.focusConfidence,
                  instruction: c.instruction,
                  reason: c.decisionReason,
                  setups: confirmed,
                  dirColor: _dirColor,
                  narrow: narrow,
                  onSelectPair: _selectPair,
                ),
                const SizedBox(height: 8),
                _PendingNavButton(
                  count: pendingCount,
                  parkedCount: parkedCount,
                  onOpen: _openPendingMagnets,
                ),
                if (showLoadBar) ...[
                  const SizedBox(height: 8),
                  _LoadStatusBar(
                    step: c.loadStep,
                    detail: c.loadDetail,
                    percent: c.loadPercent,
                    elapsedSec: c.loadElapsedSec,
                    etaSec: c.loadEtaSec,
                    active: c.loadActive || c.loading || c.lastSync == null,
                  ),
                ],
                const SizedBox(height: 8),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 920;
                      final boardHeight = math.max(
                        narrow ? 360.0 : 420.0,
                        constraints.maxHeight * 0.72,
                      );
                      final board = _PairBoard(
                        rows: rows,
                        scrollController: _pairScroll,
                      );
                      final bigOrders = _BigOrderStrip(
                        orders: orders,
                        scrollController: _orderScroll,
                      );
                      final markets = wide
                          ? SizedBox(
                              height: boardHeight,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(flex: 7, child: board),
                                  const SizedBox(width: 8),
                                  Expanded(flex: 3, child: bigOrders),
                                ],
                              ),
                            )
                          : SizedBox(
                              height: boardHeight + 220,
                              child: Column(
                                children: [
                                  Expanded(flex: 3, child: board),
                                  const SizedBox(height: 8),
                                  Expanded(flex: 2, child: bigOrders),
                                ],
                              ),
                            );

                      return Scrollbar(
                        controller: _pageScroll,
                        thumbVisibility: kIsWeb,
                        child: CustomScrollView(
                          controller: _pageScroll,
                          primary: false,
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: ClampingScrollPhysics(),
                          ),
                          slivers: [
                            SliverToBoxAdapter(
                              child: _ConfirmedTakesPanel(
                                signals: confirmedTakes,
                                dirColor: _dirColor,
                                narrow: narrow,
                                onSelectPair: _selectPair,
                              ),
                            ),
                            const SliverToBoxAdapter(child: SizedBox(height: 8)),
                            SliverToBoxAdapter(
                              child: _PairSearchPanel(
                                controller: _search,
                                focusNode: _searchFocus,
                                query: _query,
                                suggestions: suggestions,
                                insight: insight,
                                onChanged: _onSearchChanged,
                                onSelect: _selectPair,
                                onClear: () {
                                  _search.clear();
                                  _onSearchChanged('');
                                },
                                dirColor: _dirColor,
                                narrow: narrow,
                              ),
                            ),
                            const SliverToBoxAdapter(child: SizedBox(height: 8)),
                            SliverToBoxAdapter(child: markets),
                            const SliverToBoxAdapter(child: SizedBox(height: 12)),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}

class _DeskScrollBehavior extends MaterialScrollBehavior {
  const _DeskScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics());
  }

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    // Keep native scrollbars via explicit Scrollbar widgets on key panes.
    return child;
  }
}

class _PairSearchPanel extends StatelessWidget {
  const _PairSearchPanel({
    required this.controller,
    required this.focusNode,
    required this.query,
    required this.suggestions,
    required this.insight,
    required this.onChanged,
    required this.onSelect,
    required this.onClear,
    required this.dirColor,
    required this.narrow,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String query;
  final List<String> suggestions;
  final PairInsight? insight;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSelect;
  final VoidCallback onClear;
  final Color Function(String) dirColor;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final showSuggestions =
        query.isNotEmpty && suggestions.isNotEmpty && insight?.pair != query.toUpperCase();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: AppTheme.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: controller,
            focusNode: focusNode,
            onChanged: onChanged,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Search pair (e.g. XAUUSD, gold, USDJPY)…',
              hintStyle: const TextStyle(color: AppTheme.muted, fontSize: 12),
              prefixIcon: const Icon(Icons.search, size: 18, color: AppTheme.muted),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear',
                      onPressed: onClear,
                      icon: const Icon(Icons.close, size: 16),
                    ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            ),
          ),
          if (showSuggestions) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: suggestions.take(8).map((pair) {
                return ActionChip(
                  label: Text(
                    pair,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  onPressed: () => onSelect(pair),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: AppTheme.ink,
                  side: const BorderSide(color: AppTheme.line),
                );
              }).toList(),
            ),
          ],
          if (insight != null) ...[
            const SizedBox(height: 8),
            _PairInsightCard(insight: insight!, dirColor: dirColor, narrow: narrow),
          ] else if (query.isNotEmpty && suggestions.isEmpty) ...[
            const SizedBox(height: 6),
            const Text(
              'No Exness pair matched that search.',
              style: TextStyle(color: AppTheme.muted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _PairInsightCard extends StatelessWidget {
  const _PairInsightCard({
    required this.insight,
    required this.dirColor,
    required this.narrow,
  });

  final PairInsight insight;
  final Color Function(String) dirColor;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final liveColor = dirColor(insight.liveSide);
    final learnedColor = dirColor(insight.learnedSide);
    final recentSide = insight.h6BuyUsd <= 0 && insight.h6SellUsd <= 0
        ? 'Neutral'
        : (insight.h6BuyUsd > insight.h6SellUsd * 1.2
            ? 'Buy'
            : insight.h6SellUsd > insight.h6BuyUsd * 1.2
                ? 'Sell'
                : 'Neutral');
    final recentColor = dirColor(recentSide);

    Widget cell(String title, List<String> lines, Color accent, {bool expand = true}) {
      final body = Container(
        width: expand ? null : double.infinity,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: AppTheme.ink,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w800,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 4),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  line,
                  style: const TextStyle(
                    color: AppTheme.muted,
                    fontSize: 11,
                    height: 1.25,
                  ),
                ),
              ),
          ],
        ),
      );
      return expand ? Expanded(child: body) : body;
    }

    final header = Row(
      children: [
        Text(
          insight.pair,
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
        ),
        const SizedBox(width: 8),
        Text(
          ExnessPairs.label(insight.pair),
          style: const TextStyle(color: AppTheme.muted, fontSize: 12),
        ),
        const Spacer(),
        Text(
          '${insight.liveGrade} · ${insight.liveConfidence}%',
          style: TextStyle(
            color: liveColor,
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
      ],
    );

    final windows = narrow
        ? Column(
            children: [
              cell(
                'NOW',
                [
                  '${insight.liveSide} lean',
                  'Buy ${MoneyFormat.usd(insight.liveBuyUsd)}',
                  'Sell ${MoneyFormat.usd(insight.liveSellUsd)}',
                  'Today ${MoneyFormat.usd(insight.liveDayVolumeUsd)}',
                ],
                liveColor,
                expand: false,
              ),
              const SizedBox(height: 6),
              cell(
                'LAST 6H',
                [
                  '$recentSide lean',
                  'Buy ${MoneyFormat.usd(insight.h6BuyUsd)}',
                  'Sell ${MoneyFormat.usd(insight.h6SellUsd)}',
                ],
                recentColor,
                expand: false,
              ),
              const SizedBox(height: 6),
              cell(
                '48H LEARNED',
                [
                  insight.hoursSampled < 3
                      ? 'Still learning…'
                      : '${insight.learnedSide} bias',
                  '${insight.hoursSampled}h sampled · ${insight.sampleCount} polls',
                  'Buy hits ${insight.learnedBuyHits} / Sell ${insight.learnedSellHits}',
                  insight.lastSample == null
                      ? 'No history yet'
                      : 'Updated ${MoneyFormat.asOf(insight.lastSample!)}',
                ],
                learnedColor,
                expand: false,
              ),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cell(
                'NOW',
                [
                  '${insight.liveSide} lean',
                  'Buy ${MoneyFormat.usd(insight.liveBuyUsd)} / Sell ${MoneyFormat.usd(insight.liveSellUsd)}',
                  'Today vol ${MoneyFormat.usd(insight.liveDayVolumeUsd)}',
                ],
                liveColor,
              ),
              const SizedBox(width: 6),
              cell(
                'LAST 6H',
                [
                  '$recentSide lean',
                  'Buy ${MoneyFormat.usd(insight.h6BuyUsd)} / Sell ${MoneyFormat.usd(insight.h6SellUsd)}',
                  '24h buy ${MoneyFormat.usd(insight.h24BuyUsd)} / sell ${MoneyFormat.usd(insight.h24SellUsd)}',
                ],
                recentColor,
              ),
              const SizedBox(width: 6),
              cell(
                '48H LEARNED',
                [
                  insight.hoursSampled < 3
                      ? 'Still learning…'
                      : '${insight.learnedSide} bias · ${insight.hoursSampled}h',
                  'Buy hits ${insight.learnedBuyHits} / Sell ${insight.learnedSellHits}',
                  insight.lastSample == null
                      ? 'No history yet — builds while desk runs'
                      : 'Last sample ${MoneyFormat.asOf(insight.lastSample!)}',
                ],
                learnedColor,
              ),
            ],
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: 4),
        Text(
          insight.summary,
          style: const TextStyle(color: AppTheme.muted, fontSize: 11, height: 1.3),
        ),
        const SizedBox(height: 8),
        windows,
      ],
    );
  }
}

class _LoadStatusBar extends StatelessWidget {
  const _LoadStatusBar({
    required this.step,
    required this.detail,
    required this.percent,
    required this.elapsedSec,
    required this.etaSec,
    required this.active,
  });

  final String step;
  final String detail;
  final double percent;
  final int elapsedSec;
  final int etaSec;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final etaText = !active
        ? 'Done'
        : etaSec <= 0
            ? 'finishing…'
            : '~${etaSec}s left';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppTheme.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$step · elapsed ${elapsedSec}s · $etaText',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            detail,
            style: const TextStyle(color: AppTheme.muted, fontSize: 12, height: 1.3),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: active ? (percent / 100).clamp(0.04, 1.0) : 1,
              minHeight: 7,
              backgroundColor: AppTheme.line,
              color: AppTheme.accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _DecisionBar extends StatelessWidget {
  const _DecisionBar({
    required this.direction,
    required this.directionColor,
    required this.grade,
    required this.confidence,
    required this.actionable,
    required this.confirming,
    required this.confirmingSide,
    required this.confirmingCount,
    required this.confirmingNeeded,
    required this.latchedSide,
    required this.reason,
    required this.instruction,
    required this.topAgree,
    required this.groupAgree,
    required this.sessionQuality,
    required this.battle,
    required this.asOf,
    required this.heldSince,
    required this.holdMinutes,
    required this.top,
    required this.covered,
    required this.total,
    required this.loading,
    required this.error,
    required this.notificationsAllowed,
    required this.notificationHint,
    required this.onEnableAlerts,
    required this.onRefresh,
    required this.showInstall,
    required this.installBusy,
    required this.onInstall,
    required this.onOpenPending,
    required this.pendingParkedCount,
    required this.narrow,
  });

  final String direction;
  final Color directionColor;
  final String grade;
  final int confidence;
  final bool actionable;
  final bool confirming;
  final String confirmingSide;
  final int confirmingCount;
  final int confirmingNeeded;
  final String latchedSide;
  final String reason;
  final String instruction;
  final int topAgree;
  final int groupAgree;
  final int sessionQuality;
  final bool battle;
  final String asOf;
  final String? heldSince;
  final int holdMinutes;
  final PairVolumeStat? top;
  final int covered;
  final int total;
  final bool loading;
  final String? error;
  final bool notificationsAllowed;
  final String? notificationHint;
  final VoidCallback onEnableAlerts;
  final VoidCallback? onRefresh;
  final bool showInstall;
  final bool installBusy;
  final VoidCallback onInstall;
  final VoidCallback onOpenPending;
  final int pendingParkedCount;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final badgeLabel = actionable
        ? 'CONFIRMED · TAKE ${direction.toUpperCase()}'
        : confirming
            ? 'CONFIRMING · ${confirmingSide.toUpperCase()} $confirmingCount/$confirmingNeeded'
            : battle
                ? 'NO FOCUS · BATTLE'
                : 'NO CONFIRMED FOCUS';
    final badgeColor = actionable
        ? directionColor
        : confirming
            ? AppTheme.accent
            : AppTheme.muted;
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: badgeColor),
      ),
      child: Text(
        badgeLabel,
        style: TextStyle(
          color: badgeColor,
          fontWeight: FontWeight.w900,
          fontSize: narrow ? 14 : 17,
          letterSpacing: 0.3,
        ),
      ),
    );

    final headline = actionable
        ? instruction
        : confirming
            ? 'Almost ready — confirming $confirmingSide ($confirmingCount/$confirmingNeeded)'
            : 'Do nothing now — wait for a confirmed TAKE';

    final detail = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          headline,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: narrow ? 13 : 15,
            height: 1.3,
            color: actionable ? directionColor : AppTheme.text,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          actionable
              ? 'Grade $grade · $confidence% · as of $asOf'
                  '${heldSince == null ? '' : ' · held since $heldSince'}'
                  '${top == null ? '' : ' · ${top!.pair}'}'
              : confirming
                  ? 'Engine likes $confirmingSide · needs $confirmingNeeded confirms · as of $asOf'
                  : 'Only confirmed TAKEs are shown above · as of $asOf',
          style: const TextStyle(color: AppTheme.muted, fontSize: 12, height: 1.25),
        ),
        if (actionable && top != null) ...[
          const SizedBox(height: 2),
          Text(
            '${top!.pair} · ${ExnessPairs.groupOf(top!.pair)} · '
            'Big buy ${MoneyFormat.usd(top!.buyUsd)} / '
            'Big sell ${MoneyFormat.usd(top!.sellUsd)} · '
            'Top-3 $topAgree/3 · group $groupAgree',
            style: TextStyle(
              color: directionColor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
          ),
        ],
        if (!actionable && reason.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            reason,
            style: const TextStyle(color: AppTheme.muted, fontSize: 11),
          ),
        ],
        if (error != null)
          Text(error!, style: const TextStyle(color: AppTheme.sell, fontSize: 11)),
        if (notificationHint != null && !notificationsAllowed) ...[
          const SizedBox(height: 2),
          Text(
            notificationHint!,
            style: const TextStyle(color: AppTheme.accent, fontSize: 11),
          ),
        ],
      ],
    );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton.icon(
          onPressed: onOpenPending,
          icon: const Icon(Icons.layers_outlined, size: 16),
          label: Text(
            narrow
                ? (pendingParkedCount > 0
                    ? 'Pending $pendingParkedCount'
                    : 'Pending')
                : (pendingParkedCount > 0
                    ? 'Pending · $pendingParkedCount aged'
                    : 'Pending'),
          ),
          style: TextButton.styleFrom(
            foregroundColor: AppTheme.accent,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
        ),
        if (showInstall) ...[
          TextButton.icon(
            onPressed: installBusy ? null : onInstall,
            icon: installBusy
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.install_desktop, size: 16),
            label: Text(narrow ? 'App' : 'Install app'),
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.accent,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              visualDensity: VisualDensity.compact,
              textStyle: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
        TextButton.icon(
          onPressed: onEnableAlerts,
          icon: Icon(
            notificationsAllowed
                ? Icons.notifications_active
                : Icons.notifications_none,
            size: 16,
            color: notificationsAllowed ? AppTheme.buy : AppTheme.accent,
          ),
          label: Text(
            notificationsAllowed
                ? (narrow ? 'ON' : 'Alerts ON')
                : (narrow ? 'Allow' : 'Allow alerts'),
          ),
          style: TextButton.styleFrom(
            foregroundColor:
                notificationsAllowed ? AppTheme.buy : AppTheme.accent,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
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

class _ConfirmedTakesPanel extends StatelessWidget {
  const _ConfirmedTakesPanel({
    required this.signals,
    required this.dirColor,
    required this.narrow,
    required this.onSelectPair,
  });

  final List<ApexSignal> signals;
  final Color Function(String) dirColor;
  final bool narrow;
  final ValueChanged<String> onSelectPair;

  @override
  Widget build(BuildContext context) {
    final shown = signals.take(narrow ? 4 : 6).toList();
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
          Text(
            'Ready decisions · last 3h · ${signals.length}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
          ),
          const SizedBox(height: 2),
          const Text(
            'Locked TAKEs only. Older than 3 hours auto-clear from this list.',
            style: TextStyle(color: AppTheme.muted, fontSize: 11),
          ),
          const SizedBox(height: 8),
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No recent TAKE — wait for a lock, or previous ones timed out.',
                style: TextStyle(color: AppTheme.muted, fontSize: 12),
              ),
            )
          else
            Column(
              children: [
                for (var index = 0; index < shown.length; index++) ...[
                  if (index > 0) const Divider(height: 1, color: AppTheme.line),
                  _ApexRow(
                    signal: shown[index],
                    color: dirColor(shown[index].side),
                    narrow: narrow,
                    onTap: () => onSelectPair(shown[index].pair),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _ApexRow extends StatelessWidget {
  const _ApexRow({
    required this.signal,
    required this.color,
    required this.narrow,
    required this.onTap,
  });

  final ApexSignal signal;
  final Color color;
  final bool narrow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            SizedBox(
              width: narrow ? 64 : 78,
              child: Text(
                MoneyFormat.clock(signal.at),
                style: const TextStyle(
                  color: AppTheme.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: Text(
                '${signal.pair} · ${ExnessPairs.label(signal.pair)}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
            Expanded(
              child: Text(
                signal.source == 'take' ? 'TAKE' : 'A+',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.accent,
                  fontWeight: FontWeight.w900,
                  fontSize: 11,
                ),
              ),
            ),
            Expanded(
              child: Text(
                signal.side.toUpperCase(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                ),
              ),
            ),
            Expanded(
              child: Text(
                '${signal.confidence}%',
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
            if (!narrow) ...[
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: Text(
                  'B ${MoneyFormat.usd(signal.buyUsd)} / S ${MoneyFormat.usd(signal.sellUsd)}',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: AppTheme.muted,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConfirmedFocusPanel extends StatelessWidget {
  const _ConfirmedFocusPanel({
    required this.actionable,
    required this.confirming,
    required this.confirmingSide,
    required this.confirmingCount,
    required this.confirmingNeeded,
    required this.side,
    required this.pair,
    required this.grade,
    required this.confidence,
    required this.instruction,
    required this.reason,
    required this.setups,
    required this.dirColor,
    required this.narrow,
    required this.onSelectPair,
  });

  final bool actionable;
  final bool confirming;
  final String confirmingSide;
  final int confirmingCount;
  final int confirmingNeeded;
  final String side;
  final String pair;
  final String grade;
  final int confidence;
  final String instruction;
  final String reason;
  final List<FocusAlert> setups;
  final Color Function(String) dirColor;
  final bool narrow;
  final ValueChanged<String> onSelectPair;

  @override
  Widget build(BuildContext context) {
    final color = actionable ? dirColor(side) : AppTheme.muted;
    final shown = setups.take(narrow ? 3 : 4).toList();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        14,
        actionable ? 16 : 12,
        14,
        actionable ? 16 : 12,
      ),
      decoration: BoxDecoration(
        color: actionable ? color.withValues(alpha: 0.12) : AppTheme.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: actionable ? color : AppTheme.line,
          width: actionable ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            actionable
                ? 'DO THIS NOW'
                : confirming
                    ? 'Not ready — still confirming'
                    : 'Wait — no action',
            style: TextStyle(
              color: actionable
                  ? color
                  : confirming
                      ? AppTheme.accent
                      : AppTheme.muted,
              fontWeight: FontWeight.w900,
              fontSize: narrow ? 13 : 14,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          if (actionable) ...[
            Text(
              side,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w900,
                fontSize: narrow ? 28 : 36,
                height: 1.05,
                letterSpacing: 0.5,
              ),
            ),
            Text(
              pair,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w900,
                fontSize: narrow ? 22 : 28,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$grade · $confidence% conviction',
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              instruction,
              style: const TextStyle(
                color: AppTheme.text,
                fontWeight: FontWeight.w700,
                fontSize: 13,
                height: 1.3,
              ),
            ),
            if (shown.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Also confirmed on this side',
                style: TextStyle(
                  color: AppTheme.muted,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < shown.length; i++)
                    InkWell(
                      onTap: () => onSelectPair(shown[i].pair),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        decoration: BoxDecoration(
                          color: AppTheme.ink,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: dirColor(shown[i].direction)
                                .withValues(alpha: 0.55),
                          ),
                        ),
                        child: Text(
                          '${shown[i].pair} · ${shown[i].grade}',
                          style: TextStyle(
                            color: dirColor(shown[i].direction),
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ] else if (confirming) ...[
            Text(
              'Quiet — $confirmingSide $confirmingCount/$confirmingNeeded',
              style: const TextStyle(
                color: AppTheme.accent,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Filled orders sound as they print, with the fill time. TAKE still waits for a lock.',
              style: TextStyle(color: AppTheme.muted, fontSize: 12),
            ),
          ] else ...[
            const Text(
              'A large fill sounds immediately, with its print time. TAKE still needs confirmation.',
              style: TextStyle(
                color: AppTheme.muted,
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (reason.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                reason,
                style: const TextStyle(color: AppTheme.muted, fontSize: 11),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _PairBoard extends StatelessWidget {
  const _PairBoard({required this.rows, required this.scrollController});

  final List<PairVolumeStat> rows;
  final ScrollController scrollController;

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
                'All Exness pairs · DIR only on clear edge · holds ~20 min',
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
                  child: Text('BIG BUY', style: _head, textAlign: TextAlign.right),
                ),
                Expanded(
                  flex: 2,
                  child: Text('BIG SELL', style: _head, textAlign: TextAlign.right),
                ),
                Expanded(
                  flex: 2,
                  child: Text('TODAY VOL', style: _head, textAlign: TextAlign.right),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppTheme.line),
          Expanded(
            child: Scrollbar(
              controller: scrollController,
              thumbVisibility: kIsWeb,
              child: ListView.builder(
              controller: scrollController,
              primary: false,
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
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
          ),
        ],
      ),
    );
  }
}

class _ReadyAttentionStrip extends StatefulWidget {
  const _ReadyAttentionStrip({
    required this.side,
    required this.pair,
    required this.grade,
    required this.confidence,
    required this.instruction,
    required this.dirColor,
  });

  final String side;
  final String pair;
  final String grade;
  final int confidence;
  final String instruction;
  final Color Function(String) dirColor;

  @override
  State<_ReadyAttentionStrip> createState() => _ReadyAttentionStripState();
}

class _ReadyAttentionStripState extends State<_ReadyAttentionStrip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.dirColor(widget.side);
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final t = _pulse.value;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14 + (t * 0.12)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color, width: 2 + t),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.25 + t * 0.25),
                blurRadius: 10 + t * 12,
                spreadRadius: t * 1.5,
              ),
            ],
          ),
          child: child,
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '⚠ ATTENTION · TAKE READY · ACT NOW',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 13,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${widget.side} ${widget.pair} · ${widget.grade} · ${widget.confidence}%',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 18,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            widget.instruction,
            style: const TextStyle(
              color: AppTheme.text,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderPrintStrip extends StatelessWidget {
  const _OrderPrintStrip({
    required this.alert,
    required this.dirColor,
  });

  final LiveAlert alert;
  final Color Function(String) dirColor;

  @override
  Widget build(BuildContext context) {
    final color = dirColor(alert.side);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'FILLED ORDER · ${MoneyFormat.signalTime(alert.at)}',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 12,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${alert.title} · ${alert.detail}',
            style: const TextStyle(
              color: AppTheme.text,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingNavButton extends StatelessWidget {
  const _PendingNavButton({
    required this.count,
    required this.parkedCount,
    required this.onOpen,
  });

  final int count;
  final int parkedCount;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final subtitle = count > 0
        ? '$count large walls'
            '${parkedCount > 0 ? ' · $parkedCount aged' : ''}'
        : 'Large resting buy/sell walls by price';
    return Material(
      color: AppTheme.panel,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: parkedCount > 0 ? AppTheme.accent : AppTheme.line,
              width: parkedCount > 0 ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.layers_outlined,
                color: parkedCount > 0 ? AppTheme.accent : AppTheme.muted,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Hidden pending orders',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color:
                            parkedCount > 0 ? AppTheme.accent : AppTheme.muted,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppTheme.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _BigOrderStrip extends StatelessWidget {
  const _BigOrderStrip({
    required this.orders,
    required this.scrollController,
  });

  final List<LargeOrder> orders;
  final ScrollController scrollController;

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
              'FILLED ORDERS · SIGNALS',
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
              'Only filled orders. Time is when the fill printed.',
              style: TextStyle(color: AppTheme.muted, fontSize: 11),
            ),
          ),
          const Divider(height: 1, color: AppTheme.line),
          Expanded(
            child: orders.isEmpty
                ? const Center(
                    child: Text(
                      'No filled orders yet',
                      style: TextStyle(color: AppTheme.muted, fontSize: 12),
                    ),
                  )
                : Scrollbar(
                    controller: scrollController,
                    thumbVisibility: kIsWeb,
                    child: ListView.builder(
                      controller: scrollController,
                      primary: false,
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: ClampingScrollPhysics(),
                      ),
                      itemCount: orders.length,
                      itemExtent: 34,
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
                                  MoneyFormat.signalTime(order.at),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11,
                                    color: AppTheme.text,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: Text(
                                  order.pair,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                    color: color,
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
