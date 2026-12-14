import 'package:stikio/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/theme/stikio_theme.dart';
import 'package:stikio/widgets/home_nav_bar.dart';

void main() {
  // Écran du téléphone de test : 1080 × 2400 px, barre de gestes de 39 px.
  const dpr = 2.625;
  const gestureBar = 39 / dpr;
  const screen = Size(1080 / dpr, 2400 / dpr);
  const labels = ['Stickers', 'Créer un sticker', 'Sons'];

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = dpr;
    tester.view.padding = const FakeViewPadding(bottom: 39);
    tester.view.viewPadding = const FakeViewPadding(bottom: 39);
    addTearDown(tester.view.reset);
  }

  final bodyKey = GlobalKey();

  /// Accueil réduit à la barre ; renvoie la marge basse vue par le corps.
  Future<double> pumpHome(
    WidgetTester tester, {
    int selected = 0,
    ValueChanged<int>? onSelect,
    VoidCallback? onCreate,
    VoidCallback? onBodyTap,
  }) async {
    var bodyBottom = double.nan;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          extendBody: true,
          body: Builder(
            builder: (context) {
              bodyBottom = MediaQuery.paddingOf(context).bottom;
              return GestureDetector(
                key: bodyKey,
                behavior: HitTestBehavior.opaque,
                onTap: onBodyTap,
                child: const SizedBox.expand(),
              );
            },
          ),
          bottomNavigationBar: HomeNavBar(
            selected: selected,
            onSelect: onSelect ?? (_) {},
            onCreate: onCreate ?? () {},
          ),
        ),
      ),
    );
    return bodyBottom;
  }

  testWidgets(
    'trois tuiles carrées, centrées, au-dessus de la barre de gestes',
    (tester) async {
      phone(tester);
      await pumpHome(tester);

      final tiles = [for (final l in labels) tester.getRect(find.byTooltip(l))];
      for (final r in tiles) {
        expect(r.width, closeTo(HomeNavBar.tileSize, 0.01));
        expect(r.height, closeTo(HomeNavBar.tileSize, 0.01));
        expect(
          r.bottom,
          closeTo(screen.height - gestureBar - HomeNavBar.bottomGap, 0.01),
        );
      }
      expect(tiles[1].left - tiles[0].right, closeTo(HomeNavBar.gap, 0.01));
      expect(tiles[2].left - tiles[1].right, closeTo(HomeNavBar.gap, 0.01));
      expect(
        (tiles.first.left + tiles.last.right) / 2,
        closeTo(screen.width / 2, 0.01),
      );
    },
  );

  testWidgets(
    'le contenu passe sous la barre et sait quelle place lui laisser',
    (tester) async {
      phone(tester);
      final bodyBottom = await pumpHome(tester);

      expect(
        tester.getRect(find.byKey(bodyKey)).bottom,
        closeTo(screen.height, 0.01),
      );
      expect(
        bodyBottom,
        closeTo(HomeNavBar.tileSize + HomeNavBar.bottomGap + gestureBar, 0.01),
      );
    },
  );

  testWidgets('à côté des tuiles, le toucher va au contenu', (tester) async {
    phone(tester);
    var bodyTaps = 0;
    final picked = <int>[];
    await pumpHome(tester, onSelect: picked.add, onBodyTap: () => bodyTaps++);

    final stickers = tester.getRect(find.byTooltip('Stickers'));
    await tester.tapAt(Offset(stickers.left - 40, stickers.center.dy));
    await tester.pumpAndSettle();

    expect(bodyTaps, 1);
    expect(picked, isEmpty);
  });

  testWidgets('onglet ouvert : icône pleine, les autres au trait', (
    tester,
  ) async {
    phone(tester);
    await pumpHome(tester, selected: 0);
    expect(find.byIcon(Icons.collections_bookmark_rounded), findsOneWidget);
    expect(find.byIcon(Icons.collections_bookmark_outlined), findsNothing);
    expect(find.byIcon(Icons.library_music_outlined), findsOneWidget);
    expect(find.byIcon(Icons.library_music_rounded), findsNothing);

    await pumpHome(tester, selected: 1);
    expect(find.byIcon(Icons.collections_bookmark_outlined), findsOneWidget);
    expect(find.byIcon(Icons.library_music_rounded), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
  });

  Color tileColor(WidgetTester tester, String label) {
    final box = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byTooltip(label),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    return (box.decoration as ShapeDecoration).color!;
  }

  Color iconColor(WidgetTester tester, String label) => tester
      .widget<Icon>(
        find.descendant(of: find.byTooltip(label), matching: find.byType(Icon)),
      )
      .color!;

  testWidgets(
    'couleurs : onglet ouvert violet, « + » jaune, l\'autre onglet blanc',
    (tester) async {
      phone(tester);
      await pumpHome(tester, selected: 0);
      expect(tileColor(tester, 'Stickers'), StikioColors.violet);
      expect(iconColor(tester, 'Stickers'), StikioColors.white);
      expect(tileColor(tester, 'Créer un sticker'), StikioColors.soleil);
      expect(iconColor(tester, 'Créer un sticker'), StikioColors.encre);
      expect(tileColor(tester, 'Sons'), StikioColors.white);
      expect(iconColor(tester, 'Sons'), StikioColors.encre);

      // Passage animé sur Sons : le violet suit l'onglet, le « + » reste jaune.
      await pumpHome(tester, selected: 1);
      await tester.pumpAndSettle();
      expect(tileColor(tester, 'Sons'), StikioColors.violet);
      expect(iconColor(tester, 'Sons'), StikioColors.white);
      expect(tileColor(tester, 'Stickers'), StikioColors.white);
      expect(iconColor(tester, 'Stickers'), StikioColors.encre);
      expect(tileColor(tester, 'Créer un sticker'), StikioColors.soleil);
    },
  );

  testWidgets('toucher : les onglets changent, « + » lance la création', (
    tester,
  ) async {
    phone(tester);
    final picked = <int>[];
    var created = 0;
    await pumpHome(tester, onSelect: picked.add, onCreate: () => created++);

    await tester.tap(find.byTooltip('Sons'));
    await tester.tap(find.byTooltip('Stickers'));
    await tester.tap(find.byTooltip('Créer un sticker'));
    await tester.pumpAndSettle();

    expect(picked, [1, 0]);
    expect(created, 1);
  });

  testWidgets(
    'lecteur d\'écran : un bouton nommé par tuile, onglet ouvert signalé',
    (tester) async {
      phone(tester);
      final semantics = tester.ensureSemantics();
      await pumpHome(tester, selected: 1);

      expect(
        tester.getSemantics(find.byTooltip('Sons')),
        isSemantics(
          label: 'Sons',
          isButton: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.byTooltip('Stickers')),
        isSemantics(label: 'Stickers', isButton: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.byTooltip('Créer un sticker')),
        isSemantics(
          label: 'Créer un sticker',
          isButton: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    },
  );
}
