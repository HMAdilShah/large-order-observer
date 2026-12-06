import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/exness_pairs.dart';

/// One A+ (or TAKE) signal kept for the rolling “so far” panel.
class ApexSignal {
  const ApexSignal({
    required this.pair,
    required this.side,
    required this.confidence,
    required this.grade,
    required this.buyUsd,
    required this.sellUsd,
    required this.dayVolumeUsd,
    required this.atMs,
    required this.source,
  });

  final String pair;
  final String side;
  final int confidence;
  final String grade;
  final double buyUsd;
  final double sellUsd;
  final double dayVolumeUsd;
  final int atMs;
  final String source; // setup | take

  DateTime get at => DateTime.fromMillisecondsSinceEpoch(atMs);

  String get key => '$pair|$side|$grade';

  Map<String, dynamic> toJson() => {
        'p': pair,
        's': side,
        'c': confidence,
        'g': grade,
        'b': buyUsd,
        'e': sellUsd,
        'd': dayVolumeUsd,
        't': atMs,
        'src': source,
      };

  factory ApexSignal.fromJson(Map<String, dynamic> json) {
    return ApexSignal(
      pair: '${json['p'] ?? ''}',
      side: '${json['s'] ?? 'Neutral'}',
      confidence: (json['c'] as num?)?.toInt() ?? 0,
      grade: '${json['g'] ?? 'A+'}',
      buyUsd: (json['b'] as num?)?.toDouble() ?? 0,
      sellUsd: (json['e'] as num?)?.toDouble() ?? 0,
      dayVolumeUsd: (json['d'] as num?)?.toDouble() ?? 0,
      atMs: (json['t'] as num?)?.toInt() ?? 0,
      source: '${json['src'] ?? 'setup'}',
    );
  }
}

/// Persists A+ / TAKE signals for ~48h so the desk can show “so far”.
class ApexSignalLog {
  ApexSignalLog();

  static const prefsKey = 'apexSignalsV1';
  static const retentionMs = 48 * 60 * 60 * 1000;
  static const dedupeMs = 12 * 60 * 1000;
  static const maxItems = 48;

  final List<ApexSignal> _items = [];
  bool _dirty = false;

  List<ApexSignal> get items => List.unmodifiable(_items);

  /// Returns true when a brand-new A+ alert should fire.
  bool record(ApexSignal signal) {
    if (ExnessPairs.allPairs.contains(signal.pair) == false) return false;
    if (signal.grade != 'A+' &&
        signal.grade != 'A' &&
        signal.source != 'take') {
      return false;
    }
    if (signal.side != 'Buy' && signal.side != 'Sell') return false;

    final cutoff = DateTime.now().millisecondsSinceEpoch - retentionMs;
    _items.removeWhere((s) => s.atMs < cutoff);

    final existing = _items.indexWhere(
      (s) =>
          s.key == signal.key &&
          (signal.atMs - s.atMs).abs() < dedupeMs,
    );
    if (existing >= 0) {
      // Refresh the latest reading for the same A+ lean.
      _items[existing] = signal;
      _items.sort((a, b) => b.atMs.compareTo(a.atMs));
      _dirty = true;
      return false;
    }

    _items.insert(0, signal);
    if (_items.length > maxItems) {
      _items.removeRange(maxItems, _items.length);
    }
    _dirty = true;
    return true;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(prefsKey);
    _items.clear();
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final cutoff = DateTime.now().millisecondsSinceEpoch - retentionMs;
      for (final row in decoded) {
        if (row is! Map) continue;
        final signal = ApexSignal.fromJson(
          row.map((k, v) => MapEntry('$k', v)),
        );
        if (signal.atMs >= cutoff &&
            ExnessPairs.allPairs.contains(signal.pair)) {
          _items.add(signal);
        }
      }
      _items.sort((a, b) => b.atMs.compareTo(a.atMs));
    } catch (_) {
      _items.clear();
    }
  }

  Future<void> save({bool force = false}) async {
    if (!_dirty && !force) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      prefsKey,
      jsonEncode(_items.map((s) => s.toJson()).toList()),
    );
    _dirty = false;
  }
}
