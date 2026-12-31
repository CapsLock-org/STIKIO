import '../l10n/locale_controller.dart';

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../widgets/video_trim_sheet.dart';
import 'ios_whatsapp.dart';
import 'sticker_renderer.dart';
import 'whatsapp_service.dart';

/// Passage d'une vidéo locale.
class VideoClip {
  const VideoClip({
    required this.path,
    required this.startMs,
    required this.endMs,
  });

  final String path;
  final int startMs;
  final int endMs;
}

/// Média prêt pour le studio : une photo, ou les images d'une vidéo / d'un GIF.
class StickerSource {
  const StickerSource({
    required this.frames,
    this.frameDurationMs = 100,
    this.audioPath,
    this.isPhoto = false,
    this.video,
  });

  final List<ui.Image> frames;
  final int frameDurationMs;

  /// Son de la vidéo (même passage que les images).
  final String? audioPath;

  /// Photo fixe : le studio la détoure tout de suite, comme WhatsApp.
  final bool isPhoto;

  /// Vidéo d'origine et passage gardé : le studio peut le recouper.
  final VideoClip? video;

  bool get animated => frames.length > 1;
}

/// Parcours d'import calqué sur « Créer un sticker » de WhatsApp :
/// une seule galerie (photos, vidéos, GIF), puis « Couper » pour une vidéo.
class MediaImport {
  MediaImport._();

  static final ImagePicker _picker = ImagePicker();

  static const _videoExtensions = [
    '.mp4',
    '.mov',
    '.3gp',
    '.webm',
    '.mkv',
    '.m4v',
    '.avi',
  ];

  static bool isVideo(String path, {String? mimeType}) {
    if (mimeType != null && mimeType.isNotEmpty) {
      return mimeType.startsWith('video/');
    }
    final p = path.toLowerCase();
    return _videoExtensions.any(p.endsWith);
  }

  /// Galerie unique. Null si l'utilisateur annule.
  static Future<StickerSource?> fromGallery(BuildContext context) async {
    // Sans maxWidth : image_picker ré-encoderait un GIF en image fixe.
    final x = await _picker.pickMedia();
    if (x == null || !context.mounted) return null;
    if (isVideo(x.path, mimeType: x.mimeType)) {
      return fromVideo(context, x.path);
    }
    final bytes = await x.readAsBytes();
    await discardPicked(x.path);
    return fromImageBytes(bytes);
  }

  /// Galerie filtrée : vidéos seulement.
  static Future<StickerSource?> fromVideoGallery(BuildContext context) async {
    final x = await _picker.pickVideo(source: ImageSource.gallery);
    if (x == null || !context.mounted) return null;
    return fromVideo(context, x.path);
  }

  /// Vidéo de la galerie, copiée dans le cache (à supprimer ensuite avec
  /// [discardPicked]). Null si l'utilisateur annule. [onCopying] : la galerie
  /// est refermée, mais la copie d'une grosse vidéo n'est pas finie.
  static Future<String?> pickVideoFile({VoidCallback? onCopying}) async {
    Timer? copying;
    final life = AppLifecycleListener(
      // Une annulation répond avant ce délai : rien ne s'affiche.
      onResume: () => copying ??= Timer(
        const Duration(milliseconds: 300),
        () => onCopying?.call(),
      ),
    );
    try {
      return (await _picker.pickVideo(source: ImageSource.gallery))?.path;
    } finally {
      copying?.cancel();
      life.dispose();
    }
  }

  static Future<StickerSource?> fromCamera() async {
    final x = await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (x == null) return null;
    final bytes = await x.readAsBytes();
    await discardPicked(x.path);
    return fromImageBytes(bytes);
  }

  /// Écran « Couper » puis images + son du passage choisi.
  /// Annulé : la copie faite par le sélecteur est supprimée ([discardOnCancel]).
  static Future<StickerSource?> fromVideo(
    BuildContext context,
    String path, {
    int? startMs,
    int? endMs,
    bool discardOnCancel = true,
  }) async {
    if (!WhatsAppService.supported && !IosWhatsApp.supported) {
      throw UnsupportedError(tr.videoAndroidOnlyShort);
    }
    final res = await Navigator.of(context).push<VideoTrimResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VideoTrimDialog(
          videoPath: path,
          initialStartMs: startMs,
          initialEndMs: endMs,
        ),
      ),
    );
    if (res == null || res.frames.isEmpty) {
      if (discardOnCancel) await discardPicked(path);
      return null;
    }
    return StickerSource(
      frames: res.frames,
      frameDurationMs: res.frameDurationMs,
      audioPath: res.audioPath,
      video: VideoClip(path: path, startMs: res.startMs, endMs: res.endMs),
    );
  }

  /// Rouvre « Couper » sur le passage déjà choisi (depuis le studio).
  static Future<StickerSource?> retrim(BuildContext context, VideoClip clip) =>
      fromVideo(
        context,
        clip.path,
        startMs: clip.startMs,
        endMs: clip.endMs,
        discardOnCancel: false,
      );

  /// Supprime la copie qu'image_picker a faite dans le cache de l'appli
  /// (une vidéo de galerie y est copiée en entier). Ne touche jamais un
  /// fichier hors de ce cache.
  static Future<void> discardPicked(String? path) async {
    if (path == null ||
        path.isEmpty ||
        path.split(Platform.pathSeparator).contains('..')) {
      return;
    }
    try {
      final cache = Directory((await getTemporaryDirectory()).path)
          .absolute
          .path;
      final prefix = cache.endsWith(Platform.pathSeparator)
          ? cache
          : '$cache${Platform.pathSeparator}';
      if (!path.startsWith(prefix)) return;
      final file = File(path);
      if (await file.exists()) await file.delete();
      // image_picker range chaque copie dans un sous-dossier à usage unique.
      final dir = file.parent;
      if (dir.parent.absolute.path == cache &&
          await dir.exists() &&
          await dir.list().isEmpty) {
        await dir.delete();
      }
    } catch (_) {
      // Nettoyage au mieux : le système vide aussi le cache.
    }
  }

  static final RegExp _pickerDir = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
  static final RegExp _pickerFile = RegExp(
    r'^(scaled_|image_picker).*\.(jpe?g|png|webp|gif|heic)$',
  );

  /// Au démarrage : supprime les copies d'image_picker laissées en cache par
  /// une séance interrompue (dossiers nommés par un UUID, photos « scaled_ » /
  /// « image_picker »). Seulement au-delà de [olderThan], jamais ce qui sert.
  static Future<void> sweepPickerCache({
    Duration olderThan = const Duration(hours: 1),
  }) async {
    try {
      final cache = Directory((await getTemporaryDirectory()).path);
      final limit = DateTime.now().subtract(olderThan);
      await for (final e in cache.list(followLinks: false)) {
        final name = e.uri.pathSegments.lastWhere(
          (s) => s.isNotEmpty,
          orElse: () => '',
        );
        final match = e is Directory
            ? _pickerDir.hasMatch(name)
            : _pickerFile.hasMatch(name);
        if (!match) continue;
        if ((await e.stat()).modified.isAfter(limit)) continue;
        await e.delete(recursive: true);
      }
    } catch (_) {
      // Nettoyage au mieux.
    }
  }

  /// GIF / WebP animé (512 px) ou photo (gardée jusqu'à 1600 px pour zoomer).
  static Future<StickerSource> fromImageBytes(Uint8List bytes) async {
    final probe = await ui.instantiateImageCodec(bytes);
    final count = probe.frameCount;
    probe.dispose();
    if (count > 1) {
      final d = await StickerRenderer.decodeFrames(bytes);
      if (d.frames.length > 1) {
        return StickerSource(
          frames: d.frames,
          frameDurationMs: d.frameDurationMs,
        );
      }
    }
    return StickerSource(frames: [await decodeStill(bytes)], isPhoto: true);
  }

  /// Décodage complet (orientation EXIF appliquée par le moteur), puis
  /// réduction à [maxSide] : une taille cible au décodage déformerait une
  /// photo pivotée par EXIF sur certains moteurs.
  static Future<ui.Image> decodeStill(
    Uint8List bytes, {
    int maxSide = 1600,
  }) async {
    final img = await StickerRenderer.decode(bytes);
    final big = math.max(img.width, img.height);
    if (big <= maxSide) return img;
    final k = maxSide / big;
    final w = math.max(1, (img.width * k).round());
    final h = math.max(1, (img.height * k).round());
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final picture = rec.endRecording();
    try {
      return await picture.toImage(w, h);
    } finally {
      picture.dispose();
      img.dispose();
    }
  }
}
