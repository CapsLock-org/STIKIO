import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/services/share_inbox.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.capslockdev.stikio/share');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() => ShareInbox.debugSupported = true);
  tearDown(() {
    ShareInbox.debugSupported = null;
    messenger.setMockMethodCallHandler(channel, null);
    ShareInbox.listen(null);
  });

  test('une vidéo partagée est reprise une seule fois', () async {
    Map<String, Object?>? pending = {'path': '/cache/abc/partage.mp4', 'kind': 'video'};
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'takeSharedMedia');
      calls++;
      final p = pending;
      pending = null;
      return p;
    });

    final first = await ShareInbox.take();
    expect(first?.path, '/cache/abc/partage.mp4');
    expect(first?.isVideo, isTrue);
    expect(first?.error, isNull);
    expect(await ShareInbox.take(), isNull);
    expect(calls, 2);
  });

  test('une image partagée n’est pas une vidéo', () {
    final m = SharedMedia.fromMap({'path': '/cache/abc/partage.jpg', 'kind': 'image'});
    expect(m?.isVideo, isFalse);
    expect(m?.path, '/cache/abc/partage.jpg');
  });

  test('les erreurs donnent un texte simple, sans emoji', () {
    for (final code in ['type', 'size', 'space', 'read', 'autre']) {
      final m = SharedMedia.fromMap({'error': code})!;
      expect(m.path, isNull);
      expect(m.errorMessage, isNotEmpty);
      expect(RegExp(r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]', unicode: true).hasMatch(m.errorMessage),
          isFalse);
    }
    expect(SharedMedia.fromMap({'error': 'size'})!.errorMessage, contains('500 Mo'));
  });

  test('sans Android, rien n’est demandé', () async {
    ShareInbox.debugSupported = false;
    var asked = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked = true;
      return null;
    });
    expect(await ShareInbox.take(), isNull);
    expect(asked, isFalse);
  });

  test('un partage reçu appli ouverte prévient l’accueil', () async {
    var arrived = 0;
    ShareInbox.listen(() => arrived++);
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('onSharedMedia')),
      (_) {},
    );
    expect(arrived, 1);

    ShareInbox.listen(null);
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('onSharedMedia')),
      (_) {},
    );
    expect(arrived, 1);
  });
}
