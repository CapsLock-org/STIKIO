import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/sticker_models.dart';
import 'app_log.dart';
import 'ios_sound.dart';
import 'pack_store.dart';

/// Envoi d'un pack vers WhatsApp sur iPhone (pont Swift, voir AppDelegate.swift).
///
/// WhatsApp iOS reçoit le pack par le presse-papiers puis s'ouvre sur l'écran
/// « Ajouter ce pack ? ». Les sons partent avec les stickers et sont lus par
/// WhatsApp iOS 2.26.48.23 ou plus.
class IosWhatsApp {
  static const MethodChannel _channel = MethodChannel(
    'com.capslockdev.stikio/ios_whatsapp',
  );

  /// Simule l'iPhone dans les tests.
  @visibleForTesting
  static bool? debugSupported;

  static bool get supported => debugSupported ?? (!kIsWeb && Platform.isIOS);

  /// WhatsApp est-il installé ?
  static Future<bool> isInstalled() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('isInstalled') ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Ouvre une page web dans le navigateur (iPhone seulement).
  static Future<bool> openPage(String url) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('openPage', url) ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Envoie [pack] à WhatsApp. Renvoie null si tout va bien, sinon un message.
  static Future<String?> send(PackStore store, StickerPack pack) async {
    final tray = await store.trayFileOf(pack).readAsBytes();
    final stickers = <Map<String, Object?>>[];
    var sounds = 0;
    for (final s in pack.stickers) {
      final sound = await store.waSoundOf(pack, s)?.readAsBytes();
      // Un son refusé ferait refuser tout le pack : il reste ici.
      final bad = sound == null ? null : WaSoundCheck.inspect(sound).error;
      if (bad != null) AppLog.write('iOS son : ${s.sound} écarté ($bad)');
      final send = sound != null && bad == null;
      if (send) sounds++;
      stickers.add({
        'data': await store.fileOf(pack, s).readAsBytes(),
        'emojis': s.emojis,
        if (send) 'sound': sound,
      });
    }
    AppLog.write(
      'iOS WhatsApp : envoi de « ${pack.name} » (${stickers.length} stickers, '
      '$sounds sons)',
    );
    try {
      final ok = await _channel.invokeMethod<bool>('addStickerPack', {
        'identifier': pack.identifier,
        'name': pack.name,
        'publisher': pack.publisher,
        'tray': tray,
        'animated': pack.animated,
        'stickers': stickers,
      });
      AppLog.write(
        'iOS WhatsApp : ouverture ${ok == true ? 'réussie' : 'refusée'}',
      );
      return ok == true ? null : 'open_failed';
    } on PlatformException catch (e) {
      AppLog.write('iOS WhatsApp : erreur ${e.code} ${e.message}');
      return e.message ?? e.code;
    }
  }
}
