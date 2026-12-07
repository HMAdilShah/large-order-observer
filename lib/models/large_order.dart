enum OrderSide { buy, sell }

enum OrderStatus { open, filled, cancelled, partial }

class LargeOrder {
  const LargeOrder({
    required this.id,
    required this.pair,
    required this.sourceCoin,
    required this.side,
    required this.price,
    required this.sizeUsd,
    required this.filledUsd,
    required this.at,
    this.exchange = 'Hyperliquid',
    this.status = OrderStatus.open,
    this.source = 'hyperliquid',
    this.markPx = 0,
  });

  final String id;
  final String pair;
  final String sourceCoin;
  final OrderSide side;
  final double price;
  final double sizeUsd;
  final double filledUsd;
  final DateTime at;
  final String exchange;
  final OrderStatus status;
  final String source;
  /// Mark/mid when the wall was scanned — used for distance-to-magnet.
  final double markPx;

  double get displayUsd => filledUsd > 0 ? filledUsd : sizeUsd;

  bool get isBuy => side == OrderSide.buy;

  LargeOrder copyWith({
    double? filledUsd,
    OrderStatus? status,
    DateTime? at,
    double? markPx,
  }) {
    return LargeOrder(
      id: id,
      pair: pair,
      sourceCoin: sourceCoin,
      side: side,
      price: price,
      sizeUsd: sizeUsd,
      filledUsd: filledUsd ?? this.filledUsd,
      at: at ?? this.at,
      exchange: exchange,
      status: status ?? this.status,
      source: source,
      markPx: markPx ?? this.markPx,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'pair': pair,
        'sourceCoin': sourceCoin,
        'side': side.name,
        'price': price,
        'sizeUsd': sizeUsd,
        'filledUsd': filledUsd,
        'at': at.millisecondsSinceEpoch,
        'exchange': exchange,
        'status': status.name,
        'source': source,
        'markPx': markPx,
      };

  factory LargeOrder.fromJson(Map<String, dynamic> json) {
    return LargeOrder(
      id: '${json['id']}',
      pair: '${json['pair'] ?? ''}',
      sourceCoin: '${json['sourceCoin'] ?? ''}',
      side: '${json['side']}' == 'sell' ? OrderSide.sell : OrderSide.buy,
      price: (json['price'] as num?)?.toDouble() ?? 0,
      sizeUsd: (json['sizeUsd'] as num?)?.toDouble() ?? 0,
      filledUsd: (json['filledUsd'] as num?)?.toDouble() ?? 0,
      at: DateTime.fromMillisecondsSinceEpoch(
        (json['at'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      ),
      exchange: '${json['exchange'] ?? 'Hyperliquid'}',
      status: OrderStatus.values.firstWhere(
        (s) => s.name == '${json['status']}',
        orElse: () => OrderStatus.open,
      ),
      source: '${json['source'] ?? 'hyperliquid'}',
      markPx: (json['markPx'] as num?)?.toDouble() ?? 0,
    );
  }
}

class PairVolumeStat {
  const PairVolumeStat({
    required this.pair,
    required this.buyUsd,
    required this.sellUsd,
    required this.dayVolumeUsd,
    this.heldSide,
  });

  final String pair;
  final double buyUsd;
  final double sellUsd;
  final double dayVolumeUsd;
  final String? heldSide;

  double get totalFlow => buyUsd + sellUsd;

  OrderSide? get direction {
    final held = heldSide;
    if (held == 'Buy') return OrderSide.buy;
    if (held == 'Sell') return OrderSide.sell;
    if (buyUsd <= 0 && sellUsd <= 0) return null;
    if (buyUsd > sellUsd) return OrderSide.buy;
    if (sellUsd > buyUsd) return OrderSide.sell;
    return null;
  }

  String get directionLabel {
    if (heldSide == 'Buy' || heldSide == 'Sell' || heldSide == 'Neutral') {
      return heldSide!;
    }
    final d = direction;
    if (d == OrderSide.buy) return 'Buy';
    if (d == OrderSide.sell) return 'Sell';
    return 'Neutral';
  }
}
