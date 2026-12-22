import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/models/sticker_models.dart';
import 'package:stikio/services/ios_whatsapp.dart';
import 'package:stikio/services/pack_store.dart';
import 'package:stikio/services/pack_validator.dart';
import 'package:stikio/widgets/whatsapp_flow.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late PackStore store;

  StickerPack packOf(int n, {bool animated = false}) => StickerPack(
    identifier: 'demo',
    name: 'Demo',
    publisher: 'Stikio',
    animated: animated,
    stickers: [
      for (var i = 0; i < n; i++) StickerItem(id: '$i', file: 's_$i.webp'),
    ],
  );

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('stikio_ios');
    store = PackStore()..root = tmp;
  });
  tearDown(() {
    IosWhatsApp.debugSupported = null;
    tmp.deleteSync(recursive: true);
  });

  Future<PackIssue?> minIssue(int n) async {
    final report = await PackValidator.validate(store, packOf(n));
    return report.issues
        .where((i) => i.message.contains('3 stickers'))
        .firstOrNull;
  }

  test('iPhone : moins de 3 stickers bloque, 3 passe', () async {
    IosWhatsApp.debugSupported = true;
    final one = await minIssue(1);
    expect(one?.level, IssueLevel.error);
    expect(one?.message, endsWith('ajoute-en encore 2.'));
    expect((await minIssue(2))?.message, endsWith('ajoute-en encore 1.'));
    expect(await minIssue(3), isNull);
  });

  test('Android : moins de 3 stickers reste un avertissement', () async {
    IosWhatsApp.debugSupported = false;
    expect((await minIssue(1))?.level, IssueLevel.warning);
  });

  test('le pack animé est signalé au pont iPhone', () async {
    IosWhatsApp.debugSupported = true;
    const channel = MethodChannel('com.capslockdev.stikio/ios_whatsapp');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final sent = <Map<Object?, Object?>>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent.add(call.arguments as Map<Object?, Object?>);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    for (final animated in [true, false]) {
      final pack = packOf(3, animated: animated);
      store.dirOf(pack).createSync(recursive: true);
      store.trayFileOf(pack).writeAsBytesSync(Uint8List(4));
      for (final s in pack.stickers) {
        store.fileOf(pack, s).writeAsBytesSync(Uint8List(4));
      }
      expect(await IosWhatsApp.send(store, pack), isNull);
    }
    expect(sent.map((m) => m['animated']), [true, false]);
    expect(sent.first['stickers'], hasLength(3));
  });

  testWidgets('iPhone : envoyer un sticker passe par son pack', (tester) async {
    IosWhatsApp.debugSupported = true;
    const channel = MethodChannel('com.capslockdev.stikio/ios_whatsapp');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return false; // WhatsApp absent
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(const SizedBox());
    final pack = packOf(3);
    final messages = <String>[];
    await useStickerInWhatsApp(
      tester.element(find.byType(SizedBox)),
      store: store,
      pack: pack,
      sticker: pack.stickers.first,
      snack: (m, {bool isError = false, bool isSuccess = false}) =>
          messages.add(m),
    );
    expect(calls, ['isInstalled']);
    expect(messages.single, contains('installé'));
    expect(messages.single, isNot(contains('Android')));
  });
}
