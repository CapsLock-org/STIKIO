import 'package:flutter_test/flutter_test.dart';

import 'package:stikio/models/sticker_models.dart';
import 'package:stikio/services/whatsapp_service.dart';

void main() {
  group('versionSupportsSounds (WhatsApp 2.26.48.10+)', () {
    test('versions du téléphone de test : trop anciennes', () {
      expect(WhatsAppService.versionSupportsSounds('2.26.47.82'), isFalse);
      expect(WhatsAppService.versionSupportsSounds('2.26.47.79'), isFalse);
    });

    test('à partir de 2.26.48.10', () {
      expect(WhatsAppService.versionSupportsSounds('2.26.48.9'), isFalse);
      expect(WhatsAppService.versionSupportsSounds('2.26.48.10'), isTrue);
      expect(WhatsAppService.versionSupportsSounds('2.26.48.77'), isTrue);
      expect(WhatsAppService.versionSupportsSounds('2.26.100.1'), isTrue);
      expect(WhatsAppService.versionSupportsSounds('2.27.1.3'), isTrue);
      expect(WhatsAppService.versionSupportsSounds('3.0.0'), isTrue);
    });

    test('suffixes et valeurs illisibles', () {
      expect(WhatsAppService.versionSupportsSounds('2.26.48.74 beta'), isTrue);
      expect(WhatsAppService.versionSupportsSounds('2.26.48'), isFalse);
      expect(WhatsAppService.versionSupportsSounds(null), isFalse);
      expect(WhatsAppService.versionSupportsSounds(''), isFalse);
      expect(WhatsAppService.versionSupportsSounds('inconnue'), isFalse);
    });

    test('une version bloquée ne joue pas les sons', () {
      const ok = WhatsAppSoundInfo(
        target: WhatsAppTarget.consumer,
        version: '2.26.48.74',
      );
      const refused = WhatsAppSoundInfo(
        target: WhatsAppTarget.business,
        version: '2.26.48.77',
        blocked: true,
      );
      const old = WhatsAppSoundInfo(
        target: WhatsAppTarget.business,
        version: '2.26.47.79',
      );
      expect(ok.playsPackSounds, isTrue);
      expect(refused.playsPackSounds, isFalse);
      expect(old.playsPackSounds, isFalse);
    });
  });

  group('AddPackResult.rejectedByWhatsApp', () {
    test('refus de validation', () {
      const r = AddPackResult(
        added: false,
        error: 'handleStickerPackPreviewResult/failed',
        soundsServed: true,
      );
      expect(r.rejectedByWhatsApp, isTrue);
    });

    test('annulation et erreurs locales ne sont pas des refus', () {
      for (final e in [
        'cancelled_or_failed',
        'whatsapp_not_installed',
        'already_in_progress',
        'already_added',
        null,
      ]) {
        expect(
          AddPackResult(added: false, error: e).rejectedByWhatsApp,
          isFalse,
          reason: '$e',
        );
      }
      expect(const AddPackResult(added: true).rejectedByWhatsApp, isFalse);
    });
  });

  group('StickerItem.sound', () {
    test('aller-retour JSON', () {
      final s = StickerItem(
        id: '1',
        file: 's_1.webp',
        audio: 'audio/1_2.m4a',
        sound: 'snd_1_3.opus',
        animated: true,
      );
      final back = StickerItem.fromJson(s.toJson());
      expect(back.audio, 'audio/1_2.m4a');
      expect(back.sound, 'snd_1_3.opus');
      expect(back.animated, isTrue);
    });

    test('ancien contents.json sans son WhatsApp', () {
      final s = StickerItem.fromJson({
        'id': '1',
        'file': 's_1.webp',
        'audio': 'audio/a.m4a',
      });
      expect(s.sound, isNull);
      expect(s.toJson().containsKey('sound'), isFalse);
    });

    test('withSound garde le reste du sticker', () {
      final s = StickerItem(
        id: '7',
        file: 's_7.webp',
        emojis: ['😂'],
        label: 'GG',
        audio: 'audio/x.m4a',
      );
      final t = s.withSound('snd_7_1.opus');
      expect(t.sound, 'snd_7_1.opus');
      expect(t.emojis, ['😂']);
      expect(t.label, 'GG');
      expect(t.audio, 'audio/x.m4a');
      expect(t.withSound(null).sound, isNull);
    });
  });
}
