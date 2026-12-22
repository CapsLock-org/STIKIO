// Captures pour l'App Store, rendues avec les vrais écrans de l'appli et des
// stickers neutres dessinés ici (aucune donnée de l'utilisateur).
//
//   flutter test tool/store_screens.dart   → store/ios_screenshots/<langue>/<appareil>/*.png
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/l10n/app_localizations.dart';
import 'package:stikio/l10n/locale_controller.dart';
import 'package:stikio/models/sticker_models.dart';
import 'package:stikio/screens/pack_screen.dart';
import 'package:stikio/screens/packs_screen.dart';
import 'package:stikio/services/pack_store.dart';
import 'package:stikio/services/sound_library.dart';
import 'package:stikio/theme/stikio_theme.dart';

const _out = 'store/ios_screenshots';

class _Device {
  const _Device(this.name, this.w, this.h, this.ratio);
  final String name;
  final double w, h, ratio; // w, h en pixels réels
}

const _devices = [
  _Device('iphone_1179x2556', 1179, 2556, 3),
  _Device('ipad_2048x2732', 2048, 2732, 2),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Les tests n'embarquent pas la police des icônes : on la prend dans le SDK.
  setUpAll(() async {
    // Plugins audio / micro absents des tests : réponses vides.
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in const [
      'com.llfbandit.record/messages',
      'xyz.luan/audioplayers.global',
      'xyz.luan/audioplayers',
    ]) {
      messenger.setMockMethodCallHandler(
        MethodChannel(name),
        (_) async => null,
      );
    }
    for (final name in const ['xyz.luan/audioplayers.global/events']) {
      messenger.setMockStreamHandler(
        EventChannel(name),
        MockStreamHandler.inline(onListen: (_, _) {}),
      );
    }
    final f = File(
      '${Platform.environment['FLUTTER_ROOT'] ?? 'C:/dev/flutter'}'
      '/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    await loader.load();
  });

  for (final lang in const ['fr', 'en']) {
    for (final d in _devices) {
      testWidgets('captures $lang ${d.name}', (tester) async {
        // ignore: invalid_use_of_visible_for_testing_member
        LocaleController.instance.debugChoice = Locale(lang);
        // Plugins natifs absents des tests : on ignore ces seules erreurs.
        final prev = FlutterError.onError;
        FlutterError.onError = (d) {
          if (d.exception is MissingPluginException) return;
          prev?.call(d);
        };
        addTearDown(() => FlutterError.onError = prev);
        tester.view.devicePixelRatio = d.ratio;
        tester.view.physicalSize = Size(d.w, d.h);
        addTearDown(tester.view.reset);

        final tmp = Directory.systemTemp.createTempSync('stikio_shots');
        addTearDown(() => tmp.deleteSync(recursive: true));

        late PackStore store;
        late SoundLibrary sounds;
        await tester.runAsync(() async {
          store = await _fakeStore(tmp, lang);
          sounds = SoundLibrary();
          await sounds.init(root: Directory('${tmp.path}/sounds'));
        });

        final key = GlobalKey();
        Widget app(Widget home) => RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: Locale(lang),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: buildStikioTheme(),
            home: home,
          ),
        );

        Future<void> shot(String name) async {
          await tester.runAsync(() async {
            final b =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final img = await b.toImage(pixelRatio: d.ratio);
            final data = await img.toByteData(format: ui.ImageByteFormat.png);
            final f = File('$_out/$lang/${d.name}/$name.png')
              ..createSync(recursive: true);
            f.writeAsBytesSync(data!.buffer.asUint8List());
          });
        }

        Future<void> settle() async {
          for (var i = 0; i < 6; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)),
            );
            await tester.pump(const Duration(milliseconds: 200));
          }
        }

        await tester.pumpWidget(
          app(PacksScreen(store: store, sounds: sounds, tourReady: false)),
        );
        await settle();
        await shot('1_packs');

        await tester.pumpWidget(
          app(
            PackScreen(store: store, sounds: sounds, pack: store.packs.first),
          ),
        );
        await settle();
        await shot('2_pack');
      });
    }
  }
}

// ---------------------------------------------------------------------------
// Données neutres
// ---------------------------------------------------------------------------

Future<PackStore> _fakeStore(Directory tmp, String lang) async {
  final fr = lang == 'fr';
  final store = PackStore()..root = Directory('${tmp.path}/packs');
  store.root.createSync(recursive: true);

  final specs = <(String, String, List<int>)>[
    (fr ? 'Mes humeurs' : 'My moods', 'Stikio', List.generate(12, (i) => i)),
    (fr ? 'Fêtes' : 'Party', 'Stikio', List.generate(8, (i) => i + 3)),
    (fr ? 'Les copains' : 'Friends', 'Stikio', List.generate(6, (i) => i + 6)),
  ];
  var n = 0;
  for (final (name, publisher, faces) in specs) {
    final p = StickerPack(
      identifier: 'demo${n++}',
      name: name,
      publisher: publisher,
    );
    final dir = Directory('${store.root.path}/${p.identifier}')
      ..createSync(recursive: true);
    var k = 0;
    for (final f in faces) {
      final file = 's_${p.identifier}_$k.webp';
      File('${dir.path}/$file').writeAsBytesSync(await _face(f));
      p.stickers.add(
        StickerItem(id: '${p.identifier}_$k', file: file, emojis: const ['✨']),
      );
      k++;
    }
    p.trayStickerId = p.stickers.first.id;
    File('${dir.path}/tray.png').writeAsBytesSync(await _face(faces.first, 96));
    store.packs.add(p);
  }
  store.lastPackId = store.packs.first.identifier;
  return store;
}

/// Petit visage de dessin animé : couleur et expression selon [i].
Future<List<int>> _face(int i, [int size = 512]) async {
  const colors = [
    Color(0xFFFFC83D),
    Color(0xFFFF7A6B),
    Color(0xFF6BD4A5),
    Color(0xFF7C5CFF),
    Color(0xFF4CC3F5),
    Color(0xFFFF9BD2),
  ];
  final s = size.toDouble();
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final base = colors[i % colors.length];
  final ctr = Offset(s / 2, s / 2);
  // contour blanc de sticker
  c.drawCircle(ctr, s * 0.47, Paint()..color = Colors.white);
  c.drawCircle(ctr, s * 0.43, Paint()..color = base);
  final dark = Paint()..color = const Color(0xFF2A1B4D);
  final line = Paint()
    ..color = const Color(0xFF2A1B4D)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = s * 0.035;
  final eyeY = s * 0.42;
  switch (i % 4) {
    case 0: // content
      c.drawCircle(Offset(s * 0.36, eyeY), s * 0.045, dark);
      c.drawCircle(Offset(s * 0.64, eyeY), s * 0.045, dark);
      c.drawArc(
        Rect.fromCenter(
          center: Offset(s * 0.5, s * 0.55),
          width: s * 0.34,
          height: s * 0.26,
        ),
        0.15 * math.pi,
        0.7 * math.pi,
        false,
        line,
      );
    case 1: // clin d'œil
      c.drawCircle(Offset(s * 0.36, eyeY), s * 0.045, dark);
      c.drawArc(
        Rect.fromCenter(
          center: Offset(s * 0.64, eyeY + s * 0.02),
          width: s * 0.1,
          height: s * 0.08,
        ),
        math.pi,
        math.pi,
        false,
        line,
      );
      c.drawArc(
        Rect.fromCenter(
          center: Offset(s * 0.5, s * 0.56),
          width: s * 0.36,
          height: s * 0.24,
        ),
        0.1 * math.pi,
        0.8 * math.pi,
        false,
        line,
      );
    case 2: // surpris
      c.drawCircle(Offset(s * 0.36, eyeY), s * 0.05, dark);
      c.drawCircle(Offset(s * 0.64, eyeY), s * 0.05, dark);
      c.drawOval(
        Rect.fromCenter(
          center: Offset(s * 0.5, s * 0.62),
          width: s * 0.13,
          height: s * 0.17,
        ),
        dark,
      );
    default: // lunettes
      final glass = Paint()
        ..color = const Color(0xFF2A1B4D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.03;
      c.drawCircle(Offset(s * 0.35, eyeY), s * 0.09, dark);
      c.drawCircle(Offset(s * 0.65, eyeY), s * 0.09, dark);
      c.drawLine(Offset(s * 0.44, eyeY), Offset(s * 0.56, eyeY), glass);
      c.drawArc(
        Rect.fromCenter(
          center: Offset(s * 0.5, s * 0.58),
          width: s * 0.3,
          height: s * 0.18,
        ),
        0.1 * math.pi,
        0.8 * math.pi,
        false,
        line,
      );
  }
  final img = await rec.endRecording().toImage(size, size);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}
