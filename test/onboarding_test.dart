import 'package:stikio/l10n/app_localizations.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/onboarding/onboarding.dart';
import 'package:stikio/onboarding/stikio_showcase.dart';
import 'package:stikio/theme/stikio_theme.dart';

final _a = GlobalKey(debugLabel: 'a');
final _b = GlobalKey(debugLabel: 'b');

/// Deux cibles : [_a] (toucher = action) puis [_b] (dernière bulle).
Widget _app({VoidCallback? onTapA}) => MaterialApp(
  locale: const Locale('fr'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  home: Scaffold(
    body: Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        StikioShowcase(
          showcaseKey: _a,
          title: 'Titre A',
          description: 'Texte A',
          onTargetTap: onTapA,
          child: const SizedBox(width: 80, height: 40, child: Text('cible A')),
        ),
        StikioShowcase(
          showcaseKey: _b,
          title: 'Titre B',
          description: 'Texte B',
          nextLabel: 'Créer mon sticker',
          child: const SizedBox(width: 80, height: 40, child: Text('cible B')),
        ),
      ],
    ),
  ),
);

/// Laisse passer les animations de la bulle (elle bouge en boucle : pas de
/// pumpAndSettle).
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('stikio_onboarding_');
    Onboarding.debugDirectory = () async => dir;
    Onboarding.debugReset();
  });

  tearDown(() async {
    Onboarding.debugReset();
    Onboarding.debugDirectory = null;
    // « Passer tout » écrit en tâche de fond : laisser l'écriture finir.
    for (var i = 0; i < 20; i++) {
      try {
        dir.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  /// Démarre [Guide.home] sur les deux cibles (les accès disque se font hors
  /// de l'horloge simulée des tests).
  Future<bool> start(WidgetTester tester, {VoidCallback? onFinish}) async {
    final started = await tester.runAsync(
      () => Onboarding.start(
        Guide.home,
        [_a, _b],
        delay: Duration.zero,
        onFinish: onFinish,
      ),
    );
    await _settle(tester);
    return started ?? false;
  }

  testWidgets('une seule fois, même après redémarrage de l’appli', (
    tester,
  ) async {
    Onboarding.register();
    await tester.pumpWidget(_app());
    expect(await start(tester), isTrue);
    expect(find.text('Titre A'), findsOneWidget);

    // Fermé au milieu : ne revient pas, ni dans la séance ni au prochain lancement.
    await tester.tap(find.text('Passer tout'));
    await _settle(tester);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    Onboarding.debugReset();
    Onboarding.register();
    await tester.pumpWidget(_app());
    expect(await start(tester), isFalse);
    expect(find.text('Titre A'), findsNothing);
  });

  testWidgets('un guide fini normalement ne se relance pas non plus', (
    tester,
  ) async {
    Onboarding.register();
    await tester.pumpWidget(_app());
    expect(await start(tester), isTrue);
    await tester.tap(find.text('Suivant'));
    await _settle(tester);
    await tester.tap(find.text('Créer mon sticker'));
    await _settle(tester);
    expect(Onboarding.running, isNull);

    Onboarding.debugReset();
    Onboarding.register();
    await tester.pumpWidget(_app());
    expect(await start(tester), isFalse);
  });

  testWidgets('« Passer tout » coupe aussi les guides des autres écrans', (
    tester,
  ) async {
    Onboarding.register();
    await tester.pumpWidget(_app());
    await start(tester);
    await tester.tap(find.text('Passer tout'));
    await _settle(tester);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    for (final g in Guide.values) {
      expect(
        await tester.runAsync(() => Onboarding.isPending(g)),
        isFalse,
        reason: g.name,
      );
    }
  });

  testWidgets('sans « Passer tout », les autres écrans gardent leur guide', (
    tester,
  ) async {
    Onboarding.register();
    await tester.pumpWidget(_app());
    await start(tester);
    expect(
      await tester.runAsync(() => Onboarding.isPending(Guide.home)),
      isFalse,
    );
    expect(
      await tester.runAsync(() => Onboarding.isPending(Guide.create)),
      isTrue,
    );
    expect(
      await tester.runAsync(() => Onboarding.isPending(Guide.sounds)),
      isTrue,
    );
  });

  testWidgets('la dernière bulle enchaîne sur la suite (création)', (
    tester,
  ) async {
    var next = 0;
    Onboarding.register();
    await tester.pumpWidget(_app());
    await start(tester, onFinish: () => next++);
    await tester.tap(find.text('Suivant'));
    await _settle(tester);
    expect(find.text('Titre B'), findsOneWidget);
    await tester.tap(find.text('Créer mon sticker'));
    await _settle(tester);
    expect(next, 1);
  });

  testWidgets('toucher la cible fait l’action et termine ce guide', (
    tester,
  ) async {
    var tapped = 0;
    var finished = 0;
    Onboarding.register();
    await tester.pumpWidget(_app(onTapA: () => tapped++));
    await start(tester, onFinish: () => finished++);
    await tester.tap(find.text('cible A'), warnIfMissed: false);
    await _settle(tester);
    expect(tapped, 1);
    // L'action prend le relais : pas d'enchaînement « fin de guide » en double.
    expect(finished, 0);
    expect(Onboarding.running, isNull);
    expect(find.text('Titre A'), findsNothing);
  });

  testWidgets('boutons lisibles : texte d’une autre couleur que leur fond', (
    tester,
  ) async {
    Onboarding.register();
    await tester.pumpWidget(_app());
    await start(tester);

    Color? backgroundOf(String label) {
      final box = find
          .ancestor(of: find.text(label), matching: find.byType(Container))
          .first;
      final deco = tester.widget<Container>(box).decoration as BoxDecoration?;
      return deco?.color;
    }

    final next = tester.widget<Text>(find.text('Suivant'));
    expect(backgroundOf('Suivant'), StikioColors.violet);
    expect(next.style?.color, StikioColors.white);

    final skip = tester.widget<Text>(find.text('Passer tout'));
    expect(backgroundOf('Passer tout'), Colors.transparent);
    expect(skip.style?.color, StikioColors.encreDouce);

    // Titre et texte sombres sur la bulle blanche.
    expect(
      tester.widget<Text>(find.text('Titre A')).style?.color,
      StikioColors.encre,
    );
    expect(
      tester.widget<Text>(find.text('Texte A')).style?.color,
      StikioColors.encreDouce,
    );

    await tester.tap(find.text('Passer tout'));
    await _settle(tester);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });

  testWidgets('sans guides branchés, les écrans s’affichent normalement', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    expect(find.text('cible A'), findsOneWidget);
    expect(find.text('Titre A'), findsNothing);
  });
}
