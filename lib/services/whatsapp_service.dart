import '../l10n/locale_controller.dart';

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'ios_sound.dart';

class AddPackResult {
  const AddPackResult({
    required this.added,
    this.error,
    this.soundsServed = false,
  });
  final bool added;
  final String? error;

  /// Le pack a été présenté à WhatsApp avec des sons.
  final bool soundsServed;

  static const _localErrors = {
    'cancelled_or_failed',
    'whatsapp_not_installed',
    'already_in_progress',
    'already_added',
    'missing_id_or_name',
  };

  /// WhatsApp a lu le pack puis l'a refusé (et non une simple annulation).
  bool get rejectedByWhatsApp =>
      !added && error != null && !_localErrors.contains(error);

  /// Message lisible pour l'utilisateur à partir du code renvoyé par WhatsApp.
  String? get readableError {
    final e = error;
    if (e == null) return null;
    if (e == 'cancelled_or_failed') return null; // simple annulation
    if (e == 'whatsapp_not_installed') return tr.waErrNotInstalled;
    if (e == 'already_in_progress') return tr.waErrInProgress;
    if (e == 'already_added') return tr.waErrAlreadyAdded;
    // Refus à la validation (constaté : sticker trop lourd → «
    // handleStickerPackPreviewResult/failed »).
    if (e.contains('PreviewResult') || e.endsWith('failed')) {
      return tr.waErrPreview;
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
  consumer('com.whatsapp', 'WhatsApp', 'WhatsApp'),
  business('com.whatsapp.w4b', 'WhatsApp Business', 'Business');

  const WhatsAppTarget(this.packageName, this.label, this.shortLabel);
  final String packageName;
  final String label;

  /// Pour les boutons étroits (« Ajouter à Business »).
  final String shortLabel;

  static WhatsAppTarget? fromPackage(String p) {
    for (final t in values) {
      if (t.packageName == p) return t;
    }
    return null;
  }
}

/// Son d'un sticker converti au format des packs WhatsApp.
class PreparedSound {
  const PreparedSound({
    required this.path,
    required this.name,
    required this.durationMs,
    required this.bytes,
  });
  final String path;

  /// Nom de fichier déclaré à WhatsApp (ex. `snd_…opus`).
  final String name;
  final int durationMs;
  final int bytes;
}

/// Un sticker tel que WhatsApp le lit dans le provider : son déclaré et contrôlé.
class SoundCheck {
  const SoundCheck({
    required this.file,
    this.sound,
    this.error,
    this.durationMs = -1,
    this.bytes = 0,
    this.mime,
  });
  final String? file;
  final String? sound;

  /// null si WhatsApp accepterait le son.
  final String? error;
  final int durationMs;
  final int bytes;
  final String? mime;

  bool get declared => sound != null;
  bool get ok => declared && error == null;
}

/// Sons des packs dans une appli WhatsApp installée.
class WhatsAppSoundInfo {
  const WhatsAppSoundInfo({
    required this.target,
    this.version,
    this.blocked = false,
    this.confirmed = false,
  });
  final WhatsAppTarget target;
  final String? version;

  /// Cette version a refusé un pack avec sons : Stikio ne les lui déclare plus.
  final bool blocked;

  /// Cette version a accepté un pack avec sons.
  final bool confirmed;

  bool get versionSupportsSounds =>
      confirmed || WhatsAppService.versionSupportsSounds(version, target);

  /// Les stickers sonores des packs Stikio y gardent leur son.
  bool get playsPackSounds => versionSupportsSounds && !blocked;
}

/// État d'un pack dans chaque WhatsApp installé.
class PackWhatsAppStatus {
  const PackWhatsAppStatus(this.addedIn, {this.unknown = const {}});

  /// Clé = appli installée, valeur = pack déjà ajouté dans cette appli.
  final Map<WhatsAppTarget, bool> addedIn;

  /// Applis installées qui n'ont pas répondu (mise à jour en cours…) : le pack
  /// y est peut-être déjà.
  final Set<WhatsAppTarget> unknown;

  static const empty = PackWhatsAppStatus({});

  bool get anyInstalled => addedIn.isNotEmpty;
  bool get addedSomewhere => addedIn.values.any((v) => v);
  bool get addedEverywhere =>
      addedIn.isNotEmpty && addedIn.values.every((v) => v);
  List<WhatsAppTarget> get missingIn =>
      addedIn.entries.where((e) => !e.value).map((e) => e.key).toList();
}

/// Pont Flutter <-> Android (voir MainActivity.kt).
class WhatsAppService {
  static const MethodChannel _channel = MethodChannel(
    'com.sonsticker/whatsapp',
  );

  /// Tests : force la présence du canal Android.
  @visibleForTesting
  static bool? debugSupported;

  static bool get supported => debugSupported ?? Platform.isAndroid;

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
    final list =
        await _channel.invokeListMethod<String>('getWhatsAppApps') ?? const [];
    return list
        .map(WhatsAppTarget.fromPackage)
        .whereType<WhatsAppTarget>()
        .toList();
  }

  static Future<bool> isInstalled() async => (await installedApps()).isNotEmpty;

  static final Map<WhatsAppTarget, Uint8List> _icons = {};

  /// Logos des applis, tels que le téléphone les affiche (PNG de [size] px de
  /// côté), gardés en mémoire. Une appli sans logo lisible n'y figure pas.
  static Future<Map<WhatsAppTarget, Uint8List>> appIcons(
    Iterable<WhatsAppTarget> targets, {
    required int size,
  }) async {
    final out = <WhatsAppTarget, Uint8List>{};
    if (!supported) return out;
    for (final t in targets) {
      var png = _icons[t];
      if (png == null) {
        try {
          png = await _channel.invokeMethod<Uint8List>('getAppIcon', {
            'package': t.packageName,
            'size': size,
          });
        } on Exception {
          png = null; // ancien build sans la méthode, appli désinstallée…
        }
        if (png != null) _icons[t] = png;
      }
      if (png != null) out[t] = png;
    }
    return out;
  }

  /// Interroge le provider `sticker_whitelist_check` de chaque WhatsApp installé.
  static Future<PackWhatsAppStatus> packStatus(String identifier) async {
    if (!supported) return PackWhatsAppStatus.empty;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'getPackStatus',
        {'id': identifier},
      );
      final map = <WhatsAppTarget, bool>{};
      final unknown = <WhatsAppTarget>{};
      res?.forEach((k, v) {
        final t = WhatsAppTarget.fromPackage(k);
        if (t == null) return;
        if (v is bool) {
          map[t] = v;
        } else {
          unknown.add(t);
        }
      });
      return PackWhatsAppStatus(map, unknown: unknown);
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
      soundsServed: res?['soundsServed'] == true,
    );
  }

  // ---------------------------------------------------------------------------
  // Sons des stickers dans les packs (WhatsApp/stickers « Sticker sounds »)
  // ---------------------------------------------------------------------------

  /// Première version de WhatsApp Android qui lit les sons des packs.
  static const String minSoundVersion = '2.26.48.10';

  /// Avant elle, Business refuse les packs avec sons (WhatsApp/stickers#1185).
  /// Même valeur dans WaSound.kt.
  static const String minBusinessSoundVersion = '2.26.49.71';

  /// [version] (ex. « 2.26.47.82 ») de [target] lit-elle les sons des packs ?
  static bool versionSupportsSounds(
    String? version, [
    WhatsAppTarget target = WhatsAppTarget.consumer,
  ]) {
    final a = _versionParts(version);
    final b = _versionParts(
      target == WhatsAppTarget.business
          ? minBusinessSoundVersion
          : minSoundVersion,
    )!;
    if (a == null) return false;
    for (var i = 0; i < b.length; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return true;
  }

  static List<int>? _versionParts(String? v) {
    if (v == null) return null;
    final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)(?:\.(\d+))?').firstMatch(v.trim());
    if (m == null) return null;
    return [for (var i = 1; i <= 4; i++) int.tryParse(m.group(i) ?? '') ?? 0];
  }

  /// Version de chaque WhatsApp installé et ce qu'il fait des sons.
  static Future<Map<WhatsAppTarget, WhatsAppSoundInfo>> soundInfo() async {
    if (!supported) return const {};
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'whatsAppSoundInfo',
      );
      final out = <WhatsAppTarget, WhatsAppSoundInfo>{};
      res?.forEach((k, v) {
        final t = WhatsAppTarget.fromPackage(k);
        if (t == null || v is! Map) return;
        out[t] = WhatsAppSoundInfo(
          target: t,
          version: v['version'] as String?,
          blocked: v['blocked'] == true,
          confirmed: v['confirmed'] == true,
        );
      });
      return out;
    } on PlatformException {
      return const {};
    }
  }

  /// Convertit [input] en son de pack WhatsApp : `[outputBase].opus`
  /// (ou `.m4a` sur Android 9 et moins). Null si impossible.
  static Future<PreparedSound?> prepareStickerSound({
    required String input,
    required String outputBase,
  }) async {
    if (IosSound.supported) {
      final r = await IosSound.prepare(input: input, outputBase: outputBase);
      return PreparedSound(
        path: r.path,
        name: r.path.split('/').last,
        durationMs: r.durationMs,
        bytes: r.bytes,
      );
    }
    if (!supported) return null;
    final res = await _channel.invokeMapMethod<String, dynamic>(
      'prepareStickerSound',
      {'input': input, 'outputBase': outputBase},
    );
    if (res == null) return null;
    return PreparedSound(
      path: res['path'] as String,
      name: res['name'] as String,
      durationMs: (res['durationMs'] as num?)?.toInt() ?? -1,
      bytes: (res['bytes'] as num?)?.toInt() ?? 0,
    );
  }

  /// Relit les sons du pack exactement comme WhatsApp (provider + contrôles).
  static Future<List<SoundCheck>> checkPackSounds(String identifier) async {
    if (!supported) return const [];
    try {
      final res = await _channel.invokeListMethod<dynamic>('checkPackSounds', {
        'id': identifier,
      });
      return [
        for (final e in res ?? const [])
          if (e is Map)
            SoundCheck(
              file: e['file'] as String?,
              sound: e['sound'] as String?,
              error: e['error'] as String?,
              durationMs: (e['durationMs'] as num?)?.toInt() ?? -1,
              bytes: (e['bytes'] as num?)?.toInt() ?? 0,
              mime: e['mime'] as String?,
            ),
      ];
    } on PlatformException {
      return const [];
    }
  }

  /// Coupe (ou rétablit) les sons pour la version installée de [target].
  static Future<void> setSoundsBlocked(
    WhatsAppTarget target,
    bool blocked,
  ) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('setStickerSoundsBlocked', {
        'package': target.packageName,
        'blocked': blocked,
      });
    } on PlatformException {
      // non bloquant
    }
  }

  /// Page Play Store de [target] (mise à jour).
  static Future<bool> openStore(WhatsAppTarget target) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('openStore', {
            'package': target.packageName,
          }) ??
          false;
    } on PlatformException {
      return false;
    }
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
      return await _channel.invokeMethod<bool>('openApp', {
            'package': target.packageName,
          }) ??
          false;
    } on PlatformException {
      return false;
    }
  }

  /// Le détourage automatique existe sur ce téléphone (absent de l'iPhone).
  static bool get canCutOut => supported;

  /// Détourage IA (ML Kit Subject Segmentation) : renvoie un PNG au fond
  /// transparent, ou null si le modèle n'est pas disponible sur l'appareil.
  static Future<Uint8List?> segmentSubject(Uint8List png) async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<Uint8List>('segmentSubject', {
        'bytes': png,
      });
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

  /// Tout le son d'une vidéo, en .m4a. Null si elle est muette (ou si sa piste
  /// son ne peut pas aller dans un .m4a).
  static Future<String?> extractVideoSound(String path) => IosSound.supported
      ? IosSound.extractAll(path)
      : extractVideoAudio(
          path: path,
          startMs: 0,
          endMs: const Duration(days: 1).inMilliseconds,
        );

  /// Extrait la piste audio d'une vidéo entre [startMs] et [endMs] en .m4a.
  static Future<String?> extractVideoAudio({
    required String path,
    required int startMs,
    required int endMs,
  }) async {
    if (IosSound.supported) {
      return IosSound.extractClip(path: path, startMs: startMs, endMs: endMs);
    }
    if (!supported) return null;
    return _channel.invokeMethod<String>('extractVideoAudio', {
      'path': path,
      'startMs': startMs,
      'endMs': endMs,
    });
  }
}
