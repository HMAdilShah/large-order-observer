import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/large_order.dart';
import 'exness_pairs.dart';

class MarketCoin {
  const MarketCoin({
    required this.coin,
    required this.pair,
    required this.dex,
    required this.dayVolumeUsd,
    this.markPx = 0,
  });

  final String coin;
  final String pair;
  final String dex;
  final double dayVolumeUsd;
  final double markPx;
}

typedef FeedProgress = void Function(String detail, double percent);

class HyperliquidClient {
  HyperliquidClient({http.Client? client}) : _client = client ?? http.Client();

  static const _endpoint = 'https://api.hyperliquid.xyz/info';
  static const silentWallet = '0xecb63caa47c7c4e77f60f1ce858cf28dc2b82b00';
  static const _requestTimeout = Duration(seconds: 6);
  /// Keep wall scans fast enough to finish under the desk timeout.
  static const defaultWallMarkets = 40;

  /// Always scan these before the rest of the book so a gold or index
  /// print is not stuck behind a 40-market sweep.
  static const priorityPairs = {
    'XAUUSD',
    'XAGUSD',
    'XPTUSD',
    'US500',
    'USTEC',
    'US30',
    'USOIL',
    'UKOIL',
  };

  /// Fast first-paint dexes, then the rest.
  static const _priorityDexes = ['xyz', 'cash', 'flx', ''];
  static const _allDexes = [
    'xyz',
    'cash',
    'flx',
    '',
    'vntl',
    'hyna',
    'km',
    'mkts',
    'para',
    'io',
    'abcd',
  ];

  final http.Client _client;

  Future<dynamic> _post(Map<String, dynamic> body) async {
    final res = await _client
        .post(
          Uri.parse(_endpoint),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(_requestTimeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Hyperliquid HTTP ${res.statusCode}');
    }
    return jsonDecode(res.body);
  }

  static bool isLetterMarket(String coin) {
    final name = coin.trim();
    if (!name.startsWith('@')) return true;
    final rest = name.substring(1);
    if (rest.isEmpty) return false;
    return RegExp(r'[A-Za-z]').hasMatch(rest);
  }

  Future<void> _loadDexInto(
    String dex,
    Map<String, MarketCoin> found,
  ) async {
    try {
      final body = <String, dynamic>{'type': 'metaAndAssetCtxs'};
      if (dex.isNotEmpty) body['dex'] = dex;
      final data = await _post(body);
      if (data is! List || data.length < 2) return;
      final meta = data[0];
      final ctxs = data[1];
      if (meta is! Map || ctxs is! List) return;
      final universe = meta['universe'];
      if (universe is! List) return;
      for (var i = 0; i < universe.length && i < ctxs.length; i++) {
        final asset = universe[i];
        final ctx = ctxs[i];
        if (asset is! Map || ctx is! Map) continue;
        final name = '${asset['name'] ?? ''}';
        if (!isLetterMarket(name)) continue;
        final pair = ExnessPairs.of(name);
        if (pair == null) continue;
        final day = double.tryParse('${ctx['dayNtlVlm']}') ?? 0;
        final mark = double.tryParse('${ctx['markPx']}') ?? 0;
        final key = '$dex|$name';
        final prior = found[key];
        if (prior == null || day > prior.dayVolumeUsd) {
          found[key] = MarketCoin(
            coin: name,
            pair: pair,
            dex: dex,
            dayVolumeUsd: day,
            markPx: mark,
          );
        }
      }
    } catch (_) {}
  }

  Future<List<MarketCoin>> discoverExnessMarkets({
    FeedProgress? onProgress,
    bool priorityOnly = false,
  }) async {
    final found = <String, MarketCoin>{};
    final dexes = priorityOnly ? _priorityDexes : _allDexes;
    var done = 0;
    await Future.wait(dexes.map((dex) async {
      await _loadDexInto(dex, found);
      done += 1;
      onProgress?.call(
        'Market catalog ${dex.isEmpty ? 'main' : dex} · $done/${dexes.length}',
        8 + (done / dexes.length) * 22,
      );
    }));
    final list = found.values.toList()
      ..sort((a, b) => b.dayVolumeUsd.compareTo(a.dayVolumeUsd));
    return list;
  }

  /// Metals and indices first, then the busiest remaining books.
  List<MarketCoin> priorityMarkets(
    List<MarketCoin> markets, {
    int max = 8,
  }) {
    final best = bestMarketPerPair(markets);
    final pinned = <MarketCoin>[];
    final rest = <MarketCoin>[];
    for (final market in best) {
      if (priorityPairs.contains(market.pair)) {
        pinned.add(market);
      } else {
        rest.add(market);
      }
    }
    final ordered = [...pinned, ...rest];
    if (ordered.length <= max) return ordered;
    return ordered.sublist(0, max);
  }

  List<MarketCoin> bestMarketPerPair(List<MarketCoin> markets) {
    final best = <String, MarketCoin>{};
    for (final market in markets) {
      final prior = best[market.pair];
      if (prior == null || market.dayVolumeUsd > prior.dayVolumeUsd) {
        best[market.pair] = market;
      }
    }
    final list = best.values.toList()
      ..sort((a, b) => b.dayVolumeUsd.compareTo(a.dayVolumeUsd));
    return list;
  }

  List<PairVolumeStat> volumesFromMarkets(List<MarketCoin> markets) {
    final volumes = <String, double>{
      for (final pair in ExnessPairs.allPairs) pair: 0.0,
    };
    for (final market in markets) {
      volumes[market.pair] = (volumes[market.pair] ?? 0) + market.dayVolumeUsd;
    }
    return volumes.entries
        .map(
          (e) => PairVolumeStat(
            pair: e.key,
            buyUsd: 0,
            sellUsd: 0,
            dayVolumeUsd: e.value,
          ),
        )
        .toList()
      ..sort((a, b) {
        final live = b.dayVolumeUsd.compareTo(a.dayVolumeUsd);
        if (live != 0) return live;
        return a.pair.compareTo(b.pair);
      });
  }

  Future<List<LargeOrder>> fetchBookWalls(
    List<MarketCoin> markets, {
    double minUsd = 50000,
    int maxMarkets = defaultWallMarkets,
    FeedProgress? onProgress,
  }) async {
    final picked = bestMarketPerPair(markets).take(maxMarkets).toList();
    final map = <String, LargeOrder>{};
    final chunkSize = 12;
    for (var i = 0; i < picked.length; i += chunkSize) {
      final end = i + chunkSize > picked.length ? picked.length : i + chunkSize;
      final slice = picked.sublist(i, end);
      onProgress?.call(
        'Scanning books $end/${picked.length}',
        40 + (end / picked.length) * 45,
      );
      final part = await Future.wait(slice.map((market) async {
        try {
          final body = <String, dynamic>{
            'type': 'l2Book',
            'coin': market.coin,
          };
          if (market.dex.isNotEmpty) body['dex'] = market.dex;
          final data = await _post(body);
          return _wallsFromBook(data, market, minUsd);
        } catch (_) {
          return <LargeOrder>[];
        }
      }));
      for (final list in part) {
        for (final order in list) {
          map[order.id] = order;
        }
      }
    }
    return map.values.toList()..sort((a, b) => b.sizeUsd.compareTo(a.sizeUsd));
  }

  List<LargeOrder> _wallsFromBook(
    dynamic data,
    MarketCoin market,
    double minUsd,
  ) {
    if (data is! Map) return [];
    final levels = data['levels'];
    if (levels is! List || levels.length < 2) return [];
    final now = DateTime.now();
    final out = <LargeOrder>[];

    // Deep enough for magnets, light enough to stay under API timeouts.
    const maxLevels = 40;
    void readSide(dynamic sideLevels, OrderSide side) {
      if (sideLevels is! List) return;
      for (var i = 0; i < sideLevels.length && i < maxLevels; i++) {
        final row = sideLevels[i];
        if (row is! Map) continue;
        final price = double.tryParse('${row['px']}') ?? 0;
        final size = double.tryParse('${row['sz']}') ?? 0;
        final usd = price * size;
        if (!(usd >= minUsd)) continue;
        out.add(
          LargeOrder(
            id: 'book:${market.dex}:${market.coin}:${side.name}:$price',
            pair: market.pair,
            sourceCoin: market.coin,
            side: side,
            price: price,
            sizeUsd: usd,
            filledUsd: 0,
            at: now,
            status: OrderStatus.open,
            source: 'book',
            exchange: 'Hyperliquid book',
            markPx: market.markPx,
          ),
        );
      }
    }

    readSide(levels[0], OrderSide.buy);
    readSide(levels[1], OrderSide.sell);
    return out;
  }

  Future<List<LargeOrder>> fetchSilentWhaleOrders({
    double minUsd = 50000,
    FeedProgress? onProgress,
  }) async {
    onProgress?.call('Checking silent whale book…', 88);
    final results = await Future.wait(_allDexes.map((dex) async {
      try {
        final body = <String, dynamic>{
          'type': 'frontendOpenOrders',
          'user': silentWallet,
        };
        if (dex.isNotEmpty) body['dex'] = dex;
        final data = await _post(body);
        if (data is! List) return <LargeOrder>[];
        return data
            .map((row) => _orderFromRow(row, dex, minUsd))
            .whereType<LargeOrder>()
            .toList();
      } catch (_) {
        return <LargeOrder>[];
      }
    }));
    final map = <String, LargeOrder>{};
    for (final list in results) {
      for (final order in list) {
        map[order.id] = order;
      }
    }
    return map.values.toList();
  }

  LargeOrder? _orderFromRow(dynamic row, String dex, double minUsd) {
    if (row is! Map) return null;
    final coin = '${row['coin'] ?? ''}';
    if (!isLetterMarket(coin)) return null;
    final pair = ExnessPairs.of(coin);
    if (pair == null) return null;

    final price = double.tryParse('${row['limitPx']}') ?? 0;
    final size = double.tryParse('${row['sz']}') ?? 0;
    final usd = price * size;
    if (!(usd >= minUsd)) return null;

    final oid = row['oid'];
    if (oid == null) return null;
    final sideRaw = '${row['side']}'.toUpperCase();
    final side = sideRaw == 'A' || sideRaw == 'ASK' || sideRaw == 'SELL'
        ? OrderSide.sell
        : OrderSide.buy;
    final ts = (row['timestamp'] as num?)?.toInt();
    return LargeOrder(
      id: 'whale:${dex.isEmpty ? '' : '$dex:'}$oid',
      pair: pair,
      sourceCoin: coin,
      side: side,
      price: price,
      sizeUsd: usd,
      filledUsd: 0,
      at: DateTime.fromMillisecondsSinceEpoch(
        ts == null
            ? DateTime.now().millisecondsSinceEpoch
            : (ts < 1e12 ? ts * 1000 : ts),
      ),
      status: OrderStatus.open,
      source: 'whale',
    );
  }

  Future<({List<MarketCoin> markets, List<PairVolumeStat> volumes})>
      fetchMarketSnapshot({
    FeedProgress? onProgress,
    bool priorityOnly = false,
  }) async {
    onProgress?.call('Loading Exness market catalog…', 5);
    final markets = await discoverExnessMarkets(
      onProgress: onProgress,
      priorityOnly: priorityOnly,
    );
    onProgress?.call(
      'Mapped ${markets.length} live feeds across ${ExnessPairs.allPairs.length} Exness pairs',
      32,
    );
    return (markets: markets, volumes: volumesFromMarkets(markets));
  }

  /// Recent public large fills — market often continues in that direction.
  Future<List<LargeOrder>> fetchRecentLargeTrades(
    List<MarketCoin> markets, {
    double minUsd = 50000,
    int maxMarkets = 12,
    int lookbackMs = 20 * 60 * 1000,
    FeedProgress? onProgress,
  }) async {
    onProgress?.call('Scanning recent large fills…', 78);
    final picked = priorityMarkets(markets, max: maxMarkets);
    final cutoff = DateTime.now().millisecondsSinceEpoch - lookbackMs;
    final map = <String, LargeOrder>{};
    const chunkSize = 4;
    for (var i = 0; i < picked.length; i += chunkSize) {
      final end = i + chunkSize > picked.length ? picked.length : i + chunkSize;
      final slice = picked.sublist(i, end);
      onProgress?.call(
        'Recent fills $end/${picked.length}',
        78 + (end / picked.length) * 8,
      );
      final part = await Future.wait(slice.map((market) async {
        try {
          final body = <String, dynamic>{
            'type': 'recentTrades',
            'coin': market.coin,
          };
          if (market.dex.isNotEmpty) body['dex'] = market.dex;
          final data = await _post(body);
          if (data is! List) return <LargeOrder>[];
          final out = <LargeOrder>[];
          for (final row in data) {
            if (row is! Map) continue;
            final price = double.tryParse('${row['px']}') ?? 0;
            final size = double.tryParse('${row['sz']}') ?? 0;
            final usd = price * size;
            if (!(usd >= minUsd)) continue;
            final ts = (row['time'] as num?)?.toInt() ?? 0;
            final atMs = ts <= 0
                ? DateTime.now().millisecondsSinceEpoch
                : (ts < 1e12 ? ts * 1000 : ts);
            if (atMs < cutoff) continue;
            final sideRaw = '${row['side']}'.toUpperCase();
            final side = sideRaw == 'A' || sideRaw == 'ASK' || sideRaw == 'SELL'
                ? OrderSide.sell
                : OrderSide.buy;
            final tid = row['tid'] ?? row['hash'] ?? '$price-$size-$atMs';
            out.add(
              LargeOrder(
                id: 'fill:${market.dex}:${market.coin}:$tid',
                pair: market.pair,
                sourceCoin: market.coin,
                side: side,
                price: price,
                sizeUsd: usd,
                filledUsd: usd,
                at: DateTime.fromMillisecondsSinceEpoch(atMs),
                status: OrderStatus.filled,
                source: 'fill',
                exchange: 'Hyperliquid fill',
                markPx: market.markPx,
              ),
            );
          }
          return out;
        } catch (_) {
          return <LargeOrder>[];
        }
      }));
      for (final list in part) {
        for (final order in list) {
          map[order.id] = order;
        }
      }
    }
    return map.values.toList();
  }

  /// Silent-wallet recent large fills (already executed).
  Future<List<LargeOrder>> fetchSilentWhaleFills({
    double minUsd = 50000,
    int lookbackMs = 45 * 60 * 1000,
    FeedProgress? onProgress,
  }) async {
    onProgress?.call('Checking recent whale fills…', 88);
    try {
      final data = await _post({
        'type': 'userFills',
        'user': silentWallet,
        'aggregateByTime': true,
      });
      if (data is! List) return [];
      final cutoff = DateTime.now().millisecondsSinceEpoch - lookbackMs;
      final out = <LargeOrder>[];
      for (final row in data) {
        if (row is! Map) continue;
        final coin = '${row['coin'] ?? ''}';
        if (!isLetterMarket(coin)) continue;
        final pair = ExnessPairs.of(coin);
        if (pair == null) continue;
        final price = double.tryParse('${row['px']}') ?? 0;
        final size = double.tryParse('${row['sz']}') ?? 0;
        final usd = price * size;
        if (!(usd >= minUsd)) continue;
        final ts = (row['time'] as num?)?.toInt() ?? 0;
        final atMs = ts <= 0
            ? DateTime.now().millisecondsSinceEpoch
            : (ts < 1e12 ? ts * 1000 : ts);
        if (atMs < cutoff) continue;
        final sideRaw = '${row['side']}'.toUpperCase();
        final side = sideRaw == 'A' || sideRaw == 'ASK' || sideRaw == 'SELL'
            ? OrderSide.sell
            : OrderSide.buy;
        final tid = row['tid'] ?? row['oid'] ?? '$coin-$atMs';
        out.add(
          LargeOrder(
            id: 'whalefill:$tid',
            pair: pair,
            sourceCoin: coin,
            side: side,
            price: price,
            sizeUsd: usd,
            filledUsd: usd,
            at: DateTime.fromMillisecondsSinceEpoch(atMs),
            status: OrderStatus.filled,
            source: 'whalefill',
            exchange: 'Hyperliquid whale fill',
          ),
        );
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  /// Gold, silver, and the main indices: book plus the last few minutes of fills.
  Future<List<LargeOrder>> fetchPriorityPrints(
    List<MarketCoin> markets, {
    double minUsd = 50000,
  }) async {
    final picked = priorityMarkets(markets);
    if (picked.isEmpty) return [];
    final parts = await Future.wait([
      fetchBookWalls(
        picked,
        minUsd: minUsd,
        maxMarkets: picked.length,
      ),
      fetchRecentLargeTrades(
        picked,
        minUsd: minUsd,
        maxMarkets: picked.length,
        lookbackMs: 3 * 60 * 1000,
      ),
    ]);
    final map = <String, LargeOrder>{};
    for (final list in parts) {
      for (final order in list) {
        map[order.id] = order;
      }
    }
    return map.values.toList();
  }

  /// Core desk feed: resting walls + open whale orders only (fast/reliable).
  Future<List<LargeOrder>> fetchOrderSnapshot(
    List<MarketCoin> markets, {
    double minUsd = 50000,
    int maxMarkets = defaultWallMarkets,
    FeedProgress? onProgress,
  }) async {
    final parts = await Future.wait([
      fetchBookWalls(
        markets,
        minUsd: minUsd,
        maxMarkets: maxMarkets,
        onProgress: onProgress,
      ),
      fetchSilentWhaleOrders(minUsd: minUsd, onProgress: onProgress),
    ]);
    final map = <String, LargeOrder>{};
    for (final list in parts) {
      for (final order in list) {
        map[order.id] = order;
      }
    }
    onProgress?.call('Walls ready · ${map.length} large levels', 92);
    return map.values.toList()
      ..sort((a, b) => b.displayUsd.compareTo(a.displayUsd));
  }

  /// Recent executed large fills — merge after walls so timeouts never empty the desk.
  Future<List<LargeOrder>> fetchFillSnapshot(
    List<MarketCoin> markets, {
    double minUsd = 50000,
    FeedProgress? onProgress,
  }) async {
    final parts = await Future.wait([
      fetchRecentLargeTrades(
        markets,
        minUsd: minUsd,
        maxMarkets: 12,
        onProgress: onProgress,
      ),
      fetchSilentWhaleFills(minUsd: minUsd, onProgress: onProgress),
    ]);
    final map = <String, LargeOrder>{};
    for (final list in parts) {
      for (final order in list) {
        map[order.id] = order;
      }
    }
    onProgress?.call('Fills ready · ${map.length} large fills', 98);
    return map.values.toList()
      ..sort((a, b) => b.displayUsd.compareTo(a.displayUsd));
  }

  Future<({List<LargeOrder> orders, List<PairVolumeStat> volumes})>
      fetchAutonomousFeed({double minUsd = 50000}) async {
    final snap = await fetchMarketSnapshot();
    final orders = await fetchOrderSnapshot(snap.markets, minUsd: minUsd);
    return (orders: orders, volumes: snap.volumes);
  }

  void close() => _client.close();
}
