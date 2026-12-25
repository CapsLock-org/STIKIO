import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/services/sound_engine.dart';
import 'package:stikio/services/sound_fx.dart';
import 'package:stikio/services/sound_sticker_exporter.dart';

void main() {
  group('Bruitages synthétisés', () {
    for (final fx in SoundFx.values) {
      test('${fx.name} : non vide, borné, audible, ≤ 10 s', () {
        final s = SoundFxLibrary.synth(fx);
        expect(s, isNotEmpty);
        expect(s.length, lessThanOrEqualTo(SoundFxLibrary.sampleRate * 10));
        var peak = 0.0;
        for (final v in s) {
          expect(v.isFinite, isTrue);
          if (v.abs() > peak) peak = v.abs();
        }
        expect(peak, lessThanOrEqualTo(1.0));
        expect(peak, greaterThan(0.3));
      });
    }

    test('en-tête WAV PCM 16 bits mono', () {
      final samples = Float64List.fromList([0, 0.5, -0.5, 1, -1]);
      final wav = SoundFxLibrary.wav(samples);
      final b = ByteData.sublistView(wav);
      String str(int o, int n) => String.fromCharCodes(wav.sublist(o, o + n));
      expect(str(0, 4), 'RIFF');
      expect(str(8, 4), 'WAVE');
      expect(str(12, 4), 'fmt ');
      expect(str(36, 4), 'data');
      expect(b.getUint16(20, Endian.little), 1); // PCM
      expect(b.getUint16(22, Endian.little), 1); // mono
      expect(b.getUint32(24, Endian.little), SoundFxLibrary.sampleRate);
      expect(b.getUint32(40, Endian.little), samples.length * 2);
      expect(wav.length, 44 + samples.length * 2);
      expect(b.getInt16(44 + 3 * 2, Endian.little), 32767);
      expect(b.getInt16(44 + 4 * 2, Endian.little), -32767);
    });
  });

  test('effets de voix : codes uniques, « Normal » sans traitement', () {
    final codes = VoiceEffect.values.map((e) => e.code).toSet();
    expect(codes.length, VoiceEffect.values.length);
    expect(VoiceEffect.none.code, isEmpty);
  });

  testWidgets(
    'composition vidéo : 512×512 opaque, fond visible dans les marges',
    (tester) async {
      await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawCircle(
          const Offset(50, 50),
          40,
          Paint()..color = const Color(0xFFFF0000),
        );
        final img = await recorder.endRecording().toImage(100, 100);
        final rgba = await SoundStickerExporter.composeFrame(
          img,
          const Color(0xFF00FF00),
        );
        const side = SoundStickerExporter.side;
        expect(rgba.length, side * side * 4);
        // Coin : fond vert opaque.
        expect(rgba.sublist(0, 4), [0, 255, 0, 255]);
        // Centre : le sticker (rouge).
        final c = ((side ~/ 2) * side + side ~/ 2) * 4;
        expect(rgba[c], greaterThan(200));
        expect(rgba[c + 1], lessThan(60));
        expect(rgba[c + 3], 255);
        img.dispose();
      });
    },
  );
}
