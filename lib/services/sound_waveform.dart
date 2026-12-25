import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'sound_engine.dart';

/// Durée et forme d'onde d'un son, prêtes à afficher tout de suite.
///
/// Un son court est décodé d'un coup. Une chanson s'ouvre dès ses premières
/// secondes ; la suite arrive par morceaux, en commençant par ceux que
/// l'utilisateur regarde ([focus]).
class SoundWaveform extends ChangeNotifier {
  SoundWaveform._(this.path, this._durationMs)
    : _raw = Float32List(_count(_durationMs))
        ..fillRange(0, _count(_durationMs), -1);

  /// Une crête toutes les 50 ms.
  static const int stepMs = 50;

  /// Jusqu'à cette durée, tout est décodé d'un coup (durée exacte).
  static const int shortMs = 60000;
  static const int chunkMs = 12000;

  /// Au-delà (podcast, mix…), seuls les morceaux regardés sont décodés.
  static const int _eagerMs = 10 * 60000;
  static const int _lazyReach = 3;

  final String path;
  int _durationMs;
  Float32List _raw;

  /// Durée décodée de chaque morceau lu.
  final Map<int, int> _got = {};
  int _focusMs = 0;
  bool _loading = false;
  List<double>? _peaks;

  int get durationMs => _durationMs;

  /// Crêtes 0..1 réparties sur toute la durée ; −1 : pas encore décodé.
  List<double> get peaks => _peaks ??= () {
    var top = 0.0;
    for (final v in _raw) {
      top = math.max(top, v);
    }
    return [
      for (final v in _raw)
        if (v < 0) -1.0 else if (top > 0) v / top else 0.0,
    ];
  }();

  bool get complete => !_raw.any((v) => v < 0);

  static int _count(int ms) => math.max(1, (ms / stepMs).ceil());
  static const int _perChunk = chunkMs ~/ stepMs;
  int get _chunks => (_raw.length / _perChunk).ceil();

  /// Derniers sons ouverts : le même son repasse de l'import au studio.
  static final Map<String, SoundWaveform> _recent = {};
  static const int _maxRecent = 6;

  /// Null si le son est illisible.
  static Future<SoundWaveform?> open(String path) async {
    final known = _recent.remove(path);
    if (known != null) return _recent[path] = known;
    final wave = await _read(path);
    if (wave == null) return null;
    _recent[path] = wave;
    while (_recent.length > _maxRecent) {
      _recent.remove(_recent.keys.first);
    }
    return wave;
  }

  static Future<SoundWaveform?> _read(String path) async {
    final total = await SoundEngine.probeDuration(path);
    if (total != null && total > shortMs) {
      final wave = SoundWaveform._(path, total);
      if (await wave._loadChunk(0)) {
        unawaited(wave._loadRest());
        return wave;
      }
    }
    final info = await SoundEngine.analyze(
      path,
      buckets: _count(total != null && total > 0 ? total : shortMs),
    );
    if (info == null || info.durationMs <= 0) return null;
    return SoundWaveform._(path, info.durationMs)
      .._raw = Float32List.fromList(info.peaks);
  }

  /// Zone regardée par l'utilisateur : décodée en priorité.
  void focus(int ms) {
    _focusMs = ms.clamp(0, _durationMs);
    unawaited(_loadRest());
  }

  bool _loaded(int chunk) => _raw[chunk * _perChunk] >= 0;

  /// Morceau manquant le plus proche de la zone regardée, ou null.
  int? _next() {
    final here = math.min(_focusMs ~/ chunkMs, _chunks - 1);
    final reach = _durationMs > _eagerMs ? _lazyReach : _chunks;
    for (var d = 0; d <= reach; d++) {
      for (final c in [here + d, here - d]) {
        if (c >= 0 && c < _chunks && !_loaded(c)) return c;
      }
    }
    return null;
  }

  Future<void> _loadRest() async {
    if (_loading) return;
    _loading = true;
    try {
      for (var c = _next(); c != null; c = _next()) {
        await _loadChunk(c);
      }
    } finally {
      _loading = false;
    }
  }

  Future<bool> _loadChunk(int chunk) async {
    final from = chunk * _perChunk;
    final to = math.min(_raw.length, from + _perChunk);
    final info = await SoundEngine.analyze(
      path,
      buckets: to - from,
      startMs: from * stepMs,
      durationMs: (to - from) * stepMs,
    );
    final got = info?.durationMs ?? 0;
    if (chunk == 0 && got <= 0) return false;
    // Morceau illisible : silence, pour ne pas le redemander sans fin.
    _raw.fillRange(from, to, 0);
    if (info != null) {
      // Le son peut finir avant la fin du morceau : ses crêtes n'en couvrent
      // alors que le début.
      final n = math.min(to - from, _count(got));
      for (var i = 0; i < n && got > 0; i++) {
        _raw[from + i] = info.peaks[i * info.peaks.length ~/ n];
      }
      _got[chunk] = got;
      _fixEnd();
    }
    _peaks = null;
    notifyListeners();
    return true;
  }

  /// Durée annoncée trop longue (MP3 à débit variable) : on retire les derniers
  /// morceaux vides, puis la fin vide du précédent.
  void _fixEnd() {
    var last = _chunks - 1;
    while (last > 0 && _got[last] == 0) {
      last--;
    }
    final from = last * chunkMs;
    final got = _got[last];
    final end = math.min(from + (got ?? chunkMs), _durationMs);
    if (end >= _durationMs) return;
    _durationMs = end;
    _raw = Float32List.sublistView(_raw, 0, _count(end));
  }
}
