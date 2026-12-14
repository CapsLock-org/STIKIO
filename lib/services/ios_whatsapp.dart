import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/sticker_models.dart';
import 'pack_store.dart';

/// Envoi d'un pack vers WhatsApp sur iPhone (pont Swift, voir AppDelegate.swift).
///
/// WhatsApp iOS reçoit le pack par le presse-papiers puis s'ouvre sur l'écran
/// « Ajouter ce pack ? ». Il n'y a pas de sons de sticker côté iPhone.
class IosWhatsApp {
  static const MethodChannel _channel = MethodChannel('com.capslockdev.stikio/ios_whatsapp');

  static bool get supported => !kIsWeb && Platform.isIOS;

  /// WhatsApp est-il installé ?
  static Future<bool> isInstalled() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('isInstalled') ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Envoie [pack] à WhatsApp. Renvoie null si tout va bien, sinon un message.
  static Future<String?> send(PackStore store, StickerPack pack) async {
    final tray = await store.trayFileOf(pack).readAsBytes();
    final stickers = <Map<String, Object?>>[];
    for (final s in pack.stickers) {
      stickers.add({
        'data': await store.fileOf(pack, s).readAsBytes(),
        'emojis': s.emojis,
      });
    }
    try {
      final ok = await _channel.invokeMethod<bool>('addStickerPack', {
        'identifier': pack.identifier,
        'name': pack.name,
        'publisher': pack.publisher,
        'tray': tray,
        'stickers': stickers,
      });
      return ok == true ? null : 'open_failed';
    } on PlatformException catch (e) {
      return e.message ?? e.code;
    }
  }
}
