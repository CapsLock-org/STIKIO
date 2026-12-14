import '../l10n/locale_controller.dart';

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

import '../theme/stikio_theme.dart';
import 'sound_engine.dart';
import 'sticker_renderer.dart';

/// Fabrique la vidéo MP4 (512×512, H.264 + AAC) d'un sticker sonore.
///
/// Depuis WhatsApp 2.26.48.10, les packs Stikio portent eux-mêmes le son
/// (colonne `sticker_sound_file_name`, voir WaSound.kt). Cette vidéo reste le
/// recours pour les versions plus anciennes et celles qui refusent les sons
/// (WhatsApp Business 2.26.48.77) : l'éditeur « Créer un sticker » de WhatsApp
/// en fait un sticker sonore en gardant le son d'origine. Stikio lui prépare
/// la vidéo parfaite : sticker centré, animation en boucle et son découpé à la
/// bonne longueur.
class SoundStickerExporter {
  static const int side = 512;

  /// Fonds proposés (le MP4 ne gère pas la transparence).
  static const List<Color> backgrounds = [
    StikioColors.white,
    StikioColors.encre,
    StikioColors.violet,
    StikioColors.soleil,
    StikioColors.lavande,
    Color(0xFF25D366), // vert « discussion »
  ];

  /// Marge autour du sticker : WhatsApp recadre parfois les bords.
  static const double padding = 28;

  static Future<({String path, int durationMs})> buildMp4({
    required Uint8List stickerBytes,
    required String audioPath,
    required Color background,
    void Function(double progress)? onProgress,
  }) async {
    final decoded = await StickerRenderer.decodeFrames(
      stickerBytes,
      maxFrames: 120,
      maxSide: side,
    );
    if (decoded.frames.isEmpty) {
      throw StateError(tr.stickerUnreadable);
    }
    final frameMs = decoded.frames.length == 1 ? 1000 : decoded.frameDurationMs;
    final session = await SoundEngine.beginVideo(width: side, height: side);
    try {
      for (var i = 0; i < decoded.frames.length; i++) {
        final rgba = await composeFrame(decoded.frames[i], background);
        await SoundEngine.addVideoFrame(session, rgba, frameMs);
        onProgress?.call(0.75 * (i + 1) / decoded.frames.length);
      }
      final tmp = await getTemporaryDirectory();
      final out =
          '${tmp.path}/Stikio_son_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final r = await SoundEngine.finishVideo(
        session,
        outputPath: out,
        audioPath: audioPath,
      );
      onProgress?.call(1);
      return (path: r.path, durationMs: r.durationMs);
    } catch (_) {
      await SoundEngine.cancelVideo(session);
      rethrow;
    } finally {
      for (final f in decoded.frames) {
        f.dispose();
      }
    }
  }

  /// Image opaque side×side (RGBA) : fond + sticker centré.
  static Future<Uint8List> composeFrame(
    ui.Image frame,
    Color background,
  ) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
      Paint()..color = background.withValues(alpha: 1),
    );
    final box = Rect.fromLTWH(
      padding,
      padding,
      side - 2 * padding,
      side - 2 * padding,
    );
    final fitted = applyBoxFit(
      BoxFit.contain,
      Size(frame.width.toDouble(), frame.height.toDouble()),
      box.size,
    );
    final dst = Alignment.center.inscribe(fitted.destination, box);
    canvas.drawImageRect(
      frame,
      Rect.fromLTWH(0, 0, frame.width.toDouble(), frame.height.toDouble()),
      dst,
      Paint()..filterQuality = FilterQuality.high,
    );
    final image = await recorder.endRecording().toImage(side, side);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return data!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }
}
