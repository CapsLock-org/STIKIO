import '../l10n/locale_controller.dart';

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Bruitages intégrés, synthétisés par l'appli : aucun fichier à télécharger
/// et aucun droit d'auteur à gérer.
enum SoundFx {
  boing('🌀'),
  pop('🫧'),
  ding('🔔'),
  coin('🪙'),
  tada('🎉'),
  buzzer('❌'),
  sadTrombone('😢'),
  laser('⚡'),
  whoosh('💨'),
  drumroll('🥁'),
  slide('📈'),
  alarm('🚨'),
  crickets('🦗'),
  heartbeat('💓'),
  applause('👏');

  const SoundFx(this.emoji);
  final String emoji;

  /// Nom affiché, dans la langue courante.
  String get label => switch (this) {
    boing => tr.fxBoing,
    pop => tr.fxPop,
    ding => tr.fxDing,
    coin => tr.fxCoin,
    tada => tr.fxTada,
    buzzer => tr.fxBuzzer,
    sadTrombone => tr.fxSadTrombone,
    laser => tr.fxLaser,
    whoosh => tr.fxWhoosh,
    drumroll => tr.fxDrumroll,
    slide => tr.fxSlide,
    alarm => tr.fxAlarm,
    crickets => tr.fxCrickets,
    heartbeat => tr.fxHeartbeat,
    applause => tr.fxApplause,
  };
}

class SoundFxLibrary {
  static const int sampleRate = 44100;

  /// Fichier WAV du bruitage (généré une seule fois puis mis en cache).
  static Future<File> file(SoundFx fx) async {
    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}/sfx');
    await dir.create(recursive: true);
    final f = File('${dir.path}/${fx.name}.wav');
    if (!await f.exists() || await f.length() < 64) {
      await f.writeAsBytes(wav(synth(fx)), flush: true);
    }
    return f;
  }

  /// WAV PCM 16 bits mono.
  static Uint8List wav(Float64List samples, {int rate = sampleRate}) {
    final dataLen = samples.length * 2;
    final b = ByteData(44 + dataLen);
    void str(int o, String s) {
      for (var i = 0; i < s.length; i++) {
        b.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    b.setUint32(4, 36 + dataLen, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little); // PCM
    b.setUint16(22, 1, Endian.little); // mono
    b.setUint32(24, rate, Endian.little);
    b.setUint32(28, rate * 2, Endian.little);
    b.setUint16(32, 2, Endian.little);
    b.setUint16(34, 16, Endian.little);
    str(36, 'data');
    b.setUint32(40, dataLen, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      final v = (samples[i].clamp(-1.0, 1.0) * 32767).round();
      b.setInt16(44 + i * 2, v, Endian.little);
    }
    return b.buffer.asUint8List();
  }

  /// Génère le bruitage, normalisé à 0,9 de crête.
  static Float64List synth(SoundFx fx) {
    final s = switch (fx) {
      SoundFx.boing => _boing(),
      SoundFx.pop => _pop(),
      SoundFx.ding => _ding(),
      SoundFx.coin => _coin(),
      SoundFx.tada => _tada(),
      SoundFx.buzzer => _buzzer(),
      SoundFx.sadTrombone => _sadTrombone(),
      SoundFx.laser => _laser(),
      SoundFx.whoosh => _whoosh(),
      SoundFx.drumroll => _drumroll(),
      SoundFx.slide => _slide(),
      SoundFx.alarm => _alarm(),
      SoundFx.crickets => _crickets(),
      SoundFx.heartbeat => _heartbeat(),
      SoundFx.applause => _applause(),
    };
    var peak = 0.0;
    for (final v in s) {
      peak = math.max(peak, v.abs());
    }
    if (peak > 0) {
      final g = 0.9 / peak;
      for (var i = 0; i < s.length; i++) {
        s[i] *= g;
      }
    }
    // Micro-fondus anti-clic.
    final f = math.min(s.length ~/ 2, 64);
    for (var i = 0; i < f; i++) {
      s[i] *= i / f;
      s[s.length - 1 - i] *= i / f;
    }
    return s;
  }

  // ------------------------------------------------------------------ utils

  static const double _tau = 2 * math.pi;

  static Float64List _buffer(double seconds) =>
      Float64List((seconds * sampleRate).round());

  /// Onde « cuivrée » : somme d'harmoniques décroissantes.
  static double _brass(
    double phase, {
    int harmonics = 6,
    double rolloff = 1.0,
  }) {
    var v = 0.0;
    for (var k = 1; k <= harmonics; k++) {
      v += math.sin(phase * k) / math.pow(k, rolloff);
    }
    return v * 0.5;
  }

  /// Onde carrée adoucie (harmoniques impaires).
  static double _softSquare(double phase) =>
      math.sin(phase) + math.sin(3 * phase) / 3 + math.sin(5 * phase) / 5;

  /// Enveloppe attaque / relâche linéaires dans [0, len].
  static double _ar(
    double t,
    double len, {
    double attack = 0.01,
    double release = 0.05,
  }) {
    if (t < 0 || t > len) return 0;
    if (t < attack) return t / attack;
    if (t > len - release) return math.max(0.0, (len - t) / release);
    return 1;
  }

  /// Ajoute une note à fréquence (éventuellement variable) dans [s].
  static void _note(
    Float64List s,
    double start,
    double len,
    double Function(double t) freq,
    double Function(double phase) wave, {
    double gain = 1,
    double attack = 0.01,
    double release = 0.05,
    double decay = 0,
  }) {
    final i0 = (start * sampleRate).round();
    final n = (len * sampleRate).round();
    var phase = 0.0;
    for (var i = 0; i < n && i0 + i < s.length; i++) {
      final t = i / sampleRate;
      phase += _tau * freq(t) / sampleRate;
      final env =
          _ar(t, len, attack: attack, release: release) *
          (decay > 0 ? math.exp(-decay * t) : 1);
      s[i0 + i] += gain * env * wave(phase);
    }
  }

  // ---------------------------------------------------------------- recettes

  static Float64List _boing() {
    final s = _buffer(0.9);
    _note(
      s,
      0,
      0.9,
      (t) =>
          170 +
          90 * math.sin(_tau * 11 * t) * math.exp(-3 * t) +
          80 * math.exp(-7 * t),
      (p) => math.sin(p) + 0.35 * math.sin(2 * p),
      decay: 3.2,
      attack: 0.005,
      release: 0.1,
    );
    return s;
  }

  static Float64List _pop() {
    final s = _buffer(0.14);
    _note(
      s,
      0,
      0.14,
      (t) => 180 + 900 * math.exp(-t * 28),
      math.sin,
      decay: 30,
      attack: 0.002,
      release: 0.02,
    );
    return s;
  }

  static Float64List _ding() {
    final s = _buffer(1.6);
    const base = 880.0;
    const partials = [(1.0, 1.0, 2.2), (2.76, 0.4, 3.5), (5.4, 0.2, 6.0)];
    for (final (ratio, amp, dec) in partials) {
      _note(
        s,
        0,
        1.6,
        (_) => base * ratio,
        math.sin,
        gain: amp,
        decay: dec,
        attack: 0.004,
        release: 0.05,
      );
    }
    return s;
  }

  static Float64List _coin() {
    final s = _buffer(0.55);
    _note(
      s,
      0,
      0.08,
      (_) => 988,
      _softSquare,
      gain: 0.6,
      attack: 0.002,
      release: 0.005,
    );
    _note(
      s,
      0.08,
      0.47,
      (_) => 1319,
      _softSquare,
      gain: 0.6,
      decay: 5,
      attack: 0.002,
      release: 0.08,
    );
    return s;
  }

  static Float64List _tada() {
    final s = _buffer(1.7);
    double vib(double f, double t) =>
        f * (1 + 0.006 * math.sin(_tau * 5.5 * t));
    final arp = [523.25, 659.25, 783.99];
    for (var i = 0; i < arp.length; i++) {
      _note(
        s,
        i * 0.1,
        0.12,
        (t) => arp[i],
        (p) => _brass(p),
        gain: 0.7,
        release: 0.03,
      );
    }
    for (final f in [523.25, 659.25, 783.99, 1046.5]) {
      _note(
        s,
        0.34,
        1.3,
        (t) => vib(f, t),
        (p) => _brass(p),
        gain: 0.45,
        decay: 1.6,
        attack: 0.02,
        release: 0.25,
      );
    }
    return s;
  }

  static Float64List _buzzer() {
    final s = _buffer(0.85);
    for (final start in [0.0, 0.45]) {
      _note(s, start, 0.36, (_) => 110, _softSquare, gain: 0.6, release: 0.02);
      _note(
        s,
        start,
        0.36,
        (_) => 116.5,
        _softSquare,
        gain: 0.6,
        release: 0.02,
      );
    }
    return s;
  }

  static Float64List _sadTrombone() {
    final s = _buffer(2.5);
    final notes = [(0.0, 392.0, 0.45), (0.5, 370.0, 0.45), (1.0, 349.2, 0.45)];
    for (final (start, f, len) in notes) {
      _note(
        s,
        start,
        len,
        (_) => f,
        (p) => _brass(p, harmonics: 8, rolloff: 1.3),
        attack: 0.03,
        release: 0.08,
      );
    }
    _note(
      s,
      1.5,
      1.0,
      (t) => 329.6 * (1 + 0.025 * math.sin(_tau * 6 * t) * math.min(1, t * 2)),
      (p) => _brass(p, harmonics: 8, rolloff: 1.3),
      attack: 0.03,
      release: 0.35,
    );
    return s;
  }

  static Float64List _laser() {
    final s = _buffer(0.5);
    for (final start in [0.0, 0.25]) {
      _note(
        s,
        start,
        0.22,
        (t) => 150 + 1800 * math.exp(-t * 9),
        _softSquare,
        gain: 0.6,
        decay: 4,
        attack: 0.002,
        release: 0.04,
      );
    }
    return s;
  }

  static Float64List _whoosh() {
    final s = _buffer(0.8);
    final rnd = math.Random(7);
    var lp = 0.0;
    for (var i = 0; i < s.length; i++) {
      final t = i / s.length;
      final cutoff = 300 + 2700 * math.sin(math.pi * t);
      final a = math.exp(-_tau * cutoff / sampleRate);
      lp = (1 - a) * (rnd.nextDouble() * 2 - 1) + a * lp;
      s[i] = lp * math.pow(math.sin(math.pi * t), 2);
    }
    return s;
  }

  static Float64List _drumroll() {
    final s = _buffer(2.4);
    final rnd = math.Random(3);
    const rollEnd = 1.6;
    for (var hit = 0.0; hit < rollEnd; hit += 1 / 28) {
      final gain = 0.25 + 0.6 * (hit / rollEnd);
      final i0 = (hit * sampleRate).round();
      final n = (0.035 * sampleRate).round();
      for (var i = 0; i < n && i0 + i < s.length; i++) {
        final t = i / sampleRate;
        final env = math.exp(-t * 90);
        s[i0 + i] +=
            gain *
            env *
            ((rnd.nextDouble() * 2 - 1) * 0.8 + 0.4 * math.sin(_tau * 190 * t));
      }
    }
    // Cymbale : bruit « dérivé » (aigus) qui décroît.
    final c0 = (1.65 * sampleRate).round();
    var prev = 0.0;
    for (var i = c0; i < s.length; i++) {
      final t = (i - c0) / sampleRate;
      final w = rnd.nextDouble() * 2 - 1;
      s[i] += 0.9 * (w - prev) * math.exp(-t * 4.5);
      prev = w;
    }
    // Grosse caisse sous la cymbale.
    _note(
      s,
      1.65,
      0.4,
      (t) => 55 + 60 * math.exp(-t * 20),
      math.sin,
      gain: 0.9,
      decay: 8,
      attack: 0.002,
      release: 0.05,
    );
    return s;
  }

  static Float64List _slide() {
    final s = _buffer(1.0);
    _note(
      s,
      0,
      1.0,
      (t) =>
          400.0 *
          math.pow(4.0, math.min(1.0, t / 0.85)).toDouble() *
          (1 + 0.02 * math.sin(_tau * 6 * t)),
      math.sin,
      attack: 0.04,
      release: 0.12,
    );
    return s;
  }

  static Float64List _alarm() {
    final s = _buffer(1.0);
    for (var k = 0; k < 5; k++) {
      _note(
        s,
        k * 0.2,
        0.12,
        (_) => k.isEven ? 1000 : 1250,
        _softSquare,
        gain: 0.5,
        attack: 0.003,
        release: 0.01,
      );
    }
    return s;
  }

  static Float64List _crickets() {
    final s = _buffer(2.0);
    for (final start in [0.05, 0.55, 1.05, 1.55]) {
      final i0 = (start * sampleRate).round();
      final n = (0.22 * sampleRate).round();
      for (var i = 0; i < n && i0 + i < s.length; i++) {
        final t = i / sampleRate;
        final pulse = math.max(0.0, math.sin(_tau * 32 * t));
        s[i0 + i] +=
            0.35 *
            pulse *
            pulse *
            math.sin(_tau * 4500 * t) *
            _ar(t, 0.22, release: 0.03);
      }
    }
    return s;
  }

  static Float64List _heartbeat() {
    final s = _buffer(1.7);
    for (final (start, g) in [
      (0.0, 1.0),
      (0.24, 0.75),
      (0.85, 1.0),
      (1.09, 0.75),
    ]) {
      _note(
        s,
        start,
        0.22,
        (t) => 48 + 30 * math.exp(-t * 25),
        math.sin,
        gain: g,
        decay: 14,
        attack: 0.004,
        release: 0.04,
      );
    }
    return s;
  }

  static Float64List _applause() {
    final s = _buffer(2.2);
    final rnd = math.Random(11);
    final claps = (2.2 * 45).round();
    for (var c = 0; c < claps; c++) {
      final start = rnd.nextDouble() * 2.05;
      final env = math.sin(math.pi * (start / 2.2));
      final i0 = (start * sampleRate).round();
      final n = (0.018 * sampleRate).round();
      var prev = 0.0;
      final g = 0.35 + rnd.nextDouble() * 0.4;
      for (var i = 0; i < n && i0 + i < s.length; i++) {
        final t = i / sampleRate;
        final w = rnd.nextDouble() * 2 - 1;
        s[i0 + i] += g * env * (w - 0.6 * prev) * math.exp(-t * 220);
        prev = w;
      }
    }
    return s;
  }
}
