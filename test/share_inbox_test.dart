import 'package:stikio/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:stikio/services/share_inbox.dart';
import 'package:stikio/widgets/link_guide_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.capslockdev.stikio/share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() => ShareInbox.debugSupported = true);
  tearDown(() {
    ShareInbox.debugSupported = null;
    messenger.setMockMethodCallHandler(channel, null);
    ShareInbox.listen(null);
  });

  test('une vidéo partagée est reprise une seule fois', () async {
    Map<String, Object?>? pending = {
      'path': '/cache/abc/partage.mp4',
      'kind': 'video',
    };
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
    final m = SharedMedia.fromMap({
      'path': '/cache/abc/partage.jpg',
      'kind': 'image',
    });
    expect(m?.isVideo, isFalse);
    expect(m?.path, '/cache/abc/partage.jpg');
  });

  test('les erreurs donnent un texte simple, sans emoji', () {
    for (final code in ['type', 'size', 'space', 'read', 'autre']) {
      final m = SharedMedia.fromMap({'error': code})!;
      expect(m.path, isNull);
      expect(m.errorMessage, isNotEmpty);
      expect(
        RegExp(
          r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
          unicode: true,
        ).hasMatch(m.errorMessage),
        isFalse,
      );
    }
    expect(
      SharedMedia.fromMap({'error': 'size'})!.errorMessage,
      contains('500 Mo'),
    );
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

  group('liens', () {
    test('un lien TikTok est reconnu, sans fichier', () {
      final m = SharedMedia.fromMap({
        'kind': 'link',
        'url': 'https://vm.tiktok.com/ZMabc123/',
      })!;
      expect(m.link, 'https://vm.tiktok.com/ZMabc123/');
      expect(m.path, isNull);
      expect(m.error, isNull);
      expect(m.linkSource, 'TikTok');
    });

    test('appli d’origine selon le domaine', () {
      String? src(String url) => SharedMedia(link: url).linkSource;
      expect(src('https://www.tiktok.com/@a/video/1'), 'TikTok');
      expect(src('https://www.instagram.com/reel/x/'), 'Instagram');
      expect(src('https://youtu.be/x'), 'YouTube');
      expect(src('https://fb.watch/x'), 'Facebook');
      expect(src('https://exemple.fr/tiktok.com'), isNull);
      expect(src('https://faketiktok.com/x'), isNull);
    });

    test('texte sans lien : refusé simplement', () {
      final m = SharedMedia.fromMap({'error': 'type'})!;
      expect(m.link, isNull);
      expect(m.errorMessage, 'Partage une image ou une vidéo.');
    });

    testWidgets('fiche TikTok : étapes en texte, retour ou galerie', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      LinkGuideChoice? choice;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async => choice = await showLinkGuideSheet(
                    context,
                    source: 'TikTok',
                  ),
                  child: const Text('ouvrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();

      expect(find.text('Vidéo TikTok'), findsOneWidget);
      expect(
        find.text('Dans TikTok\u00A0: Partager, puis Enregistrer la vidéo'),
        findsOneWidget,
      );
      expect(
        find.text('Reviens ici\u00A0: la galerie s’ouvre'),
        findsOneWidget,
      );
      final emoji = RegExp(
        r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
        unicode: true,
      );
      for (final t in tester.widgetList<Text>(find.byType(Text))) {
        expect(emoji.hasMatch(t.data ?? ''), isFalse, reason: t.data);
      }

      await tester.tap(find.text('Retour à TikTok'));
      await tester.pumpAndSettle();
      expect(choice, LinkGuideChoice.back);

      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Déjà enregistrée'));
      await tester.pumpAndSettle();
      expect(choice, LinkGuideChoice.pick);
    });

    testWidgets('lien d’une appli inconnue : texte neutre', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showLinkGuideSheet(context),
                child: const Text('ouvrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      expect(find.text('Vidéo d’un lien'), findsOneWidget);
      expect(
        find.text('Dans l’appli\u00A0: enregistre la vidéo'),
        findsOneWidget,
      );
      expect(find.text('Retour'), findsOneWidget);
    });
  });
}
