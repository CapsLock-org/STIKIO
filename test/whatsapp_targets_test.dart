import 'package:stikio/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/services/whatsapp_service.dart';
import 'package:stikio/theme/stikio_theme.dart';
import 'package:stikio/widgets/whatsapp_flow.dart';

const _wa = WhatsAppTarget.consumer;
const _biz = WhatsAppTarget.business;

void main() {
  group('addTargetsFor', () {
    test('un seul WhatsApp installé : ajout direct', () {
      expect(addTargetsFor([_biz], const PackWhatsAppStatus({_biz: false})), [
        _biz,
      ]);
      expect(addTargetsFor([_wa], const PackWhatsAppStatus({_wa: false})), [
        _wa,
      ]);
    });

    test('les deux installés, pack nulle part : les deux à proposer, WhatsApp en premier', () {
      expect(
        addTargetsFor([
          _biz,
          _wa,
        ], const PackWhatsAppStatus({_biz: false, _wa: false})),
        [_wa, _biz],
      );
    });

    test('pack déjà dans Business : il ne reste que WhatsApp', () {
      expect(
        addTargetsFor([
          _wa,
          _biz,
        ], const PackWhatsAppStatus({_wa: false, _biz: true})),
        [_wa],
      );
    });

    test('pack déjà partout : rien à ajouter', () {
      expect(
        addTargetsFor([
          _wa,
          _biz,
        ], const PackWhatsAppStatus({_wa: true, _biz: true})),
        isEmpty,
      );
    });

    test('état inconnu : toutes les applis installées', () {
      expect(addTargetsFor([_biz, _wa], PackWhatsAppStatus.empty), [_wa, _biz]);
    });
  });

  group('pickAddTargets', () {
    Future<List<WhatsAppTarget>?> choose(
      WidgetTester tester,
      String? tap,
    ) async {
      List<WhatsAppTarget>? result;
      var closed = false;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: buildStikioTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    result = await pickAddTargets(context, const [
                      _wa,
                      _biz,
                    ], preferred: _biz);
                    closed = true;
                  },
                  child: const Text('ouvrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      expect(find.text('Les deux'), findsOneWidget);
      expect(find.text('WhatsApp'), findsOneWidget);
      expect(find.text('WhatsApp Business'), findsOneWidget);
      if (tap == null) {
        await tester.tapAt(const Offset(10, 10)); // hors de la fenêtre
      } else {
        await tester.tap(find.text(tap));
      }
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      return result;
    }

    testWidgets('« Les deux » : WhatsApp puis Business', (tester) async {
      expect(await choose(tester, 'Les deux'), [_wa, _biz]);
    });

    testWidgets('une seule appli', (tester) async {
      expect(await choose(tester, 'WhatsApp Business'), [_biz]);
    });

    testWidgets('fermée sans choix', (tester) async {
      expect(await choose(tester, null), isNull);
    });
  });

  group('choix en grille', () {
    Future<void> open(
      WidgetTester tester,
      Future<void> Function(BuildContext) show,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: buildStikioTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => show(context),
                  child: const Text('ouvrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
    }

    Finder tile(String label) => find
        .ancestor(of: find.text(label), matching: find.byType(Material))
        .first;

    Color border(WidgetTester tester, String label) =>
        (tester.widget<Material>(tile(label)).shape! as RoundedRectangleBorder)
            .side
            .color;

    testWidgets(
      'ajout : « Les deux » puis WhatsApp et Business côte à côte, logo au-dessus du nom',
      (tester) async {
        await open(tester, (c) => pickAddTargets(c, const [_biz, _wa]));
        final both = tester.getRect(find.text('Les deux'));
        final wa = tester.getRect(tile('WhatsApp'));
        final biz = tester.getRect(tile('WhatsApp Business'));

        expect(wa.top, closeTo(biz.top, 0.01));
        expect(wa.height, closeTo(biz.height, 0.01));
        expect(wa.width, closeTo(biz.width, 0.01));
        expect(wa.right, lessThan(biz.left));
        expect(both.bottom, lessThan(wa.top));

        // Hors Android (tests), un logo de secours tient la place du vrai.
        final waLogo = tester.getRect(
          find.byIcon(Icons.chat_bubble_outline_rounded),
        );
        final bizLogo = tester.getRect(find.byIcon(Icons.storefront_outlined));
        expect(wa.contains(waLogo.center), isTrue);
        expect(biz.contains(bizLogo.center), isTrue);
        expect(
          waLogo.bottom,
          lessThan(tester.getRect(find.text('WhatsApp')).top),
        );
        expect(
          bizLogo.bottom,
          lessThan(tester.getRect(find.text('WhatsApp Business')).top),
        );
      },
    );

    testWidgets('ajout : le dernier choix est cerclé de violet', (
      tester,
    ) async {
      await open(
        tester,
        (c) => pickAddTargets(c, const [_wa, _biz], preferred: _biz),
      );
      expect(border(tester, 'WhatsApp Business'), StikioColors.violet);
      expect(border(tester, 'WhatsApp'), StikioColors.lavande);
    });

    testWidgets(
      'choix d\'un WhatsApp : même grille, renvoie l\'appli touchée',
      (tester) async {
        WhatsAppTarget? picked;
        await open(
          tester,
          (c) async => picked = await pickWhatsAppTarget(c, const [
            _biz,
            _wa,
          ], title: 'Ouvrir…'),
        );
        expect(find.text('Ouvrir…'), findsOneWidget);
        final wa = tester.getRect(tile('WhatsApp'));
        final biz = tester.getRect(tile('WhatsApp Business'));
        expect(wa.top, closeTo(biz.top, 0.01));
        expect(wa.right, lessThan(biz.left));
        expect(
          border(tester, 'WhatsApp'),
          StikioColors.violet,
        ); // sans préférence : WhatsApp

        await tester.tap(find.text('WhatsApp Business'));
        await tester.pumpAndSettle();
        expect(picked, _biz);
      },
    );

    testWidgets(
      'lecteur d\'écran : chaque tuile est un bouton nommé qui s\'active',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await open(tester, (c) => pickAddTargets(c, const [_wa, _biz]));
        for (final label in ['WhatsApp', 'WhatsApp Business']) {
          expect(
            tester.getSemantics(find.text(label)),
            isSemantics(label: label, isButton: true, hasTapAction: true),
          );
        }
        semantics.dispose();
      },
    );
  });
}
