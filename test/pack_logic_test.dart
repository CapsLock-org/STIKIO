import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:stikio/models/sticker_draft.dart';
import 'package:stikio/models/sticker_models.dart';
import 'package:stikio/services/sticker_renderer.dart';
import 'package:stikio/services/webp_animator.dart';

/// WebP statique 512x512 factice : VP8X (alpha) + ALPH + VP8 (en-tête lossy).
Uint8List fakeStaticWebp({int w = 512, int h = 512}) {
  final b = BytesBuilder();
  void chunk(String tag, List<int> data) {
    b.add(tag.codeUnits);
    final n = data.length;
    b.add([n & 0xFF, (n >> 8) & 0xFF, (n >> 16) & 0xFF, (n >> 24) & 0xFF]);
    b.add(data);
    if (n.isOdd) b.addByte(0);
  }

  final vp8x = List<int>.filled(10, 0)
    ..[0] = 0x10
    ..[4] = (w - 1) & 0xFF
    ..[5] = ((w - 1) >> 8) & 0xFF
    ..[7] = (h - 1) & 0xFF
    ..[8] = ((h - 1) >> 8) & 0xFF;
  chunk('VP8X', vp8x);
  chunk('ALPH', [1, 2, 3]);
  // Frame tag (3) + start code 9d 01 2a + largeur/hauteur 14 bits.
  chunk('VP8 ', [
    0,
    0,
    0,
    0x9d,
    0x01,
    0x2a,
    w & 0xFF,
    (w >> 8) & 0x3F,
    h & 0xFF,
    (h >> 8) & 0x3F,
    7,
    7,
  ]);
  final body = b.toBytes();
  final n = body.length + 4;
  return Uint8List.fromList([
    ...'RIFF'.codeUnits,
    n & 0xFF,
    (n >> 8) & 0xFF,
    (n >> 16) & 0xFF,
    (n >> 24) & 0xFF,
    ...'WEBP'.codeUnits,
    ...body,
  ]);
}

void main() {
  group('WebpInfo', () {
    test('lit les dimensions d’un WebP statique', () {
      final info = WebpInfo.parse(fakeStaticWebp());
      expect(info.valid, isTrue);
      expect(info.width, 512);
      expect(info.height, 512);
      expect(info.animated, isFalse);
    });

    test('détecte une dimension non conforme', () {
      final info = WebpInfo.parse(fakeStaticWebp(w: 300, h: 300));
      expect(info.width, 300);
    });

    test('lit les durées de frames d’un WebP animé', () {
      final anim = WebpAnimator.muxFrames([
        fakeStaticWebp(),
        fakeStaticWebp(),
        fakeStaticWebp(),
      ], frameDurationMs: 80);
      final info = WebpInfo.parse(anim);
      expect(info.animated, isTrue);
      expect(info.width, 512);
      expect(info.frameDurationsMs, [80, 80, 80]);
      expect(info.totalDurationMs, 240);
    });

    test('rejette des octets qui ne sont pas un WebP', () {
      expect(WebpInfo.parse(Uint8List(64)).valid, isFalse);
    });
  });

  group('Emballage statique ⇄ animé', () {
    test('aller-retour sans perte des chunks image', () {
      final original = fakeStaticWebp();
      final wrapped = WebpAnimator.wrapStaticAsAnimated(original);
      expect(WebpAnimator.isAnimatedWebp(wrapped), isTrue);

      final back = WebpAnimator.unwrapFirstFrame(wrapped);
      expect(WebpAnimator.isAnimatedWebp(back), isFalse);
      expect(back, original);
    });

    test('unwrap ne touche pas un WebP déjà statique', () {
      final s = fakeStaticWebp();
      expect(WebpAnimator.unwrapFirstFrame(s), same(s));
    });
  });

  group('Modèles', () {
    test('emojis : dédoublonnés, 3 max, défaut si vide', () {
      expect(StickerItem(id: '1', file: 'a.webp').emojis, ['✨']);
      expect(
        StickerItem(
          id: '1',
          file: 'a.webp',
          emojis: ['😂', '😂', ' ', '🔥', '❤️', '👍'],
        ).emojis,
        ['😂', '🔥', '❤️'],
      );
    });

    test('pack JSON : aller-retour complet', () {
      final p = StickerPack(
        identifier: 'pack_1',
        name: 'Test',
        publisher: 'Moi',
        trayStickerId: 'b',
        stickers: [
          StickerItem(id: 'a', file: 's_a.webp', emojis: ['😂']),
          StickerItem(
            id: 'b',
            file: 's_b.webp',
            animated: true,
            wrapped: true,
            audio: 'audio/b.m4a',
          ),
        ],
      );
      final q = StickerPack.fromJson(p.toJson());
      expect(q.identifier, 'pack_1');
      expect(q.traySticker?.id, 'b');
      expect(q.stickers[1].wrapped, isTrue);
      expect(q.stickers[1].isTrulyAnimated, isFalse);
      expect(q.stickers[1].audio, 'audio/b.m4a');
    });

    test('icône : premier sticker par défaut', () {
      final p = StickerPack(
        identifier: 'x',
        name: 'n',
        publisher: 'p',
        stickers: [StickerItem(id: 'a', file: 'a.webp')],
      );
      expect(p.traySticker?.id, 'a');
      // Plus de minimum de 3 : WhatsApp tranche dès 1 sticker.
      expect(p.isPublishable, isTrue);
      expect(
        StickerPack(identifier: 'y', name: 'n', publisher: 'p').isPublishable,
        isFalse,
      );
    });

    test('effets texte uniquement', () {
      expect(StickerMotion.rainbow.textOnly, isTrue);
      expect(StickerMotion.bounce.textOnly, isFalse);
    });
  });

  test('chaque animation se peint sur toute la boucle sans erreur', () {
    for (final m in StickerMotion.values) {
      for (final shape in [
        StickerShape.none,
        StickerShape.circle,
        StickerShape.stikioFold,
      ]) {
        for (final t in [0.0, 0.25, 0.5, 0.99]) {
          final rec = ui.PictureRecorder();
          StickerPainter(
            backgroundColor: const Color(0xFF6C3BFF),
            shape: shape,
            outlineWidth: 10,
            hasShadow: true,
            motion: m,
            motionT: t,
            doodleStrokes: [
              DoodleStroke(
                points: const [Offset(0.2, 0.2), Offset(0.6, 0.7)],
                color: const Color(0xFFFFC933),
                width: 12,
              ),
            ],
            stamps: [EmojiStamp(id: 's', emoji: '🔥')],
          ).paint(Canvas(rec), const Size(512, 512));
          rec.endRecording().dispose();
        }
      }
    }
  });
}
