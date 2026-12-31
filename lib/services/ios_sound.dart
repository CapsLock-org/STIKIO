import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'app_log.dart';
import 'ios_whatsapp.dart';

/// Sons sur iPhone (équivalent de SoundEngine.kt et WaSound.kt).
///
/// Le Swift (StikioSound.swift) ne fait que décoder et encoder ; tout le reste
/// est ici, donc testable sans iPhone : effets de voix, volume, conteneur Ogg
/// et contrôles que WhatsApp refait à l'import.
class IosSound {
  IosSound._();

  static const MethodChannel _channel = MethodChannel(
    'com.sonsticker/whatsapp',
  );

  static bool get supported => IosWhatsApp.supported;

  static const int _aacRate = 44100;
  static const int _opusRate = 48000;

  /// On garde un peu moins de 10 s : arrondis et amorce de l'encodeur.
  static const int _keepMs = 9900;

  static Future<Float32List> _decode(
    String path, {
    required int startMs,
    required int durationMs,
    required int rate,
  }) async {
    final pcm = await _channel.invokeMethod<Float32List>('iosDecodeAudio', {
      'path': path,
      'startMs': startMs,
      'durationMs': durationMs,
      'rate': rate,
    });
    if (pcm == null || pcm.isEmpty) {
      throw PlatformException(code: 'IOS_SOUND_ERROR', message: 'empty_audio');
    }
    return pcm;
  }

  static Future<void> _encodeAac(Float32List pcm, String output) =>
      _channel.invokeMethod<bool>('iosEncodeAac', {
        'samples': pcm,
        'rate': _aacRate,
        'output': output,
      });

  /// Découpe + effet + volume + fondu, en AAC dans [output]. Durée en ms.
  static Future<int> process({
    required String input,
    required String output,
    required int startMs,
    required int durationMs,
    required String effect,
    required double gain,
    required bool normalize,
    required int fadeOutMs,
  }) async {
    final raw = await _decode(
      input,
      startMs: startMs,
      durationMs: durationMs,
      rate: _aacRate,
    );
    final pcm = await Isolate.run(
      () => IosSoundDsp.render(
        raw,
        rate: _aacRate,
        effect: effect,
        gain: gain,
        normalize: normalize,
        fadeOutMs: fadeOutMs,
      ),
    );
    await _encodeAac(pcm, output);
    return pcm.length * 1000 ~/ _aacRate;
  }

  /// Son d'une vidéo entre [startMs] et [endMs], en .m4a. Null si elle est muette.
  static Future<String?> extractClip({
    required String path,
    required int startMs,
    required int endMs,
  }) async {
    if (endMs <= startMs) return null;
    try {
      final pcm = await _decode(
        path,
        startMs: startMs,
        durationMs: endMs - startMs,
        rate: _aacRate,
      );
      final tmp = await getTemporaryDirectory();
      final out =
          '${tmp.path}/vid_audio_${DateTime.now().microsecondsSinceEpoch}.m4a';
      await _encodeAac(pcm, out);
      return out;
    } on PlatformException catch (e) {
      AppLog.write('iOS son : vidéo sans son lisible (${e.message})');
      return null;
    }
  }

  /// Tout le son d'une vidéo, en .m4a, sans passer par la mémoire de l'appli
  /// ([extractClip] ne lit qu'un court passage). Null si elle est muette.
  static Future<String?> extractAll(String path) async {
    final tmp = await getTemporaryDirectory();
    final out =
        '${tmp.path}${Platform.pathSeparator}'
        'vid_audio_${DateTime.now().microsecondsSinceEpoch}.m4a';
    try {
      await _channel.invokeMethod<bool>('iosExtractAudio', {
        'path': path,
        'output': out,
      });
      return out;
    } on PlatformException catch (e) {
      AppLog.write('iOS son : vidéo sans son lisible (${e.message})');
      return null;
    }
  }

  /// Convertit [input] en son de pack WhatsApp : `[outputBase].opus`, sinon
  /// `.m4a`. Lève une exception si aucun des deux n'est conforme.
  static Future<({String path, int durationMs, int bytes})> prepare({
    required String input,
    required String outputBase,
  }) async {
    try {
      final raw = await _decode(
        input,
        startMs: 0,
        durationMs: _keepMs,
        rate: _opusRate,
      );
      final pcm = await Isolate.run(() => IosSoundDsp.level(raw, _opusRate));
      // Un peu de silence en plus : l'encodeur vide ainsi toute sa mémoire.
      final padded = Float32List(pcm.length + _opusRate ~/ 10)..setAll(0, pcm);
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'iosEncodeOpus',
        {'samples': padded},
      );
      final skip = (res?['preSkip'] as num?)?.toInt() ?? 0;
      final bytes = OggOpus.mux(
        ((res?['packets'] as List?) ?? const []).cast<Uint8List>(),
        preSkip: skip > 0 && skip <= 0xFFFF ? skip : OggOpus.defaultPreSkip,
        sampleCount: pcm.length,
      );
      return await _keep('$outputBase.opus', bytes);
    } catch (e) {
      AppLog.write('iOS son : Opus impossible ($e), repli AAC');
    }

    final raw = await _decode(
      input,
      startMs: 0,
      durationMs: _keepMs,
      rate: _aacRate,
    );
    final out = '$outputBase.m4a';
    await _encodeAac(IosSoundDsp.level(raw, _aacRate), out);
    final bytes = await File(out).readAsBytes();
    WaSoundCheck.dropEditLists(bytes);
    return _keep(out, bytes);
  }

  static Future<({String path, int durationMs, int bytes})> _keep(
    String path,
    Uint8List bytes,
  ) async {
    final check = WaSoundCheck.inspect(bytes);
    final file = File(path);
    if (check.error != null) {
      if (await file.exists()) await file.delete();
      throw FormatException('wa_sound_${check.error}');
    }
    await file.writeAsBytes(bytes, flush: true);
    AppLog.write(
      'iOS son : ${path.split('/').last}, ${bytes.length} o, '
      '${check.durationMs} ms',
    );
    return (path: path, durationMs: check.durationMs, bytes: bytes.length);
  }
}

/// Traitements du son, identiques à ceux d'Android (SoundEngine.kt, WaSound.kt).
class IosSoundDsp {
  IosSoundDsp._();

  static const int _maxSeconds = 10;

  /// Volume visé : RMS ≈ −18 dBFS, crête ≤ −1 dBFS.
  static const double _targetRms = 0.126;
  static const double _peakCeiling = 0.89;

  static Float32List render(
    Float32List source, {
    required int rate,
    required String effect,
    required double gain,
    required bool normalize,
    required int fadeOutMs,
  }) {
    var s = _resample(source, switch (effect) {
      'chipmunk' => 1.45,
      'giant' => 0.72,
      _ => 1.0,
    });
    s = switch (effect) {
      'robot' => _robot(s, rate),
      'echo' => _echo(s, rate),
      'megaphone' => _megaphone(s, rate),
      'reverse' => Float32List.fromList(s.reversed.toList()),
      _ => s,
    };
    final cap = _maxSeconds * rate;
    s = Float32List.fromList(s.length > cap ? s.sublist(0, cap) : s);
    _applyGain(
      s,
      gain,
      normalize || effect == 'robot' || effect == 'megaphone',
    );
    _fade(s, 12 * rate ~/ 1000, fadeOutMs * rate ~/ 1000);
    return s;
  }

  /// Volume homogène d'un sticker à l'autre, micro-fondus contre les clics.
  static Float32List level(Float32List source, int rate) {
    final s = Float32List.fromList(source);
    var peak = 0.0;
    var sum = 0.0;
    for (final v in s) {
      peak = math.max(peak, v.abs());
      sum += v * v;
    }
    if (peak > 1e-4) {
      final rms = math.sqrt(sum / s.length);
      var g = (rms > 1e-5 ? _targetRms / rms : 1.0).clamp(0.25, 8.0);
      if (peak * g > _peakCeiling) g = _peakCeiling / peak;
      for (var i = 0; i < s.length; i++) {
        s[i] *= g;
      }
    }
    _fade(s, rate ~/ 200, rate ~/ 50);
    return s;
  }

  static double _tanh(double x) {
    if (x > 20) return 1;
    if (x < -20) return -1;
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }

  static Float32List _resample(Float32List src, double step) {
    if (src.isEmpty || step == 1.0) return src;
    final last = src.length - 1;
    final out = Float32List(last ~/ step + 1);
    for (var i = 0; i < out.length; i++) {
      final pos = i * step;
      final k = pos.toInt();
      final a = src[math.min(k, last)];
      final b = src[math.min(k + 1, last)];
      out[i] = a + (b - a) * (pos - k);
    }
    return out;
  }

  static Float32List _echo(Float32List x, int rate) {
    final delay = (0.23 * rate).toInt();
    final y = Float32List(
      math.min(x.length + (0.9 * rate).toInt(), _maxSeconds * rate),
    );
    for (var i = 0; i < y.length; i++) {
      final dry = i < x.length ? x[i] : 0.0;
      y[i] = dry + (i >= delay ? 0.45 * y[i - delay] : 0.0);
    }
    return y;
  }

  static Float32List _robot(Float32List x, int rate) {
    final d = (0.008 * rate).toInt();
    final comb = Float32List(x.length);
    final y = Float32List(x.length);
    final w = 2 * math.pi * 50 / rate;
    for (var i = 0; i < x.length; i++) {
      comb[i] = x[i] + (i >= d ? 0.5 * comb[i - d] : 0.0);
      y[i] = 0.8 * comb[i] * math.sin(w * i) + 0.2 * comb[i];
    }
    return y;
  }

  static Float32List _megaphone(Float32List x, int rate) {
    // Passe-haut ~600 Hz puis passe-bas ~3,2 kHz, et saturation douce.
    final hpA = math.exp(-2 * math.pi * 600 / rate);
    final lpA = math.exp(-2 * math.pi * 3200 / rate);
    final norm = _tanh(3);
    final y = Float32List(x.length);
    var prevIn = 0.0;
    var hp = 0.0;
    var lp = 0.0;
    for (var i = 0; i < x.length; i++) {
      hp = hpA * (hp + x[i] - prevIn);
      prevIn = x[i];
      lp = (1 - lpA) * hp + lpA * lp;
      y[i] = _tanh(3 * lp * 2.2) / norm;
    }
    return y;
  }

  static void _applyGain(Float32List s, double gain, bool normalize) {
    var peak = 0.0;
    for (final v in s) {
      peak = math.max(peak, v.abs());
    }
    if (peak <= 1e-6) return;
    final g = normalize ? 0.97 / peak : gain;
    for (var i = 0; i < s.length; i++) {
      final v = s[i] * g;
      final a = v.abs();
      // Limiteur doux au-delà de 0,8 pour ne jamais saturer.
      s[i] = a <= 0.8 ? v : v.sign * (0.8 + 0.2 * _tanh((a - 0.8) / 0.2));
    }
  }

  static void _fade(Float32List s, int fadeIn, int fadeOut) {
    final fi = math.min(s.length, fadeIn);
    for (var i = 0; i < fi; i++) {
      s[i] *= i / fi;
    }
    final fo = math.min(s.length, fadeOut);
    for (var i = 0; i < fo; i++) {
      s[s.length - 1 - i] *= i / fo;
    }
  }
}

/// Conteneur Ogg Opus mono 48 kHz (RFC 7845).
class OggOpus {
  OggOpus._();

  static const int defaultPreSkip = 312;

  /// [sampleCount] : échantillons utiles à 48 kHz ; la fin est coupée juste après.
  static Uint8List mux(
    List<Uint8List> packets, {
    required int preSkip,
    required int sampleCount,
  }) {
    final wanted = preSkip + sampleCount;
    // Les paquets de silence d'après la fin feraient un trou dans les positions.
    final kept = <Uint8List>[];
    var total = 0;
    for (final p in packets) {
      if (total >= wanted) break;
      final n = packetSamples(p);
      if (n == 0) throw const FormatException('opus_packet');
      kept.add(p);
      total += n;
    }
    final end = math.min(total, wanted);
    if (end <= preSkip) throw const FormatException('opus_too_short');

    final out = BytesBuilder(copy: false);
    final serial = DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF;
    var sequence = 0;
    void page(List<Uint8List> body, int granule, {int flags = 0}) {
      out.add(_page(body, granule, serial, sequence++, flags));
    }

    page([_head(preSkip)], 0, flags: 0x02);
    page([_tags()], 0);
    var body = <Uint8List>[];
    var segments = 0;
    var granule = 0;
    for (final p in kept) {
      final need = p.length ~/ 255 + 1;
      if (body.isNotEmpty && (segments + need > 255 || body.length >= 50)) {
        page(body, granule);
        body = [];
        segments = 0;
      }
      body.add(p);
      segments += need;
      granule += packetSamples(p);
    }
    page(body, end, flags: 0x04);
    return out.toBytes();
  }

  /// Échantillons (48 kHz) d'un paquet, d'après son octet TOC (RFC 6716 §3.1).
  static int packetSamples(Uint8List p) {
    if (p.isEmpty) return 0;
    final config = p[0] >> 3;
    final frame = config < 12
        ? const [480, 960, 1920, 2880][config & 3]
        : config < 16
        ? const [480, 960][config & 1]
        : const [120, 240, 480, 960][config & 3];
    final frames = switch (p[0] & 3) {
      0 => 1,
      1 || 2 => 2,
      _ => p.length > 1 ? p[1] & 0x3F : 0,
    };
    return frame * frames;
  }

  static Uint8List _head(int preSkip) {
    final b = Uint8List(19)..setAll(0, 'OpusHead'.codeUnits);
    ByteData.sublistView(b)
      ..setUint8(8, 1) // version
      ..setUint8(9, 1) // mono
      ..setUint16(10, preSkip, Endian.little)
      ..setUint32(12, 48000, Endian.little);
    return b;
  }

  static Uint8List _tags() {
    const vendor = 'Stikio';
    final b = Uint8List(12 + vendor.length + 4)
      ..setAll(0, 'OpusTags'.codeUnits)
      ..setAll(12, vendor.codeUnits);
    ByteData.sublistView(b).setUint32(8, vendor.length, Endian.little);
    return b;
  }

  static Uint8List _page(
    List<Uint8List> packets,
    int granule,
    int serial,
    int sequence,
    int flags,
  ) {
    final lacing = <int>[
      for (final p in packets) ...[
        for (var i = 0; i < p.length ~/ 255; i++) 255,
        p.length % 255,
      ],
    ];
    if (lacing.length > 255) throw const FormatException('ogg_page_too_big');
    final b = BytesBuilder(copy: false);
    final header = Uint8List(27 + lacing.length)
      ..setAll(0, 'OggS'.codeUnits)
      ..setAll(27, lacing);
    ByteData.sublistView(header)
      ..setUint8(5, flags)
      ..setUint64(6, granule, Endian.little)
      ..setUint32(14, serial, Endian.little)
      ..setUint32(18, sequence, Endian.little)
      ..setUint8(26, lacing.length);
    b.add(header);
    packets.forEach(b.add);
    final page = b.toBytes();
    ByteData.sublistView(page).setUint32(22, crc(page), Endian.little);
    return page;
  }

  static final Uint32List _crcTable = Uint32List.fromList([
    for (var i = 0; i < 256; i++) _crcEntry(i),
  ]);

  static int _crcEntry(int i) {
    var r = i << 24;
    for (var k = 0; k < 8; k++) {
      r = (r & 0x80000000) != 0 ? (r << 1) ^ 0x04C11DB7 : r << 1;
      r &= 0xFFFFFFFF;
    }
    return r;
  }

  /// CRC-32 d'une page Ogg (polynôme 0x04C11DB7, non réfléchi, départ 0).
  static int crc(Uint8List page) {
    var c = 0;
    for (final b in page) {
      c = ((c << 8) & 0xFFFFFFFF) ^ _crcTable[((c >> 24) ^ b) & 0xFF];
    }
    return c;
  }
}

/// Contrôles de WhatsApp iOS (SoundData.swift de WhatsApp/stickers). Un seul
/// son refusé fait refuser tout le pack.
class WaSoundCheck {
  const WaSoundCheck._(this.error, this.durationMs);

  final String? error;
  final int durationMs;

  static const int maxBytes = 256 * 1024;
  static const int maxDurationMs = 10000;

  static WaSoundCheck inspect(Uint8List b) {
    if (b.isEmpty) return const WaSoundCheck._('empty', -1);
    if (b.length > maxBytes) return const WaSoundCheck._('too_big', -1);
    final double ms;
    if (b.length >= 47 && _at(b, 0, 'OggS') && _at(b, 28, 'OpusHead')) {
      ms = _opusMs(b);
    } else if (_at(b, 4, 'ftyp')) {
      if (_editLists(b).isNotEmpty) {
        return const WaSoundCheck._('edit_list', -1);
      }
      ms = _mp4Ms(b);
    } else {
      return const WaSoundCheck._('format', -1);
    }
    if (ms <= 0) return const WaSoundCheck._('no_duration', -1);
    if (ms > maxDurationMs) return WaSoundCheck._('too_long', ms.ceil());
    return WaSoundCheck._(null, ms.round());
  }

  /// Neutralise sur place les listes d'édition d'un .m4a (« edts » → « free ») :
  /// WhatsApp les refuse, et Apple peut en écrire.
  static void dropEditLists(Uint8List b) {
    for (final start in _editLists(b)) {
      b.setAll(start - 4, 'free'.codeUnits);
    }
  }

  static bool _at(Uint8List b, int offset, String ascii) {
    if (offset < 0 || b.length < offset + ascii.length) return false;
    for (var i = 0; i < ascii.length; i++) {
      if (b[offset + i] != ascii.codeUnitAt(i)) return false;
    }
    return true;
  }

  /// Position de la dernière page moins le pré-saut, à 48 kHz.
  static double _opusMs(Uint8List b) {
    final d = ByteData.sublistView(b);
    final preSkip = d.getUint16(38, Endian.little);
    for (var i = b.length - 27; i >= 0; i--) {
      if (_at(b, i, 'OggS')) {
        return (d.getInt64(i + 6, Endian.little) - preSkip) * 1000 / 48000;
      }
    }
    return -1;
  }

  /// Contenus [début, fin[ des boîtes [type] entre [start] et [end].
  static List<(int, int)> _boxes(Uint8List b, int start, int end, String type) {
    final d = ByteData.sublistView(b);
    final found = <(int, int)>[];
    var o = start;
    while (o + 8 <= end) {
      var size = d.getUint32(o);
      var header = 8;
      if (size == 1) {
        if (o + 16 > end) break;
        size = d.getUint64(o + 8);
        header = 16;
      } else if (size == 0) {
        size = end - o;
      }
      if (size < header || size > end - o) break;
      if (_at(b, o + 4, type)) found.add((o + header, o + size));
      o += size;
    }
    return found;
  }

  static List<int> _editLists(Uint8List b) => [
    for (final moov in _boxes(b, 0, b.length, 'moov'))
      for (final trak in _boxes(b, moov.$1, moov.$2, 'trak'))
        for (final edts in _boxes(b, trak.$1, trak.$2, 'edts')) edts.$1,
  ];

  /// Durée de la piste (boîte mdhd).
  static double _mp4Ms(Uint8List b) {
    final d = ByteData.sublistView(b);
    for (final moov in _boxes(b, 0, b.length, 'moov')) {
      for (final trak in _boxes(b, moov.$1, moov.$2, 'trak')) {
        for (final mdia in _boxes(b, trak.$1, trak.$2, 'mdia')) {
          for (final (o, end) in _boxes(b, mdia.$1, mdia.$2, 'mdhd')) {
            final long = b[o] == 1;
            if (o + (long ? 32 : 20) > end) return -1;
            final scale = d.getUint32(o + (long ? 20 : 12));
            final n = long ? d.getUint64(o + 24) : d.getUint32(o + 16);
            return scale == 0 ? -1 : n * 1000 / scale;
          }
        }
      }
    }
    return -1;
  }
}
