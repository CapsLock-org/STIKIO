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
      expect(addTargetsFor([_biz], const PackWhatsAppStatus({_biz: false})), [_biz]);
      expect(addTargetsFor([_wa], const PackWhatsAppStatus({_wa: false})), [_wa]);
    });

    test('les deux installés, pack nulle part : les deux à proposer, WhatsApp en premier', () {
      expect(
        addTargetsFor([_biz, _wa], const PackWhatsAppStatus({_biz: false, _wa: false})),
        [_wa, _biz],
      );
    });

    test('pack déjà dans Business : il ne reste que WhatsApp', () {
      expect(
        addTargetsFor([_wa, _biz], const PackWhatsAppStatus({_wa: false, _biz: true})),
        [_wa],
      );
    });

    test('pack déjà partout : rien à ajouter', () {
      expect(addTargetsFor([_wa, _biz], const PackWhatsAppStatus({_wa: true, _biz: true})), isEmpty);
    });

    test('état inconnu : toutes les applis installées', () {
      expect(addTargetsFor([_biz, _wa], PackWhatsAppStatus.empty), [_wa, _biz]);
    });
  });

  group('pickAddTargets', () {
    Future<List<WhatsAppTarget>?> choose(WidgetTester tester, String? tap) async {
      List<WhatsAppTarget>? result;
      var closed = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildStikioTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    result = await pickAddTargets(context, const [_wa, _biz], preferred: _biz);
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
}
