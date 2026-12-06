import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// Loud Web Audio beeps for TAKE / A+ so alerts are hard to miss.
class SoundService {
  web.AudioContext? _ctx;
  bool _unlocked = false;

  bool get unlocked => _unlocked;

  Future<void> unlock() async {
    if (!kIsWeb) return;
    try {
      _ctx ??= web.AudioContext();
      final ctx = _ctx!;
      if (ctx.state == 'suspended') {
        await ctx.resume().toDart.timeout(const Duration(seconds: 2));
      }
      _unlocked = true;
    } catch (_) {
      _unlocked = false;
    }
  }

  Future<void> playActionAlert({required bool isBuy}) async {
    if (!kIsWeb) return;
    try {
      await unlock();
      final ctx = _ctx;
      if (ctx == null) return;
      final t0 = ctx.currentTime;
      // Two full chirp bursts so TAKE cuts through other tabs.
      for (var burst = 0; burst < 2; burst++) {
        final base = t0 + burst * 0.7;
        await _tone(
          ctx,
          frequency: isBuy ? 880 : 520,
          durationSec: 0.14,
          gain: 0.14,
          startAt: base,
        );
        await _tone(
          ctx,
          frequency: isBuy ? 1175 : 390,
          durationSec: 0.18,
          gain: 0.15,
          startAt: base + 0.15,
        );
        await _tone(
          ctx,
          frequency: isBuy ? 1480 : 320,
          durationSec: 0.22,
          gain: 0.13,
          startAt: base + 0.34,
        );
      }
    } catch (_) {}
  }

  Future<void> playAPlusAlert({required bool isBuy}) async {
    if (!kIsWeb) return;
    try {
      await unlock();
      final ctx = _ctx;
      if (ctx == null) return;
      final t0 = ctx.currentTime;
      final baseFreq = isBuy ? 980.0 : 540.0;
      for (var i = 0; i < 5; i++) {
        await _tone(
          ctx,
          frequency: baseFreq + (i * 70),
          durationSec: 0.12,
          gain: 0.13,
          startAt: t0 + (i * 0.15),
        );
      }
      await _tone(
        ctx,
        frequency: isBuy ? 1320 : 360,
        durationSec: 0.28,
        gain: 0.14,
        startAt: t0 + 0.85,
      );
    } catch (_) {}
  }

  Future<void> playNag({required bool isBuy}) async {
    if (!kIsWeb) return;
    try {
      await unlock();
      final ctx = _ctx;
      if (ctx == null) return;
      final t0 = ctx.currentTime;
      await _tone(
        ctx,
        frequency: isBuy ? 990 : 440,
        durationSec: 0.16,
        gain: 0.12,
        startAt: t0,
      );
      await _tone(
        ctx,
        frequency: isBuy ? 1240 : 330,
        durationSec: 0.2,
        gain: 0.13,
        startAt: t0 + 0.2,
      );
    } catch (_) {}
  }

  Future<void> _tone(
    web.AudioContext ctx, {
    required double frequency,
    required double durationSec,
    required double gain,
    required double startAt,
  }) async {
    final osc = ctx.createOscillator();
    final amp = ctx.createGain();
    osc.type = 'square';
    osc.frequency.value = frequency;
    amp.gain.value = 0.0001;
    osc.connect(amp);
    amp.connect(ctx.destination);

    final peak = startAt + 0.015;
    final end = startAt + durationSec;
    amp.gain.setValueAtTime(0.0001, startAt);
    amp.gain.exponentialRampToValueAtTime(gain, peak);
    amp.gain.exponentialRampToValueAtTime(0.0001, end);
    osc.start(startAt);
    osc.stop(end + 0.02);
  }
}
