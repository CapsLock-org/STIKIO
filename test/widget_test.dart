import 'package:stikio/l10n/app_localizations.dart';

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:stikio/models/sticker_draft.dart';
import 'package:stikio/services/sticker_renderer.dart';
import 'package:stikio/services/webp_animator.dart';
import 'package:stikio/theme/stikio_theme.dart';
import 'package:stikio/widgets/stikio_widgets.dart';

void main() {
  testWidgets('StikioLogo and StickerButton render with charter tokens', (
    WidgetTester tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fr'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: buildStikioTheme(),
        home: Scaffold(
          body: Column(
            children: [
              const StikioLogo(showByline: true),
              StickerButton(
                label: 'Ajouter à WhatsApp',
                onPressed: () => tapped = true,
              ),
              const StickerButton(label: 'Désactivé', onPressed: null),
            ],
          ),
        ),
      ),
    );

    expect(find.text('BY CAPSLOCK'), findsOneWidget);
    expect(find.text('Ajouter à WhatsApp'), findsOneWidget);
    expect(find.text('Désactivé'), findsOneWidget);

    await tester.tap(find.text('Ajouter à WhatsApp'));
    await tester.pumpAndSettle();
    expect(tapped, isTrue);
  });

  test('StickerPainter builds valid shape paths for all shapes', () {
    for (final shape in StickerShape.values) {
      final path = StickerPainter.buildShapePath(shape, 512);
      expect(path.getBounds().isEmpty, isFalse);
    }
  });

  test('WebpAnimator muxes frames into a valid animated WebP container', () {
    // Minimal fake single-frame WebP containing a VP8L chunk
    final fakeFrame = Uint8List.fromList([
      ...'RIFF'.codeUnits,
      16,
      0,
      0,
      0,
      ...'WEBP'.codeUnits,
      ...'VP8L'.codeUnits,
      4,
      0,
      0,
      0,
      0x2F,
      0x00,
      0x00,
      0x00,
    ]);
    expect(WebpAnimator.isAnimatedWebp(fakeFrame), isFalse);

    final animated = WebpAnimator.muxFrames([
      fakeFrame,
      fakeFrame,
    ], frameDurationMs: 100);
    expect(String.fromCharCodes(animated.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(animated.sublist(8, 12)), 'WEBP');
    expect(WebpAnimator.isAnimatedWebp(animated), isTrue);
  });
}
