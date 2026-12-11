import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class AddPackResult {
  const AddPackResult({required this.added, this.error});
  final bool added;
  final String? error;

  /// Message lisible pour l'utilisateur à partir du code renvoyé par WhatsApp.
  String? get readableError {
    final e = error;
    if (e == null) return null;
    if (e == 'cancelled_or_failed') return null; // simple annulation
    if (e == 'whatsapp_not_installed') return "WhatsApp n'est pas installé.";
    if (e == 'already_in_progress') return 'Un ajout est déjà en cours.';
    if (e == 'already_added') return 'Ce pack est déjà dans WhatsApp.';
    // Refus à la validation (constaté : sticker trop lourd → «
    // handleStickerPackPreviewResult/failed »).
    if (e.contains('PreviewResult') || e.endsWith('failed')) {
      return 'il signale un problème dans le pack (souvent un sticker trop lourd). '
          'Modifie ou supprime le dernier sticker ajouté puis réessaie.';
    }
    return e;
  }
}

class VideoInfo {
  const VideoInfo({
    required this.durationMs,
    required this.width,
    required this.height,
    this.rotation = 0,
  });
  final int durationMs;
  final int width;
  final int height;

  /// Rotation d'affichage (degrés, sens horaire) inscrite dans le fichier.
  final int rotation;

  /// Largeur / hauteur telles qu'affichées (rotation comprise), 1 si inconnu.
  double get displayAspect {
    if (width <= 0 || height <= 0) return 1;
    final turned = rotation % 180 != 0;
    return turned ? height / width : width / height;
  }
}

enum WhatsAppTarget {
  consumer('com.whatsapp', 'WhatsApp'),
  business('com.whatsapp.w4b', 'WhatsApp Business');

  const WhatsAppTarget(this.packageName, this.label);
  final String packageName;
  final String label;

  static WhatsAppTarget? fromPackage(String p) {
    for (final t in values) {
      if (t.packageName == p) return t;
    }
    return null;
  }
}

/// État d'un pack dans chaque WhatsApp installé.
class PackWhatsAppStatus {
  const PackWhatsAppStatus(this.addedIn);

  /// Clé = appli installée, valeur = pack déjà ajouté dans cette appli.
  final Map<WhatsAppTarget, bool> addedIn;

  static const empty = PackWhatsAppStatus({});

  bool get anyInstalled => addedIn.isNotEmpty;
  bool get addedSomewhere => addedIn.values.any((v) => v);
  bool get addedEverywhere => addedIn.isNotEmpty && addedIn.values.every((v) => v);
  List<WhatsAppTarget> get missingIn =>
      addedIn.entries.where((e) => !e.value).map((e) => e.key).toList();
}

/// Pont Flutter <-> Android (voir MainActivity.kt).
class WhatsAppService {
  static const MethodChannel _channel = MethodChannel('com.sonsticker/whatsapp');

  static bool get supported => Platform.isAndroid;

  /// Dossier lu par le ContentProvider Android que WhatsApp interroge.
  static Future<String> stickerDirPath() async {
    if (supported) {
      final p = await _channel.invokeMethod<String>('getStickerDir');
      if (p != null) return p;
    }
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/sticker_data');
    await dir.create(recursive: true);
    return dir.path;
  }

  static Future<List<WhatsAppTarget>> installedApps() async {
    if (!supported) return const [];
    final list = await _channel.invokeListMethod<String>('getWhatsAppApps') ?? const [];
    return list.map(WhatsAppTarget.fromPackage).whereType<WhatsAppTarget>().toList();
  }

  static Future<bool> isInstalled() async => (await installedApps()).isNotEmpty;

  /// Interroge le provider `sticker_whitelist_check` de chaque WhatsApp installé.
  static Future<PackWhatsAppStatus> packStatus(String identifier) async {
    if (!supported) return PackWhatsAppStatus.empty;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'getPackStatus',
        {'id': identifier},
      );
      final map = <WhatsAppTarget, bool>{};
      res?.forEach((k, v) {
        final t = WhatsAppTarget.fromPackage(k);
        if (t != null) map[t] = v == true;
      });
      return PackWhatsAppStatus(map);
    } on PlatformException {
      return PackWhatsAppStatus.empty;
    }
  }

  /// Déclenche l'écran WhatsApp « Ajouter ce pack ? ».
  /// [target] null : sélecteur système si WhatsApp et WhatsApp Business sont installés.
  static Future<AddPackResult> addPack({
    required String identifier,
    required String name,
    WhatsAppTarget? target,
  }) async {
    final res = await _channel.invokeMapMethod<String, dynamic>(
      'addStickerPack',
      {'id': identifier, 'name': name, 'package': target?.packageName},
    );
    return AddPackResult(
      added: res?['added'] == true,
      error: res?['error'] as String?,
    );
  }

  /// Prévient WhatsApp que les métadonnées ont changé (nouveau sticker, icône…).
  static Future<void> notifyPacksChanged() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('notifyPacksChanged');
    } on PlatformException {
      // non bloquant
    }
  }

  /// Ouvre directement WhatsApp (sélection de la discussion) avec les fichiers.
  /// Renvoie false si l'appli cible est introuvable.
  static Future<bool> shareToWhatsApp({
    required List<String> paths,
    required String mimeType,
    WhatsAppTarget? target,
  }) async {
    if (!supported) return false;
    final ok = await _channel.invokeMethod<bool>('shareToWhatsApp', {
      'paths': paths,
      'mime': mimeType,
      'package': target?.packageName,
    });
    return ok ?? false;
  }

  /// Ouvre WhatsApp (ou Business) sur son écran d'accueil.
  static Future<bool> openApp(WhatsAppTarget target) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('openApp', {'package': target.packageName}) ??
          false;
    } on PlatformException {
      return false;
    }
  }

  /// Détourage IA (ML Kit Subject Segmentation) : renvoie un PNG au fond
  /// transparent, ou null si le modèle n'est pas disponible sur l'appareil.
  static Future<Uint8List?> segmentSubject(Uint8List png) async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<Uint8List>('segmentSubject', {'bytes': png});
    } on PlatformException {
      return null;
    }
  }

  /// Récupère durée et dimensions d'une vidéo locale (Android MediaMetadataRetriever).
  static Future<VideoInfo> getVideoInfo(String path) async {
    final res = await _channel.invokeMapMethod<String, dynamic>(
      'getVideoInfo',
      {'path': path},
    );
    return VideoInfo(
      durationMs: (res?['durationMs'] as num?)?.toInt() ?? 0,
      width: (res?['width'] as num?)?.toInt() ?? 0,
      height: (res?['height'] as num?)?.toInt() ?? 0,
      rotation: (res?['rotation'] as num?)?.toInt() ?? 0,
    );
  }

  /// Images JPEG de la vidéo aux instants [timesMs] (croissants).
  ///
  /// Par défaut : l'image exacte de chaque instant, décodée en un seul passage.
  /// [keyframes] : image clé la plus proche, très rapide mais approximative
  /// (vignettes d'une longue vidéo).
  static Future<List<Uint8List>> extractVideoFrames({
    required String path,
    required List<int> timesMs,
    int maxSize = 512,
    int quality = 90,
    bool keyframes = false,
  }) async {
    final res = await _channel.invokeListMethod<Uint8List>(
      'extractVideoFrames',
      {
        'path': path,
        'times': timesMs,
        'maxSize': maxSize,
        'quality': quality,
        'keyframes': keyframes,
      },
    );
    return res ?? <Uint8List>[];
  }

  /// Extrait la piste audio d'une vidéo entre [startMs] et [endMs] en .m4a.
  static Future<String?> extractVideoAudio({
    required String path,
    required int startMs,
    required int endMs,
  }) async {
    if (!supported) return null;
    return _channel.invokeMethod<String>('extractVideoAudio', {
      'path': path,
      'startMs': startMs,
      'endMs': endMs,
    });
  }
}
