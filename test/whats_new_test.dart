import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:stikio/l10n/app_localizations.dart';
import 'package:stikio/l10n/locale_controller.dart';
import 'package:stikio/onboarding/onboarding.dart';
import 'package:stikio/screens/packs_screen.dart';
import 'package:stikio/services/pack_store.dart';
import 'package:stikio/services/sound_library.dart';
import 'package:stikio/theme/stikio_theme.dart';
import 'package:stikio/widgets/sound_browser.dart';

void main() {
  late Directory dir;
  File flags() => File('${dir.path}/showcase_flags.txt');

  /// Nouveau lancement de l'appli : rien en mémoire, tout sur le disque.
  void relaunch() {
    Onboarding.debugReset();
    Onboarding.register();
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('stikio_news');
    Onboarding.debugDirectory = () async => dir;
    relaunch();
  });
  tearDown(() {
    Onboarding.debugReset();
    Onboarding.debugDirectory = null;
    LocaleController.instance.debugChoice = const Locale('fr');
    dir.deleteSync(recursive: true);
  });

  group('annonce', () {
    testWidgets('après une mise à jour : une seule fois', (tester) async {
      flags().writeAsStringSync('home_v2\ncreate_v2\n');
      await tester.runAsync(() async {
        expect(await Onboarding.takeNews(), isTrue);
        expect(await Onboarding.takeNews(), isFalse);
        relaunch();
        expect(await Onboarding.takeNews(), isFalse);
      });
      expect(flags().readAsLinesSync(), containsAll(['home_v2', 'create_v2']));
    });

    testWidgets('aussi pour qui avait passé les guides', (tester) async {
      flags().writeAsStringSync('skip_all_v2\n');
      await tester.runAsync(() async {
        expect(await Onboarding.takeNews(), isTrue);
      });
    });

    testWidgets('jamais à la première installation, ni ensuite', (
      tester,
    ) async {
      await tester.runAsync(() async {
        expect(await Onboarding.takeNews(), isFalse);
        expect(await Onboarding.isPending(Guide.home), isTrue);
        // Le guide d'accueil est vu, puis l'appli est relancée.
        flags().writeAsStringSync('home_v2\n', mode: FileMode.append);
        relaunch();
        expect(await Onboarding.takeNews(), isFalse);
      });
    });
  });

  group('écran', () {
    const texts = {
      'fr': ('Quoi de neuf', 'Le son de tes vidéos', 'Essayer', 'Plus tard'),
      'en': ('What’s new', 'The sound of your videos', 'Try it', 'Later'),
    };

    /// Ouvre l'accueil et laisse passer les lectures de fichiers.
    Future<void> open(WidgetTester tester, String lang, double width) async {
      LocaleController.instance.debugChoice = Locale(lang);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 640);
      addTearDown(tester.view.reset);
      final previous = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.exception is! MissingPluginException) previous?.call(d);
      };
      addTearDown(() => FlutterError.onError = previous);
      final messenger = tester.binding.defaultBinaryMessenger;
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
      messenger.setMockStreamHandler(
        const EventChannel('xyz.luan/audioplayers.global/events'),
        MockStreamHandler.inline(onListen: (_, _) {}),
      );
      final sounds = SoundLibrary();
      final store = PackStore()..root = dir;
      await tester.runAsync(
        () => sounds.init(root: Directory('${dir.path}/sounds')),
      );
      // Comme dans l'appli : prêt seulement une fois l'animation du départ finie.
      final key = UniqueKey();
      Widget app({required bool ready}) => MaterialApp(
        key: key,
        locale: Locale(lang),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: buildStikioTheme(),
        home: PacksScreen(store: store, sounds: sounds, tourReady: ready),
      );
      await tester.pumpWidget(app(ready: false));
      for (var i = 0; i < 20; i++) {
        if (i == 5) await tester.pumpWidget(app(ready: true));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    for (final MapEntry(key: lang, value: t) in texts.entries) {
      for (final width in const [320.0, 411.0]) {
        testWidgets('$lang, ${width.toInt()} de large', (tester) async {
          flags().writeAsStringSync('skip_all_v2\n');
          await open(tester, lang, width);
          expect(find.text(t.$1), findsOneWidget);
          expect(find.text(t.$2), findsOneWidget);
          await tester.tap(find.text(t.$4));
          await tester.pumpAndSettle();
          expect(find.text(t.$1), findsNothing);
          expect(find.byType(SoundBrowser), findsNothing);

          relaunch();
          await open(tester, lang, width);
          expect(find.text(t.$1), findsNothing);
        });
      }
    }

    testWidgets('« Essayer » ouvre l’onglet Sons', (tester) async {
      flags().writeAsStringSync('skip_all_v2\n');
      await open(tester, 'fr', 411);
      await tester.tap(find.text('Essayer'));
      await tester.pumpAndSettle();
      expect(find.byType(SoundBrowser), findsOneWidget);
      expect(find.text('Importer'), findsOneWidget);
    });

    testWidgets('première installation : le guide, pas l’annonce', (
      tester,
    ) async {
      await open(tester, 'fr', 411);
      expect(find.text('Quoi de neuf'), findsNothing);
      expect(Onboarding.running, Guide.home);
    });
  });
}
