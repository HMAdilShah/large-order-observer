import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// Short Web Audio beeps for new TAKE actions (no sound files required).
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
        // resume() can hang until a user gesture — never block the desk.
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

      // Two-tone chirp so TAKE is hard to miss.
      await _tone(
        ctx,
        frequency: isBuy ? 880 : 620,
        durationSec: 0.12,
        gain: 0.09,
        startAt: ctx.currentTime,
      );
      await _tone(
        ctx,
        frequency: isBuy ? 1175 : 440,
        durationSec: 0.18,
        gain: 0.1,
        startAt: ctx.currentTime + 0.14,
      );
      await _tone(
        ctx,
        frequency: isBuy ? 1320 : 380,
        durationSec: 0.2,
        gain: 0.08,
        startAt: ctx.currentTime + 0.34,
      );
    } catch (_) {}
  }

  /// Louder triple chirp for new A+ setups.
  Future<void> playAPlusAlert({required bool isBuy}) async {
    if (!kIsWeb) return;
    try {
      await unlock();
      final ctx = _ctx;
      if (ctx == null) return;
      final base = isBuy ? 920.0 : 560.0;
      for (var i = 0; i < 3; i++) {
        await _tone(
          ctx,
          frequency: base + (i * 80),
          durationSec: 0.11,
          gain: 0.1,
          startAt: ctx.currentTime + (i * 0.16),
        );
      }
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
    osc.type = 'sine';
    osc.frequency.value = frequency;
    amp.gain.value = 0.0001;
    osc.connect(amp);
    amp.connect(ctx.destination);

    final peak = startAt + 0.02;
    final end = startAt + durationSec;
    amp.gain.setValueAtTime(0.0001, startAt);
    amp.gain.exponentialRampToValueAtTime(gain, peak);
    amp.gain.exponentialRampToValueAtTime(0.0001, end);
    osc.start(startAt);
    osc.stop(end + 0.02);
  }
}
