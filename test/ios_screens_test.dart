import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/l10n/app_localizations.dart';
import 'package:stikio/l10n/locale_controller.dart';
import 'package:stikio/models/sticker_models.dart';
import 'package:stikio/screens/editor_screen.dart';
import 'package:stikio/screens/pack_screen.dart';
import 'package:stikio/screens/packs_screen.dart';
import 'package:stikio/services/ios_whatsapp.dart';
import 'package:stikio/services/pack_store.dart';
import 'package:stikio/services/sound_library.dart';
import 'package:stikio/theme/stikio_theme.dart';

/// Les vrais écrans en mode iPhone : ils s'ouvrent sans erreur ni débordement,
/// et aucun texte ne parle d'Android (motif de refus d'Apple).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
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
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.sonsticker/whatsapp'),
      (call) async => call.method == 'analyzeAudio'
          ? {
              'durationMs': 2000,
              'peaks': [for (var i = 0; i < 80; i++) (i % 10) / 10],
            }
          : null,
    );
    messenger.setMockStreamHandler(
      const EventChannel('xyz.luan/audioplayers.global/events'),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
  });

  // En fin de fichier seulement : Windows verrouille encore les images lues.
  final folders = <Directory>[];
  tearDownAll(() {
    for (final d in folders) {
      try {
        d.deleteSync(recursive: true);
      } on FileSystemException {
        // Dossier temporaire : le système le videra.
      }
    }
  });

  const sizes = {
    'iPhone SE': Size(375, 667),
    'iPhone 15': Size(393, 852),
    'iPad': Size(1024, 1366),
  };
  for (final lang in const ['fr', 'en']) {
    for (final MapEntry(key: device, value: size) in sizes.entries) {
      testWidgets('$device ($lang)', (tester) async {
        LocaleController.instance.debugChoice = Locale(lang);
        IosWhatsApp.debugSupported = true;
        // Canaux natifs absents des tests : seules erreurs ignorées.
        final previous = FlutterError.onError;
        var step = 'démarrage';
        final problems = <String>[];
        FlutterError.onError = (d) {
          if (d.exception is! MissingPluginException) {
            problems.add('$step : ${d.exceptionAsString()}');
          }
        };
        addTearDown(() {
          FlutterError.onError = previous;
          IosWhatsApp.debugSupported = null;
          LocaleController.instance.debugChoice = const Locale('fr');
        });
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);

        final tmp = Directory.systemTemp.createTempSync('stikio_ios_ui');
        folders.add(tmp);
        final store = PackStore()..root = tmp;
        final sounds = SoundLibrary();
        final pack = StickerPack(
          identifier: 'demo',
          name: 'Demo',
          publisher: 'Stikio',
          stickers: [
            StickerItem(id: 'a', file: 'a.webp', audio: 'audio/a.m4a'),
            StickerItem(id: 'b', file: 'b.webp'),
            StickerItem(id: 'c', file: 'c.webp'),
          ],
        );
        await tester.runAsync(() async {
          await sounds.init(root: Directory('${tmp.path}/sounds'));
          final rec = ui.PictureRecorder();
          Canvas(rec).drawCircle(
            const Offset(256, 256),
            200,
            Paint()..color = Colors.orange,
          );
          final image = await rec.endRecording().toImage(512, 512);
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!
              .buffer
              .asUint8List();
          final dir = store.dirOf(pack)..createSync();
          Directory('${dir.path}/audio').createSync();
          File('${dir.path}/audio/a.m4a').writeAsBytesSync([1]);
          for (final f in ['a.webp', 'b.webp', 'c.webp', 'tray.png']) {
            File('${dir.path}/$f').writeAsBytesSync(png);
          }
        });
        store.packs.add(pack);

        Future<void> settle() async {
          for (var i = 0; i < 4; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 40)),
            );
            await tester.pump(const Duration(milliseconds: 250));
          }
        }

        void check(String where) {
          step = where;
          if (find.textContaining('Android').evaluate().isNotEmpty) {
            problems.add('$where : texte « Android »');
          }
        }

        Widget app(Widget home) => MaterialApp(
          locale: Locale(lang),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: buildStikioTheme(),
          home: home,
        );

        await tester.pumpWidget(
          app(PacksScreen(store: store, sounds: sounds, tourReady: false)),
        );
        await settle();
        check('accueil');

        await tester.tap(find.byIcon(Icons.library_music_outlined));
        await settle();
        check('onglet Sons');

        await tester.pumpWidget(
          app(PackScreen(store: store, sounds: sounds, pack: pack)),
        );
        await settle();
        check('pack');

        // Fiche d'un sticker avec son, puis réglage de ce son.
        await tester.tap(find.byType(Image).first);
        await settle();
        check('fiche');
        if (find.byIcon(Icons.volume_up_rounded).evaluate().isNotEmpty) {
          problems.add('fiche : version sonore Android visible');
        }
        await tester.tap(find.byIcon(Icons.graphic_eq_rounded).last);
        await settle();
        if (find.byType(EditorScreen).evaluate().isEmpty) {
          problems.add('fiche : l’éditeur ne s’ouvre pas');
        }
        check('éditeur, son');
        // Pas de fonction morte (détourage) ni d'emoji d'Apple dans l'image.
        if (find.byIcon(Icons.emoji_emotions_outlined).evaluate().isNotEmpty) {
          problems.add('éditeur : outil Emoji visible');
        }
        await tester.tap(find.byIcon(Icons.image_outlined));
        await settle();
        check('éditeur, image');
        if (find.byIcon(Icons.auto_awesome_rounded).evaluate().isNotEmpty) {
          problems.add('éditeur : « Détourer » visible');
        }
        await tester.tap(find.byIcon(Icons.auto_awesome_outlined));
        await settle();
        check('éditeur, effets');

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
        check('fermeture');
        FlutterError.onError = previous;
        expect(problems, isEmpty);
      });
    }
  }
}
