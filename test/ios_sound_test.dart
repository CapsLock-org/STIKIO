import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/models/sticker_models.dart';
import 'package:stikio/services/ios_sound.dart';
import 'package:stikio/services/ios_whatsapp.dart';
import 'package:stikio/services/pack_store.dart';
import 'package:stikio/services/sound_engine.dart';

/// Pages d'un fichier Ogg : (drapeaux, position, paquets, somme juste ?).
List<(int, int, List<Uint8List>, bool)> pagesOf(Uint8List b) {
  final d = ByteData.sublistView(b);
  final out = <(int, int, List<Uint8List>, bool)>[];
  var o = 0;
  while (o < b.length) {
    expect(String.fromCharCodes(b.sublist(o, o + 4)), 'OggS');
    final n = b[o + 26];
    var p = o + 27 + n;
    final packets = <Uint8List>[];
    var size = 0;
    for (final l in b.sublist(o + 27, o + 27 + n)) {
      size += l;
      if (l < 255) {
        packets.add(b.sublist(p, p + size));
        p += size;
        size = 0;
      }
    }
    final page = Uint8List.fromList(b.sublist(o, p));
    final sum = d.getUint32(o + 22, Endian.little);
    page.fillRange(22, 26, 0);
    out.add((
      b[o + 5],
      d.getInt64(o + 6, Endian.little),
      packets,
      OggOpus.crc(page) == sum,
    ));
    o = p;
  }
  return out;
}

/// Paquet Opus factice : trame CELT de 20 ms (960 échantillons), mono.
Uint8List packet(int size) => Uint8List(size)..[0] = 31 << 3;

Uint8List box(String type, List<int> body) {
  final b = Uint8List(8 + body.length)..setAll(8, body);
  ByteData.sublistView(b).setUint32(0, b.length);
  return b..setAll(4, type.codeUnits);
}

Uint8List fakeM4a(int ms) {
  final mdhd = Uint8List(24);
  ByteData.sublistView(mdhd)
    ..setUint32(12, 44100)
    ..setUint32(16, ms * 441 ~/ 10);
  return Uint8List.fromList([
    ...box('ftyp', 'M4A mp4a'.codeUnits),
    ...box(
      'moov',
      box('trak', [
        ...box('edts', box('elst', Uint8List(20))),
        ...box('mdia', box('mdhd', mdhd)),
      ]),
    ),
  ]);
}

Float32List sine(int n, {double amp = 0.5, int rate = 44100}) =>
    Float32List.fromList([
      for (var i = 0; i < n; i++) amp * math.sin(2 * math.pi * 440 * i / rate),
    ]);

double peakOf(List<double> s) => s.fold(0, (m, v) => math.max(m, v.abs()));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Ogg Opus', () {
    test('9,9 s : pages valides, sans trou, durée exacte', () {
      const samples = 475200;
      final src = [for (var i = 0; i < 505; i++) packet(60 + (i * 37) % 300)];
      final file = OggOpus.mux(src, preSkip: 312, sampleCount: samples);
      final pages = pagesOf(file);
      expect(pages.every((p) => p.$4), isTrue, reason: 'sommes de contrôle');
      expect(pages.first.$1, 0x02);
      expect(pages.last.$1, 0x04);
      expect(pages.last.$2, 312 + samples);

      // Chaque position = total des paquets, sauf la fin coupée au bon endroit.
      var total = 0;
      final audio = pages.skip(2).toList();
      for (final p in audio) {
        total += 960 * p.$3.length;
        if (p != audio.last) expect(p.$2, total);
      }
      expect(total - (312 + samples), inInclusiveRange(0, 959));
      final back = [for (final p in audio) ...p.$3];
      for (var i = 0; i < back.length; i++) {
        expect(back[i], src[i]);
      }

      final check = WaSoundCheck.inspect(file);
      expect(check.error, isNull);
      expect(check.durationMs, 9900);
    });

    test('son vide ou trop long refusé', () {
      expect(
        () => OggOpus.mux([], preSkip: 312, sampleCount: 1000),
        throwsFormatException,
      );
      final long = OggOpus.mux(
        [for (var i = 0; i < 520; i++) packet(80)],
        preSkip: 312,
        sampleCount: 490000,
      );
      expect(WaSoundCheck.inspect(long).error, 'too_long');
    });
  });

  group('M4A', () {
    test('liste d’édition refusée, puis neutralisée', () {
      final b = fakeM4a(3000);
      expect(WaSoundCheck.inspect(b).error, 'edit_list');
      WaSoundCheck.dropEditLists(b);
      expect(WaSoundCheck.inspect(b).error, isNull);
      expect(WaSoundCheck.inspect(b).durationMs, 3000);
    });

    test('trop lourd ou inconnu : refusé', () {
      expect(WaSoundCheck.inspect(Uint8List(300 * 1024)).error, 'too_big');
      expect(WaSoundCheck.inspect(Uint8List(100)).error, 'format');
    });
  });

  test('effets : durées attendues, jamais de saturation', () {
    final s = sine(44100);
    int length(String effect) {
      final out = IosSoundDsp.render(
        s,
        rate: 44100,
        effect: effect,
        gain: 4,
        normalize: false,
        fadeOutMs: 120,
      );
      expect(out.every((v) => v.isFinite), isTrue, reason: effect);
      expect(peakOf(out), inInclusiveRange(0.5, 1.0), reason: effect);
      expect(out.last, 0);
      return out.length;
    }

    expect(length(''), 44100);
    expect(length('reverse'), 44100);
    expect(length('robot'), 44100);
    expect(length('megaphone'), 44100);
    expect(length('chipmunk'), closeTo(44100 / 1.45, 2));
    expect(length('giant'), closeTo(44100 / 0.72, 2));
    expect(length('echo'), 44100 + 39690);
  });

  test('volume homogène : fort et faible arrivent au même niveau', () {
    double rms(Float32List s) =>
        math.sqrt(s.fold<double>(0, (a, v) => a + v * v) / s.length);
    final loud = IosSoundDsp.level(sine(48000, amp: 0.45), 48000);
    final soft = IosSoundDsp.level(sine(48000, amp: 0.05), 48000);
    expect(rms(loud), closeTo(0.126, 0.005));
    expect(rms(soft), closeTo(rms(loud), 0.005));
  });

  group('parcours iPhone (Swift simulé)', () {
    late Directory tmp;
    const native = MethodChannel('com.sonsticker/whatsapp');
    const whatsapp = MethodChannel('com.capslockdev.stikio/ios_whatsapp');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var opusWorks = true;

    setUp(() {
      opusWorks = true;
      tmp = Directory.systemTemp.createTempSync('stikio_snd');
      IosWhatsApp.debugSupported = true;
      messenger.setMockMethodCallHandler(native, (call) async {
        final a = call.arguments as Map<Object?, Object?>;
        switch (call.method) {
          case 'iosDecodeAudio':
            return sine(2 * (a['rate']! as int));
          case 'iosEncodeOpus':
            if (!opusWorks) throw PlatformException(code: 'IOS_SOUND_ERROR');
            final n = (a['samples']! as Float32List).length ~/ 960;
            return {
              'packets': [for (var i = 0; i < n; i++) packet(80)],
              'preSkip': 312,
            };
          case 'iosEncodeAac':
            File(a['output']! as String).writeAsBytesSync(fakeM4a(2000));
            return true;
        }
        return null;
      });
    });
    tearDown(() {
      IosWhatsApp.debugSupported = null;
      messenger.setMockMethodCallHandler(native, null);
      messenger.setMockMethodCallHandler(whatsapp, null);
      tmp.deleteSync(recursive: true);
    });

    test('le son est converti puis envoyé avec son sticker', () async {
      Map<Object?, Object?>? sent;
      messenger.setMockMethodCallHandler(whatsapp, (call) async {
        sent = call.arguments as Map<Object?, Object?>;
        return true;
      });
      expect(SoundEngine.supported, isTrue);
      final store = PackStore()..root = tmp;
      final pack = StickerPack(
        identifier: 'demo',
        name: 'Demo',
        publisher: 'Stikio',
        stickers: [
          StickerItem(id: 'a', file: 'a.webp', audio: 'audio/a.m4a'),
          StickerItem(id: 'b', file: 'b.webp'),
          StickerItem(id: 'c', file: 'c.webp', sound: 'casse.opus'),
        ],
      );
      final dir = store.dirOf(pack)..createSync();
      Directory('${dir.path}/audio').createSync();
      for (final f in ['a.webp', 'b.webp', 'c.webp', 'tray.png']) {
        File('${dir.path}/$f').writeAsBytesSync([1, 2, 3]);
      }
      File('${dir.path}/audio/a.m4a').writeAsBytesSync([1]);
      File('${dir.path}/casse.opus').writeAsBytesSync([1, 2, 3]);

      expect(await store.ensureWhatsAppSounds(pack), isTrue);
      expect(pack.stickers.first.sound, endsWith('.opus'));
      expect(await IosWhatsApp.send(store, pack), isNull);

      final stickers = (sent!['stickers']! as List).cast<Map>();
      final sound = stickers[0]['sound'] as Uint8List;
      expect(WaSoundCheck.inspect(sound).durationMs, 2000);
      expect(stickers[1].containsKey('sound'), isFalse);
      // Un son abîmé ne doit pas faire refuser tout le pack.
      expect(stickers[2].containsKey('sound'), isFalse);
    });

    test('Opus indisponible : repli en .m4a conforme', () async {
      opusWorks = false;
      final r = await IosSound.prepare(
        input: 'x.m4a',
        outputBase: '${tmp.path}/snd',
      );
      expect(r.path, endsWith('.m4a'));
      final bytes = File(r.path).readAsBytesSync();
      expect(WaSoundCheck.inspect(bytes).error, isNull);
    });
  });
}
