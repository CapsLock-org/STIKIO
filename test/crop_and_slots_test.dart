import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/services/sticker_renderer.dart';
import 'package:stikio/services/whatsapp_service.dart';
import 'package:stikio/theme/stikio_theme.dart';
import 'package:stikio/widgets/crop_cut_dialog.dart';
import 'package:stikio/widgets/whatsapp_flow.dart';

/// Image rouge opaque.
Future<ui.Image> _solid(int w, int h) {
  final rec = ui.PictureRecorder();
  Canvas(rec).drawRect(
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..color = const Color(0xFFFF0000),
  );
  return rec.endRecording().toImage(w, h);
}

Future<ByteData> _rgba(ui.Image img) async =>
    (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;

int _alpha(ByteData d, ui.Image img, int x, int y) => d.getUint8((y * img.width + x) * 4 + 3);

/// Image 512×512 de bruit : le pire cas pour le poids d'un sticker.
Future<Uint8List> _noisePng() async {
  final rnd = math.Random(7);
  final px = Uint8List(512 * 512 * 4);
  for (var i = 0; i < px.length; i++) {
    px[i] = i % 4 == 3 ? 255 : rnd.nextInt(256);
  }
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(px, 512, 512, ui.PixelFormat.rgba8888, done.complete);
  final img = await done.future;
  return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

void main() {
  test('softenPng garde 512×512 et allège une image chargée', () async {
    final png = await _noisePng();
    final soft = await StickerRenderer.softenPng(png, 0.5);
    final b = ByteData.sublistView(soft);
    expect(b.getUint32(16), 512);
    expect(b.getUint32(20), 512);
    // Moins de détail fin : l'écart moyen entre pixels voisins chute.
    Future<double> grain(Uint8List bytes) async {
      final img = await StickerRenderer.decode(bytes);
      final d = await _rgba(img);
      var sum = 0;
      for (var y = 0; y < 512; y += 4) {
        for (var x = 0; x < 511; x++) {
          final o = (y * 512 + x) * 4;
          sum += (d.getUint8(o) - d.getUint8(o + 4)).abs();
        }
      }
      return sum / (128 * 511);
    }

    expect(await grain(soft), lessThan(await grain(png) / 2));
  });

  test('refus WhatsApp traduit en français', () {
    const r = AddPackResult(added: false, error: 'handleStickerPackPreviewResult/failed');
    expect(r.readableError, contains('trop lourd'));
    const cancel = AddPackResult(added: false, error: 'cancelled_or_failed');
    expect(cancel.readableError, isNull);
  });

  test('icône du pack : redessinée en 96×96 quelle que soit la source', () async {
    final src = await _solid(512, 512);
    final png = (await src.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    final tray = await StickerRenderer.trayPng(png);
    final b = ByteData.sublistView(tray);
    expect(b.getUint32(16), StickerRenderer.trayIconSize); // largeur (IHDR)
    expect(b.getUint32(20), StickerRenderer.trayIconSize); // hauteur
    expect(tray.length, lessThan(50 * 1024));
  });

  group('CropShapes', () {
    test('cercle : sortie carrée, coins transparents, centre opaque', () async {
      final src = await _solid(400, 200);
      // Cadre carré en pixels : 0.5 de la largeur (200 px) × toute la hauteur.
      final out = await CropShapes.frame(src, const Rect.fromLTWH(0.25, 0, 0.5, 1), oval: true);
      expect(out.width, 200);
      expect(out.height, 200);
      final d = await _rgba(out);
      expect(_alpha(d, out, 2, 2), 0);
      expect(_alpha(d, out, 197, 197), 0);
      expect(_alpha(d, out, 100, 100), 255);
      expect(_alpha(d, out, 100, 3), 255); // bord haut du cercle
    });

    test('rectangle : garde tout le cadre', () async {
      final src = await _solid(300, 300);
      final out = await CropShapes.frame(src, const Rect.fromLTWH(0.1, 0.1, 0.5, 0.3));
      expect(out.width, 150);
      expect(out.height, 90);
      final d = await _rgba(out);
      expect(_alpha(d, out, 0, 0), 255);
      expect(_alpha(d, out, 149, 89), 255);
    });

    test('polygone : recadré sur le triangle, extérieur transparent', () async {
      final src = await _solid(200, 200);
      final out = await CropShapes.outline(src, const [
        Offset(0.5, 0.1),
        Offset(0.9, 0.9),
        Offset(0.1, 0.9),
      ]);
      expect(out.width, 160);
      expect(out.height, 160);
      final d = await _rgba(out);
      expect(_alpha(d, out, 2, 2), 0); // coin haut-gauche hors triangle
      expect(_alpha(d, out, 157, 2), 0); // coin haut-droit hors triangle
      expect(_alpha(d, out, 80, 150), 255); // base du triangle
    });
  });

  group('Écran de découpe', () {
    Finder imageFinder() =>
        find.descendant(of: find.byType(AspectRatio), matching: find.byType(CustomPaint)).first;

    Future<Rect> open(WidgetTester tester, String mode) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final src = (await tester.runAsync(() => _solid(200, 200)))!;
      await tester.pumpWidget(
        MaterialApp(theme: buildStikioTheme(), home: CropCutDialog(image: src)),
      );
      await tester.tap(find.text(mode));
      await tester.pumpAndSettle();
      return tester.getRect(imageFinder());
    }

    String hint(WidgetTester tester) => find
        .textContaining('coins')
        .evaluate()
        .map((e) => (e.widget as Text).data)
        .join();

    testWidgets('polygone : chaque touche pose un coin, l’image ne bouge pas', (tester) async {
      final box = await open(tester, 'Polygone');
      expect(hint(tester), contains('0/3'));

      final taps = [
        Offset(box.center.dx, box.top + 4),
        Offset(box.right - 4, box.bottom - 4),
        Offset(box.left + 4, box.bottom - 4),
      ];
      for (final t in taps) {
        await tester.tapAt(t);
        await tester.pumpAndSettle();
        // Les boutons Annuler/Effacer apparus ne doivent pas déplacer l'image.
        expect(tester.getRect(imageFinder()), box);
      }
      expect(hint(tester), startsWith('3 coins'));

      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(hint(tester), contains('2/3'));
    });

    testWidgets('polygone incomplet : on reste sur l’écran avec un conseil', (tester) async {
      final box = await open(tester, 'Polygone');
      await tester.tapAt(box.center);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Appliquer la découpe'));
      await tester.pump();
      expect(find.text('Pose au moins 3 coins sur l’image.'), findsOneWidget);
      expect(find.byType(CropCutDialog), findsOneWidget);
    });

    testWidgets('cercle : les ratios sont masqués', (tester) async {
      await open(tester, 'Cercle');
      expect(find.text('16:9'), findsNothing);
      expect(find.textContaining('Déplace le cercle'), findsOneWidget);
    });
  });

  testWidgets('cases vides numérotées du minimum WhatsApp', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildStikioTheme(),
        home: Scaffold(
          body: Row(
            children: [
              for (final n in [2, 3])
                SizedBox(
                  width: 100,
                  height: 100,
                  child: EmptyStickerSlot(number: n, caption: 'requis', onTap: () => taps++),
                ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('requis'), findsNWidgets(2));
    await tester.tap(find.text('3'));
    expect(taps, 1);
  });
}
