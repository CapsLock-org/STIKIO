import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/l10n/app_localizations.dart';
import 'package:stikio/l10n/locale_controller.dart';
import 'package:stikio/models/sticker_models.dart';
import 'package:stikio/screens/editor_screen.dart';
import 'package:stikio/screens/packs_screen.dart';
import 'package:stikio/screens/pack_screen.dart';
import 'package:stikio/screens/wa_stickers_screen.dart';
import 'package:stikio/services/pack_store.dart';
import 'package:stikio/services/sound_library.dart';
import 'package:stikio/services/wa_stickers.dart';
import 'package:stikio/services/webp_animator.dart';
import 'package:stikio/services/whatsapp_service.dart';
import 'package:stikio/theme/stikio_theme.dart';
import 'package:stikio/widgets/create_flow.dart';
import 'package:stikio/widgets/stikio_widgets.dart';

/// Vrais WebP 512×512 d'une couleur unie (sans perte), sans encodeur natif :
/// un en-tête VP8L dont chaque code n'a qu'un symbole.
Uint8List solidWebp(int r, int g, int b, {int side = 512}) {
  final bits = <int>[];
  void put(int value, int n) {
    for (var i = 0; i < n; i++) {
      bits.add((value >> i) & 1);
    }
  }

  put(side - 1, 14);
  put(side - 1, 14);
  put(1, 1); // alpha
  put(0, 3); // version
  put(0, 1); // pas de transformation
  put(0, 1); // pas de cache de couleurs
  put(0, 1); // un seul groupe de codes
  void symbol(int s) {
    put(1, 1); // code simple
    put(0, 1); // un symbole
    put(1, 1); // sur 8 bits
    put(s, 8);
  }

  symbol(g);
  symbol(r);
  symbol(b);
  symbol(255);
  symbol(0); // distance
  final data = BytesBuilder()..addByte(0x2F);
  for (var i = 0; i < bits.length; i += 8) {
    var v = 0;
    for (var k = 0; k < 8 && i + k < bits.length; k++) {
      v |= bits[i + k] << k;
    }
    data.addByte(v);
  }
  return riff([('VP8L', data.toBytes())]);
}

Uint8List le32(int v) =>
    Uint8List(4)..buffer.asByteData().setUint32(0, v, Endian.little);

Uint8List riff(List<(String, List<int>)> chunks) {
  final body = BytesBuilder();
  for (final (tag, data) in chunks) {
    body
      ..add(tag.codeUnits)
      ..add(le32(data.length))
      ..add(data);
    if (data.length.isOdd) body.addByte(0);
  }
  final b = body.toBytes();
  return (BytesBuilder()
        ..add('RIFF'.codeUnits)
        ..add(le32(b.length + 4))
        ..add('WEBP'.codeUnits)
        ..add(b))
      .toBytes();
}

/// [webp] tel que WhatsApp le range : VP8X + image + EXIF avec le JSON du pack.
Uint8List withWhatsAppExif(Uint8List webp, Map<String, Object?> json) {
  final vp8x = Uint8List(10)
    ..[0] =
        0x18 // alpha + EXIF
    ..[4] = 0xFF
    ..[5] = 0x01
    ..[7] = 0xFF
    ..[8] = 0x01;
  final text = utf8.encode(jsonEncode(json));
  final exif = [
    ...[0x49, 0x49, 0x2A, 0, 8, 0, 0, 0, 1, 0, 0x41, 0x57, 7, 0],
    ...le32(text.length),
    ...[0x16, 0, 0, 0],
    ...text,
  ];
  final size = ByteData.sublistView(webp, 16, 20).getUint32(0, Endian.little);
  return riff([
    ('VP8X', vp8x),
    ('VP8L', webp.sublist(20, 20 + size)),
    ('EXIF', exif),
  ]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const wa = MethodChannel('com.capslockdev.stikio/wa_stickers');
  const app = MethodChannel('com.sonsticker/whatsapp');

  final red = solidWebp(200, 30, 40);
  final blue = solidWebp(20, 60, 220);
  final moving = WebpAnimator.muxFrames([red, blue], frameDurationMs: 200);

  group('préparation d’un sticker', () {
    test('le WebP de test se décode à la bonne couleur', () async {
      final codec = await ui.instantiateImageCodec(red);
      final image = (await codec.getNextFrame()).image;
      final px = (await image.toByteData())!.buffer.asUint8List();
      expect([image.width, image.height], [512, 512]);
      expect(px.sublist(0, 4), [200, 30, 40, 255]);
    });

    test('déjà conforme : mêmes pixels, sans le pack d’origine', () async {
      final source = withWhatsAppExif(red, {
        'sticker-pack-id': 'autre.appli.123',
        'sticker-pack-name': 'Pack de quelqu’un',
        'emojis': ['😂', '🔥'],
      });
      final r = await WaStickerImport.prepare(source);
      expect(r.animated, isFalse);
      expect(r.emojis, ['😂', '🔥']);
      final text = latin1.decode(r.webp);
      expect(text, isNot(contains('sticker-pack')));
      expect(text, isNot(contains('EXIF')));
      expect(r.webp[20] & 0x0C, 0, reason: 'drapeaux EXIF et XMP retirés');
      final info = WebpInfo.parse(r.webp);
      expect([info.valid, info.width, info.height], [true, 512, 512]);
      final size = ByteData.sublistView(r.webp).getUint32(4, Endian.little);
      expect(size + 8, r.webp.length);
      // L'image elle-même n'a pas bougé d'un octet.
      expect(text, contains(latin1.decode(red.sublist(12))));
    });

    test('animé conforme : gardé animé, octet pour octet', () async {
      final r = await WaStickerImport.prepare(moving);
      expect(r.animated, isTrue);
      expect(r.webp, moving);
      expect(r.emojis, isEmpty);
    });

    test('ce qui n’est pas une image est refusé', () async {
      expect(
        WaStickerImport.prepare(Uint8List.fromList(List.filled(64, 7))),
        throwsA(anything),
      );
      // En-tête juste, image coupée : WhatsApp refuserait tout le pack.
      final cut = riff([
        ('VP8L', [0x2F, 0xFF, 0xC1, 0x7F, 0x10]),
        ('VP8L', List.filled(16, 0)),
      ]);
      expect(WaStickerImport.prepare(cut), throwsA(anything));
    });

    test('emojis : EXIF d’une photo ou absent, rien ne casse', () {
      expect(WebpAnimator.emojisOf(red), isEmpty);
      expect(
        WebpAnimator.emojisOf(
          riff([
            ('VP8X', Uint8List(10)),
            ('EXIF', [1, 2, 3, 200]),
          ]),
        ),
        isEmpty,
      );
      expect(WebpAnimator.emojisOf(Uint8List(3)), isEmpty);
    });

    test('le son : seule son empreinte est dans le fichier', () async {
      final loud = withWhatsAppExif(red, const {'sound-sha256': 'qO5alRg='});
      expect((await WaStickerImport.prepare(loud)).hadSound, isTrue);
      final mute = withWhatsAppExif(red, const {'sticker-pack-name': 'A'});
      expect((await WaStickerImport.prepare(mute)).hadSound, isFalse);
      expect((await WaStickerImport.prepare(red)).hadSound, isFalse);
    });

    test('un fichier mal formé est rendu tel quel', () {
      final bad = Uint8List.fromList([
        ...riff([('VP8X', Uint8List(10)), ('VP8L', List.filled(20, 1))]),
      ])..[34] = 0xFF; // taille impossible
      expect(WebpAnimator.stripMetadata(bad), same(bad));
      expect(WebpAnimator.stripMetadata(red), same(red));
    });
  });

  group('import dans les packs', () {
    late Directory tmp;
    late PackStore store;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('stikio_wa_');
      store = PackStore()..root = tmp;
    });
    tearDown(() {
      try {
        tmp.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows garde parfois un fichier ouvert.
      }
    });

    List<WaSticker> some(int n) => [
      for (var i = 0; i < n; i++) WaSticker(id: 'id$i', name: 'f$i.webp'),
    ];

    test('plus de 30 : un deuxième pack prend la suite', () async {
      final pack = await store.createPack(name: 'WhatsApp');
      final seen = <int>[];
      final r = await WaStickerImport.run(
        store: store,
        pack: pack,
        stickers: some(35),
        read: (_) async => red,
        overflow: true,
        onProgress: seen.add,
      );
      expect([r.added, r.failed], [35, 0]);
      expect(r.packs.map((p) => p.name), ['WhatsApp', 'WhatsApp 2']);
      expect(r.packs.map((p) => p.stickers.length), [30, 5]);
      expect(seen.last, 35);
      expect(store.importedOrigins, hasLength(35));

      // Relu depuis le disque : tout y est, avec l'icône de chaque pack.
      final json = jsonDecode(
        File('${tmp.path}/contents.json').readAsStringSync(),
      ) as Map;
      final again = [
        for (final p in json['packs'] as List)
          StickerPack.fromJson(Map<String, dynamic>.from(p as Map)),
      ];
      expect(again.expand((p) => p.stickers).map((s) => s.origin).toSet(), {
        for (final s in some(35)) s.name,
      });
      for (final p in again) {
        expect(store.trayFileOf(p).existsSync(), isTrue);
        for (final s in p.stickers) {
          expect(store.fileOf(p, s).existsSync(), isTrue);
        }
      }
    });

    test('sans débordement, le pack plein arrête l’ajout', () async {
      final pack = await store.createPack(name: 'A');
      final r = await WaStickerImport.run(
        store: store,
        pack: pack,
        stickers: some(33),
        read: (_) async => red,
      );
      expect(r.added, 30);
      expect(store.packs, hasLength(1));
    });

    test('un sticker illisible n’arrête pas les autres', () async {
      final pack = await store.createPack(name: 'A');
      final r = await WaStickerImport.run(
        store: store,
        pack: pack,
        stickers: some(3),
        read: (s) async => s.id == 'id1' ? Uint8List(40) : red,
      );
      expect([r.added, r.failed], [2, 1]);
      expect(pack.stickers.map((s) => s.origin), ['f0.webp', 'f2.webp']);
    });

    test('annulé : ce qui est fait reste enregistré', () async {
      final pack = await store.createPack(name: 'A');
      var done = 0;
      final r = await WaStickerImport.run(
        store: store,
        pack: pack,
        stickers: some(10),
        read: (_) async => red,
        onProgress: (d) => done = d,
        cancelled: () => done == 4,
      );
      expect(r.added, 4);
      expect(
        File('${tmp.path}/contents.json').readAsStringSync(),
        contains('f3.webp'),
      );
    });

    test('accès perdu en route : signalé, ce qui est fait reste', () async {
      final pack = await store.createPack(name: 'A');
      await expectLater(
        WaStickerImport.run(
          store: store,
          pack: pack,
          stickers: some(3),
          read: (s) async => s.id == 'id2' ? throw const WaAccessLost() : red,
        ),
        throwsA(isA<WaAccessLost>()),
      );
      expect(
        File('${tmp.path}/contents.json').readAsStringSync(),
        contains('f1.webp'),
      );
    });

    test('un animé dans le lot : tout le pack devient animé', () async {
      final pack = await store.createPack(name: 'A');
      await WaStickerImport.run(
        store: store,
        pack: pack,
        stickers: some(3),
        read: (s) async => s.id == 'id1' ? moving : red,
      );
      expect(pack.animated, isTrue);
      expect(pack.stickers.map((s) => s.wrapped), [true, false, true]);
      for (final s in pack.stickers) {
        expect(
          WebpAnimator.isAnimatedWebp(store.fileOf(pack, s).readAsBytesSync()),
          isTrue,
        );
      }
    });

    test('l’origine suit le sticker copié ou modifié', () async {
      final a = await store.createPack(name: 'A');
      final b = await store.createPack(name: 'B');
      final s = await store.addSticker(a, webp: red, origin: 'f.webp');
      await store.setEmojis(a, s, ['🔥']);
      expect(a.stickers.single.origin, 'f.webp');
      expect(a.stickers.single.withSound('x.opus').origin, 'f.webp');
      await store.moveSticker(a.stickers.single, from: a, to: b);
      expect(b.stickers.single.origin, 'f.webp');
      await store.removeSticker(b, b.stickers.single);
      expect(store.importedOrigins, isEmpty);
    });

    test('essai abandonné : le pack est comme avant', () async {
      final a = await store.createPack(name: 'A');
      await store.addSticker(a, webp: red);
      final version = a.imageDataVersion;
      final s = await store.addSticker(
        a,
        webp: blue,
        origin: 'f.webp',
        persist: false,
      );
      final file = store.fileOf(a, s);
      expect(file.existsSync(), isTrue);
      await store.discardUnsaved(a, s);
      expect(a.stickers, hasLength(1));
      expect(a.imageDataVersion, version);
      expect(file.existsSync(), isFalse);
      expect(
        File('${tmp.path}/contents.json').readAsStringSync(),
        isNot(contains('f.webp')),
      );
    });

    test('noms des nouveaux packs', () async {
      expect(WaStickerImport.nextPackName(store), 'WhatsApp');
      await store.createPack(name: 'WhatsApp');
      expect(WaStickerImport.nextPackName(store), 'WhatsApp 2');
      await store.createPack(name: 'WhatsApp 2');
      expect(WaStickerImport.nextPackName(store, 'WhatsApp 2'), 'WhatsApp 3');
      await store.createPack(name: 'Mon pack 1');
      expect(WaStickerImport.nextPackName(store, 'Mon pack 1'), 'Mon pack 2');
      await store.createPack(name: '2026');
      expect(WaStickerImport.nextPackName(store, '2026'), '2026 2');
    });
  });

  group('vignettes', () {
    tearDown(() => messenger.setMockMethodCallHandler(wa, null));

    test('trois à la fois, la dernière demandée d’abord', () async {
      final asked = <String>[];
      final gates = <String, Completer<void>>{};
      messenger.setMockMethodCallHandler(wa, (call) async {
        final id = (call.arguments as Map)['id'] as String;
        asked.add(id);
        await (gates[id] = Completer<void>()).future;
        return {'bytes': red, 'animated': id == 'c'};
      });
      final loader = WaThumbLoader(WhatsAppTarget.consumer);
      WaSticker s(String id) => WaSticker(id: id, name: id);
      final jobs = {
        for (final id in ['a', 'b', 'c', 'd', 'e', 'f']) id: loader.load(s(id)),
      };
      await pumpEventQueue();
      expect(asked, ['a', 'b', 'c']);
      loader.cancel(s('f')); // sortie de l'écran avant d'être lue
      expect(await jobs['f'], isNull);
      gates['a']!.complete();
      await pumpEventQueue();
      expect(asked, ['a', 'b', 'c', 'e']);
      for (final id in ['b', 'c', 'e']) {
        gates[id]!.complete();
      }
      await pumpEventQueue();
      gates['d']!.complete();
      expect((await jobs['c'])!.animated, isTrue);
      expect(await jobs['d'], isNotNull);
      expect(asked, isNot(contains('f')));
      // Déjà lue : pas de nouvelle lecture.
      await loader.load(s('a'));
      expect(asked.where((x) => x == 'a'), hasLength(1));
    });

    test('la mémoire est bornée et une lecture ratée ne bloque rien', () async {
      messenger.setMockMethodCallHandler(wa, (call) async {
        if ((call.arguments as Map)['id'] == '3') {
          throw PlatformException(code: 'READ_ERROR');
        }
        return {'bytes': red, 'animated': false};
      });
      final loader = WaThumbLoader(WhatsAppTarget.consumer, maxCached: 5);
      for (var i = 0; i < 12; i++) {
        final t = await loader.load(WaSticker(id: '$i', name: '$i'));
        expect(t == null, i == 3);
      }
      final kept = [
        for (var i = 0; i < 12; i++)
          if (loader.cached(WaSticker(id: '$i', name: '$i')) != null) i,
      ];
      expect(kept, [7, 8, 9, 10, 11]);
    });
  });

  group('écrans', () {
    final folders = <Directory>[];
    setUp(() {
      WhatsAppService.debugSupported = true;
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
    });
    tearDown(() {
      WhatsAppService.debugSupported = null;
      LocaleController.instance.debugChoice = const Locale('fr');
      messenger.setMockMethodCallHandler(wa, null);
      messenger.setMockMethodCallHandler(app, null);
    });
    tearDownAll(() {
      for (final d in folders) {
        try {
          d.deleteSync(recursive: true);
        } on FileSystemException {
          // Dossier temporaire : le système le videra.
        }
      }
    });

    /// Un téléphone avec WhatsApp (et Business), et [count] stickers dedans.
    Future<
      ({PackStore store, Set<String> linked, Future<void> Function() settle})
    >
    phone(
      WidgetTester tester, {
      int count = 8,
      bool linked = true,
      List<String> apps = const ['com.whatsapp', 'com.whatsapp.w4b'],
      String linkAnswer = 'ok',
      List<String> created = const [],
      List<String> official = const [],
      Map<String, String> packs = const {},
      Uint8List Function(int i)? read,
      Size size = const Size(360, 720),
      String lang = 'fr',
      Widget Function(PackStore store, SoundLibrary sounds)? home,
      Future<void> Function(PackStore store)? prepare,
    }) async {
      LocaleController.instance.debugChoice = Locale(lang);
      final open = {if (linked) 'com.whatsapp'};
      messenger.setMockMethodCallHandler(app, (call) async {
        switch (call.method) {
          case 'getWhatsAppApps':
            return apps;
          case 'getPackStatus':
            return {for (final a in apps) a: false};
          case 'analyzeAudio':
            return {
              'durationMs': 2000,
              'peaks': [for (var i = 0; i < 80; i++) (i % 10) / 10],
            };
          default:
            return null;
        }
      });
      messenger.setMockMethodCallHandler(wa, (call) async {
        final args = call.arguments as Map;
        final pkg = args['package'] as String;
        if (call.method == 'link') {
          if (linkAnswer == 'ok') open.add(pkg);
          return linkAnswer;
        }
        if (call.method == 'isLinked') return open.contains(pkg);
        if (!open.contains(pkg)) throw PlatformException(code: 'DENIED');
        final i = int.tryParse('${args['id']}'.split('/').last) ?? 0;
        return switch (call.method) {
          'list' => [
            for (var i = 0; i < count; i++)
              {'id': '$pkg/$i', 'name': 'STK-$i.webp', 'date': i, 'size': 9000},
          ],
          'thumb' => {'bytes': i == 2 ? moving : red, 'animated': i == 2},
          'kinds' => {'created': created, 'official': official, 'packs': packs},
          'read' =>
            read?.call(i) ?? (i == 2 ? moving : (i.isEven ? red : blue)),
          _ => null,
        };
      });
      // Canaux natifs absents des tests : seules erreurs ignorées.
      final previous = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.exception is! MissingPluginException) previous?.call(d);
      };
      addTearDown(() => FlutterError.onError = previous);
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = size;
      addTearDown(tester.view.reset);

      final tmp = Directory.systemTemp.createTempSync('stikio_wa_ui');
      folders.add(tmp);
      final store = PackStore()..root = tmp;
      final sounds = SoundLibrary();
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      await tester.runAsync(() async {
        await sounds.init(root: Directory('${tmp.path}/sounds'));
        await prepare?.call(store);
      });
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(lang),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: buildStikioTheme(),
          home:
              home?.call(store, sounds) ??
              WaStickersScreen(store: store, sounds: sounds),
        ),
      );
      await settle();
      return (store: store, linked: open, settle: settle);
    }

    Finder tile(int n) => find.bySemanticsLabel(RegExp('^Sticker $n(,|\$)'));

    /// Laisse passer les lectures et écritures réelles jusqu'à voir [finder].
    Future<void> until(WidgetTester tester, Finder finder) async {
      for (var i = 0; i < 150 && finder.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(finder, findsWidgets);
    }

    /// Synchroniser, puis « Autoriser » dans le panneau qui explique.
    Future<void> sync(WidgetTester tester) async {
      await tester.tap(find.text('Synchroniser'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      final allow = find.widgetWithText(StickerButton, 'Autoriser');
      await tester.ensureVisible(allow);
      await tester.tap(allow);
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    }

    testWidgets('première fois : Synchroniser, puis la grille', (tester) async {
      final p = await phone(tester, linked: false);
      expect(find.text('Retrouve ici tes anciens stickers.'), findsOneWidget);
      await sync(tester);
      await p.settle();
      expect(p.linked, contains('com.whatsapp'));
      expect(find.text('8 stickers'), findsOneWidget);
      expect(tile(1), findsOneWidget);
      expect(find.byIcon(Icons.gif_rounded), findsOneWidget);
      await close(tester);
    });

    testWidgets('l’accord est montré dans la langue du téléphone', (
      tester,
    ) async {
      tester.platformDispatcher.localeTestValue = const Locale('fr', 'CD');
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      final p = await phone(tester, linked: false, lang: 'en');
      await tester.tap(find.text('Sync'));
      await p.settle();
      expect(find.text('Utiliser ce dossier'), findsOneWidget);
      expect(find.text('Autoriser'), findsOneWidget);
      expect(find.text('Allow'), findsOneWidget);
      expect(find.textContaining('only once'), findsOneWidget);
      // Fermé sans accepter : rien ne s'ouvre.
      await tester.tapAt(const Offset(180, 20));
      await p.settle();
      expect(p.linked, isEmpty);
      expect(find.text('Sync'), findsOneWidget);
      await close(tester);
    });

    testWidgets('Créés filtre ; les stickers de WhatsApp sont masqués', (
      tester,
    ) async {
      final p = await phone(
        tester,
        created: const ['STK-1.webp', 'STK-4.webp', 'STK-6.webp'],
        official: const ['STK-0.webp', 'STK-6.webp'],
      );
      expect(find.text('6 stickers'), findsOneWidget);
      expect(tile(6), findsOneWidget);
      await tester.tap(find.text('Créés'));
      await p.settle();
      expect(tile(2), findsOneWidget);
      expect(tile(3), findsNothing);
      // Le bon sticker, malgré le filtre.
      await tester.tap(tile(2));
      await tester.pump();
      await tester.tap(find.text('Son'));
      await until(tester, find.byType(EditorScreen));
      final editor = tester.widget<EditorScreen>(find.byType(EditorScreen));
      expect(editor.editingSticker!.origin, 'STK-4.webp');
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await p.settle();
      await p.settle();
      await tester.tap(find.text('Récents'));
      await p.settle();
      expect(tile(6), findsOneWidget);
      await close(tester);
    });

    testWidgets('Packs : « Tout » garde le nom du pack d’origine', (
      tester,
    ) async {
      final p = await phone(
        tester,
        apps: const ['com.whatsapp'],
        size: const Size(400, 900),
        packs: const {
          'STK-1.webp': 'Chats drôles',
          'STK-3.webp': 'chats drôles',
          'STK-5.webp': 'Chats drôles',
          'STK-2.webp': 'Isolé',
        },
        home: (store, sounds) =>
            PacksScreen(store: store, sounds: sounds, tourReady: false),
      );
      await tester.tap(find.text('Mes stickers WhatsApp'));
      await p.settle();
      await tester.tap(find.text('Packs').last);
      await p.settle();
      expect(find.text('Chats drôles · 3'), findsOneWidget);
      expect(find.textContaining('Isolé'), findsNothing);
      await tester.tap(find.text('Tout'));
      await tester.pump();
      expect(find.text('Ajouter 3'), findsOneWidget);
      await tester.tap(find.text('Tout'));
      await tester.pump();
      expect(find.text('Ajouter 3'), findsNothing);
      await tester.tap(find.text('Tout'));
      await tester.pump();
      await tester.tap(find.text('Ajouter 3'));
      await until(tester, find.byType(PackScreen));
      await p.settle();
      expect(p.store.packs.single.name, 'Chats drôles');
      expect(p.store.packs.single.stickers, hasLength(3));
      await close(tester);
    });

    testWidgets('« Tout » s’arrête à 30 dans un pack ouvert', (tester) async {
      late StickerPack pack;
      await phone(
        tester,
        packs: {for (var i = 0; i < 8; i++) 'STK-$i.webp': 'A'},
        prepare: (store) async {
          pack = await store.createPack(name: 'Presque plein');
          for (var i = 0; i < 25; i++) {
            await store.addSticker(pack, webp: red, persist: false);
          }
          await store.commitBatch(pack);
        },
        home: (store, sounds) =>
            WaStickersScreen(store: store, sounds: sounds, pack: pack),
      );
      await tester.tap(find.text('Packs'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Tout'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Ajouter 5'), findsOneWidget);
      expect(find.textContaining('30 stickers maximum'), findsOneWidget);
      await close(tester);
    });

    testWidgets('un seul onglet : aucun n’est montré', (tester) async {
      await phone(tester);
      for (final tab in const ['Récents', 'Favoris', 'Packs', 'Créés']) {
        expect(find.text(tab), findsNothing);
      }
      expect(find.byTooltip('Page suivante'), findsNothing);
      await close(tester);
    });

    testWidgets('pages : 60 stickers à la fois, le choix est gardé', (
      tester,
    ) async {
      final p = await phone(tester, count: 200);
      await tester.tap(tile(2));
      await tester.pump();
      expect(tile(61), findsNothing);

      await tester.tap(find.bySemanticsLabel('Page 2'));
      await p.settle();
      expect(tile(61), findsOneWidget);
      expect(tile(2), findsNothing);
      await tester.tap(tile(62));
      await tester.pump();
      expect(find.text('Ajouter 2'), findsOneWidget);

      // En glissant, puis avec la flèche.
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(-200, 0),
        900,
      );
      await p.settle();
      expect(tile(121), findsOneWidget);
      await tester.tap(find.byTooltip('Page suivante'));
      await p.settle();
      expect(tile(181), findsOneWidget);
      await tester.tap(find.byTooltip('Page précédente'));
      await p.settle();
      expect(tile(121), findsOneWidget);
      await tester.tap(find.byTooltip('Page suivante'));
      await p.settle();
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip('Page suivante'),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );

      await tester.tap(find.bySemanticsLabel('Page 1'));
      await p.settle();
      expect(tile(1), findsOneWidget);
      expect(find.text('Ajouter 2'), findsOneWidget);
      await close(tester);
    });

    testWidgets('beaucoup de pages : « … » saute au milieu', (tester) async {
      final p = await phone(tester, count: 2000);
      expect(find.text('34'), findsOneWidget);
      expect(find.text('5'), findsNothing);
      await tester.tap(find.text('…'));
      await p.settle();
      // Pages 4 à 33 cachées : la 18.
      expect(find.text('18'), findsOneWidget);
      expect(tile(17 * 60 + 1), findsOneWidget);
      await tester.tap(find.text('34'));
      await p.settle();
      expect(tile(1981), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    });

    testWidgets('Packs : une page ne coupe jamais un pack', (tester) async {
      final p = await phone(
        tester,
        count: 100,
        packs: {for (var i = 0; i < 100; i++) 'STK-$i.webp': 'Pack ${i ~/ 25}'},
      );
      await tester.tap(find.text('Packs'));
      await p.settle();
      expect(find.text('Pack 0 · 25'), findsOneWidget);
      // 25 + 25, le troisième ne tient plus : page 2.
      expect(find.bySemanticsLabel('Page 2'), findsOneWidget);
      expect(find.bySemanticsLabel('Page 3'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Page 2'));
      await p.settle();
      expect(find.text('Pack 2 · 25'), findsOneWidget);
      await tester.tap(find.text('Récents'));
      await p.settle();
      expect(tile(1), findsOneWidget);
      await close(tester);
    });

    testWidgets('un son resté dans WhatsApp est annoncé', (tester) async {
      final loud = withWhatsAppExif(red, const {'sound-sha256': 'qO5alRg='});
      final p = await phone(
        tester,
        read: (i) => i < 2 ? loud : blue,
        home: (store, sounds) =>
            PacksScreen(store: store, sounds: sounds, tourReady: false),
      );
      await tester.tap(find.text('Mes stickers WhatsApp'));
      await p.settle();
      for (final n in [1, 2, 4]) {
        await tester.tap(tile(n));
        await tester.pump();
      }
      await tester.tap(find.text('Ajouter 3'));
      await until(tester, find.byType(PackScreen));
      await p.settle();
      expect(
        find.text('3 stickers ajoutés · 2 sons restés dans WhatsApp'),
        findsOneWidget,
      );
      await close(tester);
    });

    testWidgets('sans synchroniser : le partage est expliqué', (tester) async {
      final p = await phone(tester, linked: false);
      await tester.ensureVisible(find.text('Un seul sticker'));
      await tester.tap(find.text('Un seul sticker'));
      await p.settle();
      expect(find.text('Partager un sticker'), findsOneWidget);
      expect(find.text('Ouvrir WhatsApp'), findsOneWidget);
      expect(p.linked, isEmpty);
      await close(tester);
    });

    testWidgets('sticker partagé depuis WhatsApp : image intacte', (
      tester,
    ) async {
      late StickerPack pack;
      String? saved = 'pas fini';
      final p = await phone(
        tester,
        prepare: (store) async {
          pack = await store.createPack(name: 'A');
          File('${store.root.path}/partage.webp').writeAsBytesSync(moving);
        },
        home: (store, sounds) => Builder(
          builder: (c) => TextButton(
            onPressed: () async => saved = await createStickerFromShared(
              c,
              store: store,
              sounds: sounds,
              pack: pack,
              path: '${store.root.path}/partage.webp',
              isVideo: false,
            ),
            child: const Text('partager'),
          ),
        ),
      );
      await tester.tap(find.text('partager'));
      await until(tester, find.byType(EditorScreen));
      await p.settle();
      final editor = tester.widget<EditorScreen>(find.byType(EditorScreen));
      final item = editor.editingSticker!;
      expect(item.isTrulyAnimated, isTrue);
      expect(p.store.fileOf(pack, item).readAsBytesSync(), moving);
      // Abandonné : rien ne reste dans le pack.
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await p.settle();
      await p.settle();
      expect(saved, isNull);
      expect(pack.stickers, isEmpty);
      await close(tester);
    });

    testWidgets('sorti sans accord : on rappelle quoi toucher', (tester) async {
      final p = await phone(tester, linked: false, linkAnswer: 'cancelled');
      await sync(tester);
      await p.settle();
      expect(find.textContaining('Reste sur le dossier'), findsOneWidget);
      expect(find.text('Synchroniser'), findsOneWidget);
      await close(tester);
    });

    testWidgets('mauvais dossier : expliqué, rien n’est ouvert', (
      tester,
    ) async {
      final p = await phone(tester, linked: false, linkAnswer: 'empty');
      await sync(tester);
      await p.settle();
      expect(find.textContaining('Aucun sticker dans ce dossier'), findsOne);
      expect(find.text('Synchroniser'), findsOneWidget);
      await close(tester);
    });

    testWidgets('Business a son propre dossier', (tester) async {
      final p = await phone(tester);
      expect(find.text('8 stickers'), findsOneWidget);
      await tester.tap(find.text('Business'));
      await p.settle();
      expect(find.text('Synchroniser'), findsOneWidget);
      await tester.tap(find.text('WhatsApp'));
      await p.settle();
      expect(find.text('8 stickers'), findsOneWidget);
      await close(tester);
    });

    testWidgets('accès retiré : on propose de resynchroniser', (tester) async {
      final p = await phone(tester);
      p.linked.clear();
      await tester.tap(find.byIcon(Icons.sync_rounded));
      await p.settle();
      expect(find.text('Synchroniser'), findsOneWidget);
      await close(tester);
    });

    testWidgets('sans WhatsApp, une phrase simple', (tester) async {
      await phone(tester, apps: const []);
      expect(find.textContaining('pas installé'), findsOneWidget);
      await close(tester);
    });

    testWidgets('plusieurs : un nouveau pack s’ouvre avec eux', (tester) async {
      final p = await phone(
        tester,
        home: (store, sounds) =>
            PacksScreen(store: store, sounds: sounds, tourReady: false),
      );
      await tester.tap(find.text('Mes stickers WhatsApp'));
      await p.settle();
      for (final n in [4, 1, 3]) {
        await tester.tap(tile(n));
        await tester.pump();
      }
      expect(find.text('Son'), findsNothing);
      await tester.tap(find.text('Ajouter 3'));
      await until(tester, find.byType(PackScreen));
      await p.settle();
      final pack = p.store.packs.single;
      expect(pack.name, 'WhatsApp');
      // Dans l'ordre où ils ont été touchés.
      expect(pack.stickers.map((s) => s.origin), [
        'STK-3.webp',
        'STK-0.webp',
        'STK-2.webp',
      ]);
      expect(find.text('3 stickers ajoutés'), findsOneWidget);
      await close(tester);
    });

    testWidgets('Son : ouvre le studio, abandonner ne laisse rien', (
      tester,
    ) async {
      final p = await phone(tester);
      await tester.tap(tile(2));
      await tester.pump();
      expect(find.text('Modifier'), findsOneWidget);
      expect(find.text('Ajouter'), findsOneWidget);
      await tester.tap(find.text('Son'));
      await until(tester, find.byType(EditorScreen));
      await p.settle();
      final editor = tester.widget<EditorScreen>(find.byType(EditorScreen));
      expect(editor.startTool, EditorTool.sound);
      expect(editor.editingSticker!.origin, 'STK-1.webp');
      expect(p.store.packs.single.stickers, hasLength(1));

      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await p.settle();
      await p.settle();
      expect(find.byType(WaStickersScreen), findsOneWidget);
      expect(p.store.packs, isEmpty);
      await close(tester);
    });

    testWidgets('un son sur un ancien sticker : son image ne change pas', (
      tester,
    ) async {
      final p = await phone(
        tester,
        prepare: (store) async {
          File('${store.root.path}/rire.m4a').writeAsBytesSync([1, 2, 3]);
        },
        home: (store, sounds) => WaStickersScreen(
          store: store,
          sounds: sounds,
          sound: PickedSound(
            path: '${store.root.path}/rire.m4a',
            label: 'Rire',
            kind: SoundKind.fx,
          ),
        ),
      );
      // Le son est déjà choisi : toucher le sticker (animé) suffit.
      await tester.tap(tile(3));
      await until(tester, find.byType(EditorScreen));
      await p.settle();
      await tester.tap(find.widgetWithText(StickerButton, 'Enregistrer'));
      for (var i = 0; i < 150; i++) {
        if (find.byType(EditorScreen).evaluate().isEmpty) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(find.byType(EditorScreen), findsNothing);
      final pack = p.store.packs.single;
      final sticker = pack.stickers.single;
      expect(p.store.audioOf(pack, sticker)!.readAsBytesSync(), [1, 2, 3]);
      expect(sticker.isTrulyAnimated, isTrue);
      expect(sticker.origin, 'STK-2.webp');
      expect(p.store.fileOf(pack, sticker).readAsBytesSync(), moving);
      await close(tester);
    });

    testWidgets('un pack ouvert ne dépasse jamais 30', (tester) async {
      late StickerPack pack;
      final p = await phone(
        tester,
        prepare: (store) async {
          pack = await store.createPack(name: 'Presque plein');
          for (var i = 0; i < 28; i++) {
            await store.addSticker(pack, webp: red, persist: false);
          }
          await store.commitBatch(pack);
        },
        home: (store, sounds) =>
            WaStickersScreen(store: store, sounds: sounds, pack: pack),
      );
      for (final n in [1, 2, 4]) {
        await tester.tap(tile(n));
        await tester.pump();
      }
      expect(find.text('Ajouter 2'), findsOneWidget);
      expect(find.textContaining('30 stickers maximum'), findsOneWidget);
      expect(p.store.packs.single.stickers, hasLength(28));
      await close(tester);
    });

    testWidgets('déjà dans Stikio : marqué dans la grille', (tester) async {
      await phone(
        tester,
        prepare: (store) async {
          final pack = await store.createPack(name: 'A');
          await store.addSticker(pack, webp: red, origin: 'STK-4.webp');
        },
      );
      expect(
        find.bySemanticsLabel('Sticker 5, Déjà dans Stikio'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('Déjà dans Stikio')), findsOne);
      await close(tester);
    });

    for (final lang in const ['fr', 'en']) {
      for (final size in const [
        Size(320, 568),
        Size(360, 720),
        Size(800, 1280),
      ]) {
        testWidgets('aucun débordement $lang ${size.width.toInt()}', (
          tester,
        ) async {
          await phone(tester, size: size, lang: lang, linked: false);
          await tester.tap(find.text(lang == 'fr' ? 'Synchroniser' : 'Sync'));
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
          expect(tester.takeException(), isNull);
          await close(tester);

          final p = await phone(
            tester,
            size: size,
            lang: lang,
            count: 200,
            created: const ['STK-1.webp'],
            packs: {
              for (var i = 0; i < 90; i++)
                'STK-$i.webp': 'Un pack au nom vraiment très long ${i ~/ 9}',
            },
          );
          await tester.tap(tile(1));
          await tester.pump(const Duration(milliseconds: 200));
          await tester.tap(tile(2));
          await tester.pump(const Duration(milliseconds: 200));
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -900),
          );
          await p.settle();
          for (final tab
              in lang == 'fr'
                  ? const ['Packs', 'Créés', 'Récents']
                  : const ['Packs', 'Created', 'Recent']) {
            await tester.ensureVisible(find.text(tab));
            await tester.tap(find.text(tab));
            await p.settle();
            expect(tester.takeException(), isNull, reason: tab);
          }
          expect(tester.takeException(), isNull);
          await close(tester);

          // Feuille « Créer » avec sa tuile WhatsApp.
          await phone(
            tester,
            size: size,
            lang: lang,
            linked: false,
            home: (_, _) => Builder(
              builder: (c) => TextButton(
                onPressed: () => showCreateSheet(c),
                child: const Text('ouvrir'),
              ),
            ),
          );
          await tester.tap(find.text('ouvrir'));
          await tester.pump(const Duration(milliseconds: 600));
          await tester.pump(const Duration(milliseconds: 600));
          expect(find.text('WhatsApp'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await close(tester);
        });
      }
    }

    testWidgets('sur iPhone, rien de tout ça n’apparaît', (tester) async {
      WhatsAppService.debugSupported = false;
      await phone(
        tester,
        home: (store, sounds) =>
            PacksScreen(store: store, sounds: sounds, tourReady: false),
      );
      expect(find.text('Mes stickers WhatsApp'), findsNothing);
      await close(tester);
    });
  });
}
