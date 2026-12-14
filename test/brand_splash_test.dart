import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/widgets/brand_splash.dart';

void main() {
  /// Fait avancer le temps par images de 100 ms (le splash suit son ticker).
  Future<void> advance(WidgetTester tester, double seconds) async {
    for (var i = 0; i < (seconds * 10).ceil(); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Widget host(Widget child, {bool reduced = false}) => MediaQuery(
    data: MediaQueryData(
      size: const Size(411, 914),
      disableAnimations: reduced,
    ),
    child: Directionality(textDirection: TextDirection.ltr, child: child),
  );

  testWidgets("part après l'intro quand l'appli est prête", (tester) async {
    var done = 0;
    await tester.pumpWidget(
      host(BrandSplash(ready: Future.value(), onDone: () => done++)),
    );
    await advance(tester, BrandSplashPainter.introEnd - 0.2);
    expect(done, 0);
    await advance(tester, 0.2 + BrandSplashPainter.exitDuration + 0.3);
    expect(done, 1);
  });

  testWidgets("attend le chargement de l'appli, sans dépasser maxWait", (
    tester,
  ) async {
    var done = 0;
    final loading = Completer<void>();
    await tester.pumpWidget(
      host(BrandSplash(ready: loading.future, onDone: () => done++)),
    );
    await advance(
      tester,
      BrandSplashPainter.introEnd + BrandSplashPainter.exitDuration + 0.5,
    );
    expect(done, 0);
    await advance(
      tester,
      BrandSplashPainter.maxWait - BrandSplashPainter.introEnd,
    );
    expect(done, 1);
  });

  testWidgets("une image lente ne fait pas sauter l'intro", (tester) async {
    var done = 0;
    await tester.pumpWidget(
      host(BrandSplash(ready: Future.value(), onDone: () => done++)),
    );
    // Démarrage à froid : l'image suivante arrive 3 s plus tard, écran natif devant.
    await tester.pump(const Duration(seconds: 3));
    await advance(tester, BrandSplashPainter.introEnd - 0.4);
    expect(done, 0);
    await advance(tester, 0.4 + BrandSplashPainter.exitDuration + 0.3);
    expect(done, 1);
  });

  testWidgets('un toucher lance tout de suite le décollage', (tester) async {
    var done = 0;
    await tester.pumpWidget(
      host(BrandSplash(ready: Future.value(), onDone: () => done++)),
    );
    await advance(tester, 0.5);
    await tester.tap(find.byType(BrandSplash));
    await advance(tester, BrandSplashPainter.exitDuration + 0.2);
    expect(done, 1);
  });

  testWidgets('sans animation : court fondu', (tester) async {
    var done = 0;
    await tester.pumpWidget(
      host(
        BrandSplash(ready: Future.value(), onDone: () => done++),
        reduced: true,
      ),
    );
    await advance(
      tester,
      BrandSplashPainter.reducedHold + BrandSplashPainter.reducedExit + 0.3,
    );
    expect(done, 1);
  });
}
