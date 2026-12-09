import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/services/sound_engine.dart';
import 'package:stikio/services/sound_fx.dart';
import 'package:stikio/services/sound_sticker_exporter.dart';
import 'package:stikio/widgets/audio_trimmer.dart';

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

  testWidgets('composition vidéo : 512×512 opaque, fond visible dans les marges', (tester) async {
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawCircle(const Offset(50, 50), 40, Paint()..color = const Color(0xFFFF0000));
      final img = await recorder.endRecording().toImage(100, 100);
      final rgba = await SoundStickerExporter.composeFrame(img, const Color(0xFF00FF00));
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
  });

  group('AudioTrimmer', () {
    Future<List<(int, int)>> pump(WidgetTester tester, {required int start, required int dur}) async {
      final changes = <(int, int)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                child: AudioTrimmer(
                  peaks: List.filled(40, 0.5),
                  totalMs: 20000,
                  startMs: start,
                  durationMs: dur,
                  minMs: 500,
                  maxMs: 10000,
                  onChanged: (s, d) => changes.add((s, d)),
                ),
              ),
            ),
          ),
        ),
      );
      return changes;
    }

    testWidgets('glisser la fenêtre la déplace sans changer sa durée', (tester) async {
      final changes = await pump(tester, start: 0, dur: 5000);
      final box = tester.getRect(find.byType(AudioTrimmer));
      // Milieu de la sélection (0–5 s sur 20 s → 0–100 px) puis +100 px (= +5 s).
      await tester.dragFrom(Offset(box.left + 50, box.center.dy), const Offset(100, 0));
      expect(changes, isNotEmpty);
      final (s, d) = changes.last;
      expect(d, 5000);
      expect(s, closeTo(5000, 400));
    });

    testWidgets('le bord droit est plafonné à 10 s', (tester) async {
      final changes = await pump(tester, start: 0, dur: 5000);
      final box = tester.getRect(find.byType(AudioTrimmer));
      await tester.dragFrom(Offset(box.left + 100, box.center.dy), const Offset(290, 0));
      final (s, d) = changes.last;
      expect(s, 0);
      expect(d, 10000);
    });

    testWidgets('le bord gauche respecte la durée minimale', (tester) async {
      final changes = await pump(tester, start: 2000, dur: 3000);
      final box = tester.getRect(find.byType(AudioTrimmer));
      // Bord gauche à 40 px, on le pousse au-delà du bord droit (100 px).
      await tester.dragFrom(Offset(box.left + 40, box.center.dy), const Offset(200, 0));
      final (s, d) = changes.last;
      expect(d, 500);
      expect(s + d, 5000);
    });
  });
}
