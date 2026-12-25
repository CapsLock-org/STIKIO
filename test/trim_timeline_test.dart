import 'package:stikio/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:stikio/theme/stikio_theme.dart';
import 'package:stikio/widgets/trim_timeline.dart';

/// Frise de 400 points de large : piste de 368 points (poignées de 16).
const double _width = 400;
const double _handle = TrimTimeline.handleWidth;
const double _track = _width - 2 * _handle;

class _State {
  _State(this.start, this.end);
  int start;
  int end;
  final edits = <TrimEdge>[];
  final finished = <TrimEdge>[];
  final seeks = <int>[];
}

Future<_State> _pump(
  WidgetTester tester, {
  int duration = 10000,
  int start = 1000,
  int end = 4000,
}) async {
  final st = _State(start, end);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('fr'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: buildStikioTheme(),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: _width,
            child: StatefulBuilder(
              builder: (context, setState) => TrimTimeline(
                durationMs: duration,
                startMs: st.start,
                endMs: st.end,
                positionMs: st.start,
                onChanged: (s, e, edge) => setState(() {
                  st.start = s;
                  st.end = e;
                }),
                onEditStart: (edge, fine) => st.edits.add(edge),
                onEditEnd: st.finished.add,
                onSeek: st.seeks.add,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return st;
}

/// Point de la frise à l'instant [ms] (au milieu de la bande de vignettes).
Offset _at(WidgetTester tester, double x) {
  final origin = tester.getTopLeft(find.byType(TrimTimeline));
  return origin +
      Offset(x, TrimTimeline.topHeight + 6 + TrimTimeline.stripHeight / 2);
}

double _x(int ms, int duration) => _handle + ms / duration * _track;

void main() {
  test('formatTrimMs : millisecondes, virgule française', () {
    expect(formatTrimMs(0), '0,000 s');
    expect(formatTrimMs(1234), '1,234 s');
    expect(formatTrimMs(5000), '5,000 s');
    expect(formatTrimMs(62345), '1:02,345');
    expect(formatTrimMs(-5), '0,000 s');
  });

  testWidgets('glisser la poignée de début la déplace', (tester) async {
    final st = await _pump(tester);
    final from = _at(tester, _x(1000, 10000) - _handle / 2);
    // 1 s = 36,8 points sur 10 s.
    await tester.dragFrom(from, const Offset(_track / 10, 0));
    await tester.pumpAndSettle();
    expect(st.start, closeTo(2000, 2));
    expect(st.end, 4000);
    expect(st.edits, [TrimEdge.start]);
    expect(st.finished, [TrimEdge.start]);
  });

  testWidgets('le début ne dépasse pas la fin moins 300 ms', (tester) async {
    final st = await _pump(tester);
    await tester.dragFrom(
      _at(tester, _x(1000, 10000) - _handle / 2),
      const Offset(300, 0),
    );
    await tester.pumpAndSettle();
    expect(st.start, 3700);
    expect(st.end, 4000);
  });

  testWidgets('à 5 s, le passage glisse avec la poignée tirée', (tester) async {
    final st = await _pump(tester);
    // Fin : de 4 s à 8 s.
    await tester.dragFrom(
      _at(tester, _x(4000, 10000) + _handle / 2),
      const Offset(4 * _track / 10, 0),
    );
    await tester.pumpAndSettle();
    expect(st.end, closeTo(8000, 2));
    expect(st.end - st.start, 5000);
    // Début : retour à 1 s, la fin suit.
    await tester.dragFrom(
      _at(tester, _x(st.start, 10000) - _handle / 2),
      const Offset(-2 * _track / 10, 0),
    );
    await tester.pumpAndSettle();
    expect(st.start, closeTo(1000, 4));
    expect(st.end - st.start, 5000);
  });

  testWidgets('glisser le passage le décale sans changer sa durée', (
    tester,
  ) async {
    final st = await _pump(tester);
    final mid = (_x(1000, 10000) + _x(4000, 10000)) / 2;
    await tester.dragFrom(_at(tester, mid), const Offset(_track / 10, 0));
    await tester.pumpAndSettle();
    expect(st.start, closeTo(2000, 2));
    expect(st.end - st.start, 3000);
    expect(st.edits, [TrimEdge.window]);
  });

  testWidgets('appui long : réglage fin, 2 ms par point, avec la règle', (
    tester,
  ) async {
    final st = await _pump(tester);
    expect(find.byKey(const ValueKey('trim-hint')), findsOneWidget);

    final gesture = await tester.startGesture(
      _at(tester, _x(4000, 10000) + _handle / 2),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('trim-fine')), findsOneWidget);
    expect(find.byKey(const ValueKey('trim-hint')), findsNothing);

    // 50 points : 100 ms en réglage fin (contre ~1,36 s en réglage rapide).
    for (var i = 0; i < 5; i++) {
      await gesture.moveBy(const Offset(10, 0));
      await tester.pump();
    }
    expect(st.end, 4100);
    expect(find.text('4,100 s'), findsWidgets);

    await gesture.moveBy(const Offset(-2.5, 0));
    await tester.pump();
    expect(st.end, 4095);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(st.start, 1000);
    expect(st.finished, [TrimEdge.end]);
    expect(find.byKey(const ValueKey('trim-hint')), findsOneWidget);
  });

  testWidgets('toucher hors du passage place la tête de lecture', (
    tester,
  ) async {
    final st = await _pump(tester);
    await tester.tapAt(_at(tester, _x(8000, 10000)));
    await tester.pumpAndSettle();
    expect(st.seeks.single, closeTo(8000, 30));
    expect(st.start, 1000);
    expect(st.end, 4000);
  });

  testWidgets('lecteur d’écran : ±100 ms sur une poignée', (tester) async {
    final semantics = tester.ensureSemantics();
    final st = await _pump(tester);
    tester.semantics.performAction(
      find.semantics.byLabel('Fin'),
      SemanticsAction.increase,
    );
    await tester.pumpAndSettle();
    expect(st.end, 4100);
    tester.semantics.performAction(
      find.semantics.byLabel('Début'),
      SemanticsAction.decrease,
    );
    await tester.pumpAndSettle();
    expect(st.start, 900);
    semantics.dispose();
  });
}
