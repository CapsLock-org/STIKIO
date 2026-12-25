import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/l10n/app_localizations.dart';
import 'package:stikio/l10n/locale_controller.dart';
import 'package:stikio/widgets/language_sheet.dart';

void main() {
  test('les deux langues ont les mêmes textes', () {
    final fr = lookupAppLocalizations(const Locale('fr'));
    final en = lookupAppLocalizations(const Locale('en'));
    expect(fr.createSticker, 'Créer un sticker');
    expect(en.createSticker, 'Create a sticker');
    expect(fr.stickerCount(0), '0 sticker');
    expect(fr.stickerCount(2), '2 stickers');
    expect(en.stickerCount(1), '1 sticker');
  });

  testWidgets('le choix de langue change les textes', (tester) async {
    final ctrl = LocaleController.instance;
    addTearDown(() => ctrl.debugChoice = const Locale('fr'));
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: ctrl,
        builder: (context, _) => MaterialApp(
          locale: ctrl.effective,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  Text(context.l.noSticker),
                  TextButton(
                    onPressed: () => showLanguageSheet(context),
                    child: const Text('lang'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Aucun sticker'), findsOneWidget);
    await tester.tap(find.text('lang'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('No stickers'), findsOneWidget);
    expect(ctrl.choice, const Locale('en'));
  });
}
