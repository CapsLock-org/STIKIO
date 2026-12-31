import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:stikio/l10n/app_localizations.dart';
import 'package:stikio/services/ios_whatsapp.dart';
import 'package:stikio/services/sound_library.dart';
import 'package:stikio/services/sound_waveform.dart';
import 'package:stikio/theme/stikio_theme.dart';
import 'package:stikio/widgets/audio_trimmer.dart';
import 'package:stikio/widgets/sound_browser.dart';
import 'package:stikio/widgets/sound_loading.dart';

const double _h = AudioTrimmer.handleWidth;
const double _width = 400;
const double _track = _width - 2 * _h;

class _Trim {
  _Trim(this.start, this.dur);
  int start;
  int dur;
  int ends = 0;
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('fr'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  theme: buildStikioTheme(),
  home: Scaffold(body: child),
);

/// Découpe de 400 points de large, dans un panneau qui défile comme au studio.
Future<_Trim> _pump(
  WidgetTester tester, {
  required int total,
  required int start,
  required int dur,
}) async {
  final t = _Trim(start, dur);
  final peaks = List.filled(total ~/ 50, 0.5);
  await tester.pumpWidget(
    _app(
      Center(
        child: SizedBox(
          width: _width,
          height: 120,
          child: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) => Column(
                children: [
                  AudioTrimmer(
                    peaks: peaks,
                    totalMs: total,
                    startMs: t.start,
                    durationMs: t.dur,
                    onChanged: (s, d) => setState(() {
                      t.start = s;
                      t.dur = d;
                    }),
                    onChangeEnd: (_, _) => t.ends++,
                  ),
                  const SizedBox(height: 300),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return t;
}

/// Point à [x] de la gauche, au milieu de la forme d'onde.
Offset _at(WidgetTester tester, double x) =>
    tester.getTopLeft(find.byType(AudioTrimmer)) + Offset(x, 38);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  group('AudioTrimmer, son court (20 s)', () {
    double x(num ms) => _h + ms / 20000 * _track;
    double px(num ms) => ms / 20000 * _track;

    testWidgets('le passage suit le doigt, au point près', (tester) async {
      final t = await _pump(tester, total: 20000, start: 0, dur: 5000);
      final g = await tester.startGesture(_at(tester, x(2500)));
      for (final ms in [1000, 4000, 9000]) {
        await g.moveTo(_at(tester, x(2500 + ms)));
        await tester.pump();
        expect(t.start, closeTo(ms, 30));
        expect(t.dur, 5000);
      }
      await g.up();
      expect(t.ends, 1);
    });

    testWidgets('au maximum, tirer un bord fait glisser le passage', (
      tester,
    ) async {
      final t = await _pump(tester, total: 20000, start: 2000, dur: 5000);
      // Fin de 7 s à 18 s : 10 s au plus, le début suit.
      final right = await tester.startGesture(_at(tester, x(7000) + _h / 2));
      await right.moveBy(Offset(px(4000), 0));
      expect([t.start, t.dur], [2000, closeTo(9000, 30)]);
      await right.moveBy(Offset(px(7000), 0));
      expect(t.dur, 10000);
      expect(t.start, closeTo(8000, 30));
      await right.up();
      await tester.pump();
      // Début ramené vers la gauche : la fin suit.
      await tester.dragFrom(
        _at(tester, x(t.start) - _h / 2),
        Offset(-px(6000), 0),
      );
      expect(t.dur, 10000);
      expect(t.start, closeTo(2000, 60));
    });

    testWidgets('jamais moins de 0,5 s ni hors du son', (tester) async {
      final t = await _pump(tester, total: 20000, start: 2000, dur: 3000);
      await tester.dragFrom(
        _at(tester, x(2000) - _h / 2),
        const Offset(300, 0),
      );
      expect([t.start, t.dur], [4500, 500]);
      await tester.pump();
      await tester.dragFrom(_at(tester, x(4750)), const Offset(900, 0));
      expect([t.start, t.dur], [19500, 500]);
    });

    testWidgets('un geste en biais n’est pas pris par le panneau', (
      tester,
    ) async {
      final t = await _pump(tester, total: 20000, start: 0, dur: 5000);
      final top = tester.getTopLeft(find.byType(AudioTrimmer)).dy;
      final g = await tester.startGesture(_at(tester, x(2500)));
      await g.moveBy(const Offset(4, -30));
      await g.moveBy(Offset(px(5000), -20));
      await g.up();
      await tester.pump();
      expect(tester.getTopLeft(find.byType(AudioTrimmer)).dy, top);
      expect(t.start, greaterThan(4500));
    });

    testWidgets('toucher à côté : le passage y vient', (tester) async {
      final t = await _pump(tester, total: 20000, start: 0, dur: 4000);
      await tester.tapAt(_at(tester, x(12000)));
      expect(t.start, closeTo(10000, 30));
      expect(t.dur, 4000);
    });
  });

  group('AudioTrimmer, chanson (3 min)', () {
    const total = 180000;
    // 20 s visibles.
    double px(num ms) => ms / 20000 * _track;

    testWidgets('un passage de 5 s reste facile à tenir', (tester) async {
      final t = await _pump(tester, total: total, start: 0, dur: 5000);
      await tester.dragFrom(_at(tester, _h + px(2500)), Offset(px(8000), 0));
      expect(t.start, closeTo(8000, 40));
      expect(t.dur, 5000);
    });

    testWidgets('glisser à côté fait défiler le son sous le passage', (
      tester,
    ) async {
      final t = await _pump(tester, total: total, start: 0, dur: 5000);
      final g = await tester.startGesture(_at(tester, _h + px(15000)));
      await g.moveBy(Offset(-px(10000), 0));
      expect(t.start, closeTo(10000, 40));
      expect(t.dur, 5000);
      await g.up();
    });

    testWidgets('contre le bord, le son défile jusqu’au bout', (tester) async {
      final t = await _pump(tester, total: total, start: 0, dur: 5000);
      final g = await tester.startGesture(_at(tester, _h + px(2500)));
      await g.moveTo(_at(tester, _width - 4));
      await tester.pump();
      final before = t.start;
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 500));
      expect(t.start, greaterThan(before + 2000));
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(t.start, total - 5000);
      await g.up();
      await tester.pumpAndSettle(); // plus rien ne bouge
      expect(t.start, total - 5000);
    });

    testWidgets('contre le bord, le passage reste visible et sous contrôle', (
      tester,
    ) async {
      final t = await _pump(tester, total: total, start: 0, dur: 5000);
      final g = await tester.startGesture(_at(tester, _h + px(1000)));
      // Le passage touche le bord (15 s) bien avant le doigt (16 s) : poussé à
      // peine, il ne va pas plus loin et le son avance doucement.
      await g.moveTo(_at(tester, _h + px(16500)));
      await tester.pump();
      expect(t.start, 15000);
      await tester.pump(const Duration(milliseconds: 500));
      expect(t.start, inExclusiveRange(15000, 16500));
      // Poussé plus loin : il va plus vite.
      await g.moveTo(_at(tester, _h + px(19500)));
      final before = t.start;
      await tester.pump(const Duration(milliseconds: 500));
      expect(t.start, greaterThan(before + 2000));
      // Doigt ramené : le défilement s'arrête et le passage suit de nouveau.
      await g.moveTo(_at(tester, _h + px(11000)));
      await tester.pump();
      final back = t.start;
      await tester.pump(const Duration(milliseconds: 500));
      expect(t.start, back);
      await g.moveTo(_at(tester, _h + px(9000)));
      expect(t.start, closeTo(back - 2000, 30));
      await g.up();
      await tester.pumpAndSettle();
      expect(t.start, closeTo(back - 2000, 30));
    });

    testWidgets('la barre du bas saute plus loin', (tester) async {
      final t = await _pump(tester, total: total, start: 0, dur: 5000);
      await tester.tapAt(
        tester.getTopLeft(find.byType(AudioTrimmer)) +
            const Offset(_h + _track / 2, 76 + 6 + 9),
      );
      expect(t.start, closeTo(87500, 300));
    });
  });

  group('SoundWaveform', () {
    const channel = MethodChannel('com.sonsticker/whatsapp');
    late List<Map<Object?, Object?>> calls;

    /// Son de [real] ms annoncé à [announced] ms.
    void phone({required int announced, required int real}) {
      calls = [];
      messenger.setMockMethodCallHandler(channel, (call) async {
        final a = call.arguments as Map<Object?, Object?>;
        calls.add(a);
        if (a['probe'] == true) return {'durationMs': announced};
        final n = a['buckets']! as int;
        final from = (a['startMs'] as int?) ?? 0;
        final want = (a['durationMs'] as int?) ?? real;
        final got = (real - from).clamp(0, want);
        return {'durationMs': got, 'peaks': List.filled(n, got > 0 ? 0.25 : 0)};
      });
    }

    setUp(() => IosWhatsApp.debugSupported = true);
    tearDown(() {
      IosWhatsApp.debugSupported = null;
      messenger.setMockMethodCallHandler(channel, null);
    });

    test('son court : un seul décodage, gardé en mémoire', () async {
      phone(announced: 3000, real: 2950);
      final w = (await SoundWaveform.open('court.m4a'))!;
      expect([w.durationMs, w.complete, calls.length], [2950, true, 2]);
      expect(await SoundWaveform.open('court.m4a'), same(w));
      expect(calls, hasLength(2));
    });

    test('chanson : prête après le premier morceau, puis complétée', () async {
      phone(announced: 180000, real: 180000);
      final w = (await SoundWaveform.open('chanson.mp3'))!;
      expect(w.durationMs, 180000);
      expect(w.peaks.first, 1); // mise à l'échelle
      expect(w.peaks.last, -1); // pas encore lu
      w.focus(100000);
      await pumpEventQueue();
      expect(w.complete, isTrue);
      final order = [
        for (final c in calls.skip(1)) (c['startMs']! as int) ~/ 12000,
      ];
      expect(order.toSet(), {for (var i = 0; i < 15; i++) i});
      expect(order, hasLength(15));
      expect(order.indexOf(8), lessThan(order.indexOf(3)));
    });

    test('durée annoncée trop longue : corrigée', () async {
      phone(announced: 200000, real: 150000);
      final w = (await SoundWaveform.open('vbr.mp3'))!;
      await pumpEventQueue();
      expect(w.durationMs, closeTo(150000, 50));
      expect(w.complete, isTrue);
      expect(w.peaks.every((v) => v == 1), isTrue);
    });

    test('illisible : null', () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => throw PlatformException(code: 'AUDIO_ANALYZE_ERROR'),
      );
      expect(await SoundWaveform.open('casse.mp3'), isNull);
    });
  });

  group('importer un son', () {
    late Directory tmp;
    late SoundLibrary library;
    late _Picker picker;
    PickedSound? used;

    /// Vidéo choisie dans la galerie (null : annulé) et ce que l'iPhone en tire.
    String? video;
    Completer<void>? copy; // copie de la vidéo, tenue par le test
    late bool hasSound;
    late bool readableSound;

    setUp(() {
      video = null;
      copy = null;
      hasSound = readableSound = true;
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tmp.path,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/image_picker'),
        (call) async {
          await copy?.future;
          return call.method == 'pickVideo' ? video : null;
        },
      );
      tmp = Directory.systemTemp.createTempSync('stikio_import');
      library = SoundLibrary()
        ..dir = (Directory('${tmp.path}/sounds')..createSync());
      FilePickerPlatform.instance = picker = _Picker();
      used = null;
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
      IosWhatsApp.debugSupported = true;
    });
    tearDown(() {
      IosWhatsApp.debugSupported = null;
      tmp.deleteSync(recursive: true);
    });

    /// Laisse passer les vraies lectures de fichiers, jusqu'à voir [wanted].
    Future<void> settle(WidgetTester tester, [Finder? wanted]) async {
      for (var i = 0; i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pump(const Duration(milliseconds: 100));
        if (i >= 5 && (wanted == null || wanted.evaluate().isNotEmpty)) return;
      }
    }

    Future<void> open(
      WidgetTester tester, {
      bool readable = true,
      String from = 'Son',
    }) async {
      messenger.setMockMethodCallHandler(
        const MethodChannel('com.sonsticker/whatsapp'),
        (call) async {
          final a = call.arguments as Map<Object?, Object?>;
          if (call.method == 'iosExtractAudio') {
            if (!hasSound || !readableSound) {
              throw PlatformException(code: 'IOS_SOUND_ERROR');
            }
            expect(a['path'], video);
            File(a['output']! as String).writeAsBytesSync([4, 5]);
            return true;
          }
          if (!readable || (a['path'] == video && !hasSound)) {
            throw PlatformException(code: 'AUDIO_ANALYZE_ERROR');
          }
          return {'durationMs': 8000, 'peaks': List.filled(160, 0.5)};
        },
      );
      // Canaux natifs absents des tests : seules erreurs ignorées.
      final previous = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.exception is! MissingPluginException) previous?.call(d);
      };
      addTearDown(() => FlutterError.onError = previous);
      await tester.pumpWidget(
        _app(
          SoundBrowser(library: library, manage: true, onUse: (p) => used = p),
        ),
      );
      await tester.tap(find.text('Importer'));
      await settle(tester, find.text(from));
      await tester.tap(find.text(from));
      await settle(tester);
    }

    /// Copie faite par la galerie, à usage unique.
    File clip(String name) =>
        File([tmp.path, 'copie', name].join(Platform.pathSeparator))
          ..createSync(recursive: true)
          ..writeAsBytesSync([1, 2, 3]);

    /// Sons extraits, encore dans le dossier temporaire.
    Iterable<String> leftovers() => tmp
        .listSync()
        .map((f) => f.path)
        .where((p) => p.contains('vid_audio_'));

    String source() =>
        (File('${tmp.path}/Mon rire.mp3')..writeAsBytesSync([1, 2, 3])).path;

    testWidgets('chargement, puis écran du son, puis utiliser', (tester) async {
      await open(tester);
      expect(find.byType(SoundLoading), findsNothing); // sélecteur ouvert
      picker.copying();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Import du son…'), findsOneWidget);
      expect(find.byType(SoundLoading), findsOneWidget);

      picker.done(source());
      await settle(tester, find.text('Son importé'));
      expect(find.text('Son importé'), findsOneWidget);
      expect(find.textContaining('Mon rire'), findsWidgets);
      expect(library.sounds.single.name, 'Mon rire');

      // Tirer la fin de 5 s à 8 s : tout le son.
      final box = tester.getRect(find.byType(AudioTrimmer));
      await tester.dragFrom(
        Offset(
          box.left + _h * 1.5 + 5 / 8 * (box.width - 2 * _h),
          box.top + 30,
        ),
        const Offset(400, 0),
      );
      await tester.pump();
      await tester.tap(find.text('Utiliser').last);
      await settle(tester);
      expect(used!.savedId, library.sounds.single.id);
      expect([used!.startMs, used!.durationMs], [0, 8000]);
    });

    testWidgets('plus tard : gardé et choisi dans Mes sons', (tester) async {
      await open(tester);
      picker.done(source());
      await settle(tester, find.text('Plus tard'));
      await tester.tap(find.text('Plus tard'));
      await settle(tester);
      expect(used, isNull);
      expect(library.sounds, hasLength(1));
      expect(find.text('Mon rire'), findsNWidgets(2)); // ligne + barre
      // On y revient avec « Couper ».
      await tester.tap(find.byIcon(Icons.content_cut_rounded));
      await settle(tester, find.byType(AudioTrimmer));
      expect(find.byType(AudioTrimmer), findsOneWidget);
      expect(find.text('Son importé'), findsNothing);
    });

    testWidgets('rien choisi, ou annulé pendant la copie : rien n’est ajouté', (
      tester,
    ) async {
      await open(tester);
      picker.done(null);
      await settle(tester);
      expect(find.byType(BottomSheet), findsNothing);

      await tester.tap(find.text('Importer'));
      await settle(tester, find.text('Son'));
      await tester.tap(find.text('Son'));
      await settle(tester);
      picker.copying();
      await settle(tester, find.text('Annuler'));
      await tester.tap(find.text('Annuler'));
      await settle(tester);
      picker.done(source());
      await settle(tester);
      expect(find.byType(BottomSheet), findsNothing);
      expect(library.sounds, isEmpty);
      expect(find.text('Importer'), findsOneWidget);
    });

    testWidgets('fichier illisible : message, rien n’est gardé', (
      tester,
    ) async {
      await open(tester, readable: false);
      picker.done(source());
      await settle(tester, find.textContaining('illisible'));
      expect(
        find.text('Ce son est illisible sur cet appareil.'),
        findsOneWidget,
      );
      expect(library.sounds, isEmpty);
    });

    testWidgets('vidéo : seul le son est gardé, comme un son ordinaire', (
      tester,
    ) async {
      final file = clip('VID_20261231_101500.mp4');
      video = file.path;
      await open(tester, from: 'Vidéo');
      await settle(tester, find.text('Son importé'));
      final s = library.sounds.single;
      expect([s.kind, s.name, s.durationMs], [SoundKind.file, 'Son 1', 8000]);
      expect(library.fileOf(s).path, endsWith('.m4a'));
      expect(library.fileOf(s).readAsBytesSync(), [4, 5]);
      expect(file.existsSync(), isFalse); // la vidéo n'est pas gardée

      await tester.tap(find.text('Utiliser').last);
      await settle(tester);
      expect([used!.savedId, used!.kind], [s.id, SoundKind.file]);
      expect(leftovers(), isEmpty);
      expect(find.textContaining('Vidéo'), findsNothing);
      expect(find.byIcon(Icons.movie_rounded), findsNothing);
    });

    testWidgets('grosse vidéo : import visible dès la galerie refermée', (
      tester,
    ) async {
      copy = Completer();
      video = clip('Longue.mp4').path;
      await open(tester, from: 'Vidéo');
      for (final s in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Import du son…'), findsNothing); // peut-être annulé
      await settle(tester, find.text('Import du son…'));
      expect(find.text('Import du son…'), findsOneWidget);
      copy!.complete();
      await settle(tester, find.text('Son importé'));
      expect(library.sounds.single.name, 'Son 1');
    });

    testWidgets('vidéo muette : on le dit, rien n’est gardé', (tester) async {
      final file = clip('muette.mp4');
      video = file.path;
      hasSound = false;
      await open(tester, from: 'Vidéo');
      await settle(tester, find.text('Cette vidéo n’a pas de son.'));
      expect(find.text('Cette vidéo n’a pas de son.'), findsOneWidget);
      expect(library.sounds, isEmpty);
      expect(file.existsSync(), isFalse);
    });

    testWidgets('son impossible à extraire (WebM) : le fichier sert de son', (
      tester,
    ) async {
      final file = clip('a.webm');
      video = file.path;
      readableSound = false;
      await open(tester, from: 'Vidéo');
      await settle(tester, find.text('Son importé'));
      final s = library.sounds.single;
      expect([s.kind, s.name], [SoundKind.file, 'Son 1']);
      expect(library.fileOf(s).readAsBytesSync(), [1, 2, 3]);
      await tester.tap(find.text('Plus tard'));
      await settle(tester);
      expect(file.existsSync(), isFalse); // copie du sélecteur
      expect(library.fileOf(s).existsSync(), isTrue);
    });

    testWidgets('galerie annulée, ou choix refermé : rien ne s’affiche', (
      tester,
    ) async {
      await open(tester, from: 'Vidéo');
      expect(find.byType(BottomSheet), findsNothing);
      expect(library.sounds, isEmpty);

      await tester.tap(find.text('Importer'));
      await settle(tester, find.text('Vidéo'));
      await tester.tapAt(const Offset(20, 20)); // à côté de la feuille
      await settle(tester);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Importer'), findsOneWidget); // bouton de nouveau libre
    });
  });
}

/// Sélecteur de fichiers piloté par le test.
class _Picker extends FilePickerPlatform {
  late Completer<PlatformFile?> _file;
  void Function(FilePickerStatus)? _status;

  void copying() => _status!(FilePickerStatus.picking);
  void done(String? path) =>
      _file.complete(path == null ? null : _PickedFile(path));

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) {
    _status = onFileLoading;
    return (_file = Completer()).future;
  }
}

final class _PickedFile extends PlatformFile {
  _PickedFile(this._path);
  final String _path;

  @override
  String? get path => _path;
  @override
  Uri get uri => Uri.file(_path);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
