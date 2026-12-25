import '../l10n/locale_controller.dart';

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'ios_sound.dart';

/// Effets de voix appliqués au son d'un sticker (rendu natif, voir SoundEngine.kt).
enum VoiceEffect {
  none(''),
  chipmunk('chipmunk'),
  giant('giant'),
  robot('robot'),
  echo('echo'),
  megaphone('megaphone'),
  reverse('reverse');

  const VoiceEffect(this.code);
  final String code;

  /// Nom affiché, dans la langue courante.
  String get label => switch (this) {
    none => tr.veNormal,
    chipmunk => tr.veChipmunk,
    giant => tr.veGiant,
    robot => tr.veRobot,
    echo => tr.veEcho,
    megaphone => tr.veMegaphone,
    reverse => tr.veReverse,
  };
}

class AudioAnalysis {
  const AudioAnalysis({required this.durationMs, required this.peaks});
  final int durationMs;

  /// Crêtes normalisées 0..1, une par barre de la forme d'onde.
  final List<double> peaks;
}

enum GallerySaveResult { saved, needsPermission, failed }

/// Pont vers le moteur son/vidéo natif (MediaCodec, sans FFmpeg).
class SoundEngine {
  static const MethodChannel _channel = MethodChannel(
    'com.sonsticker/whatsapp',
  );

  /// Découpe, effets et sons de pack (Android et iPhone).
  static bool get supported => Platform.isAndroid || IosSound.supported;

  /// Limites retenues pour les stickers sonores.
  static const int minSoundMs = 500;
  static const int recommendedSoundMs = 5000;
  static const int maxSoundMs = 10000;

  /// Durée annoncée par le fichier, sans le décoder : immédiat même pour une
  /// chanson, mais approximatif. 0 si elle manque, null si illisible.
  static Future<int?> probeDuration(String path) async {
    if (!supported) return null;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'analyzeAudio',
        {'path': path, 'probe': true},
      );
      return (res?['durationMs'] as num?)?.toInt() ?? 0;
    } on PlatformException {
      return null;
    }
  }

  /// Crêtes et durée réelle. Avec [durationMs], seul ce passage est décodé et
  /// ses crêtes ne sont pas normalisées (voir SoundWaveform).
  static Future<AudioAnalysis?> analyze(
    String path, {
    int buckets = 80,
    int startMs = 0,
    int durationMs = 0,
  }) async {
    if (!supported) return null;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'analyzeAudio',
        {
          'path': path,
          'buckets': buckets,
          if (durationMs > 0) ...{'startMs': startMs, 'durationMs': durationMs},
        },
      );
      if (res == null) return null;
      return AudioAnalysis(
        durationMs: (res['durationMs'] as num?)?.toInt() ?? 0,
        peaks: ((res['peaks'] as List?) ?? const [])
            .map((e) => (e as num).toDouble())
            .toList(),
      );
    } on PlatformException {
      return null;
    }
  }

  /// Découpe [startMs, startMs+durationMs], applique l'effet, le volume et le
  /// fondu, puis encode en AAC (.m4a). Renvoie le chemin du fichier produit.
  static Future<({String path, int durationMs})> process({
    required String input,
    required int startMs,
    required int durationMs,
    VoiceEffect effect = VoiceEffect.none,
    double gain = 1.0,
    bool normalize = false,
    int fadeOutMs = 120,
  }) async {
    final tmp = await getTemporaryDirectory();
    final out = '${tmp.path}/snd_${DateTime.now().microsecondsSinceEpoch}.m4a';
    if (IosSound.supported) {
      final ms = await IosSound.process(
        input: input,
        output: out,
        startMs: startMs,
        durationMs: durationMs.clamp(minSoundMs, maxSoundMs),
        effect: effect.code,
        gain: gain,
        normalize: normalize,
        fadeOutMs: fadeOutMs,
      );
      return (path: out, durationMs: ms);
    }
    final res = await _channel.invokeMapMethod<String, dynamic>(
      'processAudio',
      {
        'input': input,
        'output': out,
        'startMs': startMs,
        'durationMs': durationMs.clamp(minSoundMs, maxSoundMs),
        'effect': effect.code,
        'gain': gain,
        'normalize': normalize,
        'fadeOutMs': fadeOutMs,
      },
    );
    return (
      path: (res?['path'] as String?) ?? out,
      durationMs: (res?['durationMs'] as num?)?.toInt() ?? durationMs,
    );
  }

  // ------------------------------------------------------------ Vidéo MP4

  static Future<int> beginVideo({int width = 512, int height = 512}) async {
    final id = await _channel.invokeMethod<int>('videoBegin', {
      'width': width,
      'height': height,
    });
    if (id == null) throw StateError(tr.videoEncoderUnavailable);
    return id;
  }

  /// [rgba] : image opaque width×height×4 octets.
  static Future<void> addVideoFrame(
    int session,
    Uint8List rgba,
    int durationMs,
  ) {
    return _channel.invokeMethod<int>('videoAddFrame', {
      'session': session,
      'rgba': rgba,
      'durationMs': durationMs,
    });
  }

  /// Encode le MP4. La durée suit celle du son (bornée à [minDurationMs, maxDurationMs]),
  /// l'animation boucle pour la couvrir.
  static Future<({String path, int durationMs, bool hasAudio})> finishVideo(
    int session, {
    required String outputPath,
    String? audioPath,
    int minDurationMs = 1000,
    int maxDurationMs = maxSoundMs,
  }) async {
    final res = await _channel.invokeMapMethod<String, dynamic>('videoFinish', {
      'session': session,
      'output': outputPath,
      'audioPath': audioPath,
      'minDurationMs': minDurationMs,
      'maxDurationMs': maxDurationMs,
    });
    return (
      path: (res?['path'] as String?) ?? outputPath,
      durationMs: (res?['durationMs'] as num?)?.toInt() ?? 0,
      hasAudio: res?['hasAudio'] == true,
    );
  }

  static Future<void> cancelVideo(int session) async {
    try {
      await _channel.invokeMethod<void>('videoCancel', {'session': session});
    } on PlatformException {
      // rien à nettoyer
    }
  }

  /// Copie la vidéo dans Films/Stikio (visible par le sélecteur de WhatsApp).
  static Future<GallerySaveResult> saveVideoToGallery(
    String path, {
    required String name,
  }) async {
    if (!Platform.isAndroid) return GallerySaveResult.failed;
    try {
      final r = await _channel.invokeMethod<String>('saveVideoToGallery', {
        'path': path,
        'name': name,
      });
      return switch (r) {
        'saved' => GallerySaveResult.saved,
        'permission' => GallerySaveResult.needsPermission,
        _ => GallerySaveResult.failed,
      };
    } on PlatformException {
      return GallerySaveResult.failed;
    }
  }
}
