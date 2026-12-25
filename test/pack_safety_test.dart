import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:stikio/models/sticker_models.dart';
import 'package:stikio/services/pack_store.dart';
import 'package:stikio/services/whatsapp_service.dart';

/// Un pack reste le même pack pour WhatsApp, quoi qu'il arrive dans Stikio.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.sonsticker/whatsapp');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory tmp;
  late PackStore store;
  late Uint8List image;
  Map<String, Object?> status = const {};

  Map<String, dynamic> onDisk([String name = 'contents.json']) =>
      jsonDecode(File('${tmp.path}/$name').readAsStringSync())
          as Map<String, dynamic>;

  Future<PackStore> reopen() async {
    final s = PackStore();
    await s.init();
    return s;
  }

  setUpAll(() async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xFFFF0000), ui.BlendMode.src);
    final picture = await recorder.endRecording().toImage(8, 8);
    final data = await picture.toByteData(format: ui.ImageByteFormat.png);
    image = data!.buffer.asUint8List();
  });

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('stikio_safe');
    WhatsAppService.debugSupported = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'getStickerDir' => tmp.path,
        'getPackStatus' => status,
        _ => null,
      };
    });
    store = await reopen();
  });
  tearDown(() {
    WhatsAppService.debugSupported = null;
    messenger.setMockMethodCallHandler(channel, null);
    tmp.deleteSync(recursive: true);
  });

  group('identité', () {
    test('le nom de l’appli et celui du provider ne changent jamais', () {
      // WhatsApp reconnaît un pack à l'appli + l'identifiant du pack. Changer
      // l'un ou l'autre laisse un double de chaque pack chez tout le monde.
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('applicationId = "com.capslockdev.stikio"'));
      expect(gradle, isNot(contains('applicationIdSuffix')));
      expect(
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
        contains(
          r'android:authorities="${applicationId}.stickercontentprovider"',
        ),
      );
    });

    test(
      'ajouter, renommer, vider : toujours le même pack, version qui monte',
      () async {
        final pack = await store.createPack(name: 'Amis');
        final id = pack.identifier;
        var version = pack.imageDataVersion;
        void newer() {
          final p = (onDisk()['packs'] as List).single as Map;
          expect(p['identifier'], id);
          expect(int.parse('${p['imageDataVersion']}'), greaterThan(version));
          version = int.parse('${p['imageDataVersion']}');
        }

        await store.addSticker(pack, webp: image);
        newer();
        await store.addSticker(await store.packForNewSticker(), webp: image);
        newer();
        await store.updatePackInfo(pack, 'Famille', 'Moi');
        newer();
        await store.removeSticker(pack, pack.stickers.first);
        newer();
        expect((await reopen()).packs.single.stickers, hasLength(1));
      },
    );
  });

  group('sauvegarde', () {
    test('liste illisible : la copie de secours garde les packs', () async {
      final pack = await store.createPack(name: 'Amis');
      await store.addSticker(pack, webp: image);
      expect(onDisk('contents.bak.json'), onDisk());
      File('${tmp.path}/contents.json').writeAsStringSync('{"packs":[{"id');
      final again = await reopen();
      expect(again.packs.single.identifier, pack.identifier);
      expect(again.packs.single.stickers, hasLength(1));
      await again.createPack(name: 'Autre');
      expect(onDisk()['packs'], hasLength(2));
    });

    test('des sauvegardes en même temps ne se gênent pas', () async {
      final a = await store.createPack(name: 'A');
      final b = await store.createPack(name: 'B');
      await Future.wait([
        for (var i = 0; i < 6; i++) ...[
          store.addSticker(a, webp: image),
          store.addSticker(b, webp: image),
          store.setPreferredWhatsApp(WhatsAppTarget.values[i % 2]),
        ],
      ]);
      final again = await reopen();
      expect([for (final p in again.packs) p.stickers.length], [6, 6]);
      for (final p in again.packs) {
        expect(
          p.imageDataVersion,
          store.packById(p.identifier)!.imageDataVersion,
        );
      }
      expect(
        tmp.listSync(recursive: true).where((f) => f.path.endsWith('.tmp')),
        isEmpty,
      );
    });

    test('un fichier n’est supprimé qu’après avoir quitté la liste', () async {
      final pack = await store.createPack(name: 'A');
      await store.addSticker(pack, webp: image);
      final gone = await store.addSticker(pack, webp: image);
      final file = store.fileOf(pack, gone);
      var checked = false;
      store.addListener(() {
        // Liste déjà écrite, fichier encore là : WhatsApp peut lire sans erreur.
        expect(jsonEncode(onDisk()), isNot(contains(gone.file)));
        expect(file.existsSync(), isTrue);
        checked = true;
      });
      await store.removeSticker(pack, gone);
      expect(checked, isTrue);
      expect(file.existsSync(), isFalse);
    });
  });

  group('noms', () {
    test('deux packs ne portent pas le même nom', () async {
      await store.createPack(name: 'Newpack');
      expect((await store.createPack(name: 'Newpack')).name, 'Newpack 2');
      expect((await store.createPack(name: ' Newpack ')).name, 'Newpack 3');
    });

    test('« Mon pack N » ne reprend pas le nom d’un pack supprimé', () async {
      final one = await store.createPack();
      expect(one.name, 'Mon pack 1');
      final two = await store.createPack();
      expect(two.name, 'Mon pack 2');
      await store.deletePack(one);
      expect((await store.createPack()).name, 'Mon pack 3');
      // Création annulée : pack vide, jamais envoyé, son numéro resservira.
      await store.deletePack(store.packs.first);
      expect((await store.createPack()).name, 'Mon pack 3');
      await store.addSticker(two, webp: image);
      await store.deletePack(store.packs.first);
      await store.deletePack(two);
      expect((await (await reopen()).createPack()).name, 'Mon pack 3');
    });

    test(
      'pack plein : le sticker va dans sa suite, pas dans un inconnu',
      () async {
        final full = await store.createPack(name: 'Amis', publisher: 'Moi');
        full.stickers.addAll([
          for (var i = 0; i < StickerPack.maxStickers; i++)
            StickerItem(id: '$i', file: '$i.webp'),
        ]);
        final next = await store.packForNewSticker();
        expect([next.name, next.publisher], ['Amis 2', 'Moi']);
        store.markUsed(full);
        expect(await store.packForNewSticker(), same(next));
        expect(store.packs, hasLength(2));
        // markUsed écrit sans attendre : on passe après lui.
        await store.setPreferredWhatsApp(WhatsAppTarget.business);
      },
    );
  });

  test('WhatsApp muet : ni « ajouté » ni « absent »', () async {
    status = {'com.whatsapp': null, 'com.whatsapp.w4b': false};
    final s = await WhatsAppService.packStatus('x');
    expect(s.unknown, {WhatsAppTarget.consumer});
    expect(s.addedIn, {WhatsAppTarget.business: false});
  });
}
