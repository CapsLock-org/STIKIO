import '../l10n/locale_controller.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';

import 'sticker_renderer.dart';

/// Assemble des images WebP individuelles en un WebP animé conforme aux
/// spécifications WhatsApp (512x512, 500 Ko max, boucle infinie).
class WebpAnimator {
  static const int maxAnimatedBytes = 500 * 1024;

  /// Vérifie si un fichier WebP contient déjà un chunk ANIM.
  static bool isAnimatedWebp(Uint8List bytes) {
    if (bytes.length < 16) return false;
    var offset = 12;
    while (offset + 8 <= bytes.length) {
      final tag = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final size = _readUint32LE(bytes, offset + 4);
      if (tag == 'ANIM' || tag == 'ANMF') return true;
      offset += 8 + size + (size.isOdd ? 1 : 0);
    }
    return false;
  }

  /// Convertit un WebP statique en WebP animé (2 frames de 500 ms) pour
  /// rester compatible si le pack contient des stickers animés.
  static Uint8List wrapStaticAsAnimated(
    Uint8List staticWebp, {
    int width = 512,
    int height = 512,
  }) {
    if (isAnimatedWebp(staticWebp)) return staticWebp;
    return muxFrames(
      [staticWebp, staticWebp],
      frameDurationMs: 500,
      width: width,
      height: height,
    );
  }

  /// Reconstruit un WebP statique à partir de la 1re frame d'un WebP animé
  /// (inverse de [wrapStaticAsAnimated]). Renvoie l'entrée si déjà statique.
  static Uint8List unwrapFirstFrame(Uint8List bytes) {
    if (!isAnimatedWebp(bytes)) return bytes;
    final info = WebpInfo.parse(bytes);
    var offset = 12;
    while (offset + 8 <= bytes.length) {
      final tag = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final size = _readUint32LE(bytes, offset + 4);
      final dataStart = offset + 8;
      if (tag == 'ANMF') {
        // 16 octets d'en-tête ANMF, puis les sous-chunks ALPH / VP8 / VP8L.
        final frame = bytes.sublist(dataStart + 16, dataStart + size);
        Uint8List? alph;
        Uint8List? image;
        String? imageTag;
        var o = 0;
        while (o + 8 <= frame.length) {
          final t = String.fromCharCodes(frame.sublist(o, o + 4));
          final sz = _readUint32LE(frame, o + 4);
          final end = (o + 8 + sz).clamp(0, frame.length);
          final payload = frame.sublist(o + 8, end);
          if (t == 'ALPH') alph = payload;
          if (t == 'VP8 ' || t == 'VP8L') {
            image = payload;
            imageTag = t;
          }
          o = o + 8 + sz + (sz.isOdd ? 1 : 0);
        }
        if (image == null || imageTag == null) return bytes;
        final body = BytesBuilder(copy: false);
        if (alph != null) {
          final vp8x = Uint8List(10);
          vp8x[0] = 0x10; // alpha
          _writeUint24LE(vp8x, 4, info.width - 1);
          _writeUint24LE(vp8x, 7, info.height - 1);
          _writeChunk(body, 'VP8X', vp8x);
          _writeChunk(body, 'ALPH', alph);
        }
        _writeChunk(body, imageTag, image);
        final b = body.toBytes();
        final riff = BytesBuilder(copy: false)..add('RIFF'.codeUnits);
        final sizeBytes = Uint8List(4);
        _writeUint32LE(sizeBytes, 0, 4 + b.length);
        riff
          ..add(sizeBytes)
          ..add('WEBP'.codeUnits)
          ..add(b);
        return riff.toBytes();
      }
      offset = dataStart + size + (size.isOdd ? 1 : 0);
    }
    return bytes;
  }

  /// Compresse une liste de frames PNG en WebP animé de moins de [maxBytes].
  ///
  /// Limite vérifiée sur WhatsApp Business 2.26.47 : un animé de 628 Ko est
  /// refusé, le même à 398 Ko passe. Ordre des replis : qualité, puis image
  /// adoucie, puis une image sur deux (ou trois) en gardant la même durée.
  static Future<Uint8List> encodeAnimatedFromPngs(
    List<Uint8List> framePngs, {
    required int frameDurationMs,
    int size = 512,
    int maxBytes = maxAnimatedBytes,
  }) async {
    if (framePngs.isEmpty) {
      throw Exception(tr.noFrameToAnimate);
    }

    Uint8List? lightest;
    Future<Uint8List?> attempt(
      List<Uint8List> pngs,
      int durationMs,
      int quality,
    ) async {
      final webpFrames = <Uint8List>[];
      for (final png in pngs) {
        webpFrames.add(
          await FlutterImageCompress.compressWithList(
            png,
            minWidth: size,
            minHeight: size,
            quality: quality,
            format: CompressFormat.webp,
          ),
        );
      }
      final muxed = muxFrames(
        webpFrames,
        frameDurationMs: durationMs.clamp(16, 10000),
        width: size,
        height: size,
      );
      if (lightest == null || muxed.length < lightest!.length) lightest = muxed;
      return muxed.length <= maxBytes ? muxed : null;
    }

    for (final quality in const [75, 55, 40, 28, 18]) {
      final out = await attempt(framePngs, frameDurationMs, quality);
      if (out != null) return out;
    }

    // Images très détaillées : on adoucit chaque image.
    final soft = <Uint8List>[
      for (final png in framePngs) await StickerRenderer.softenPng(png, 0.6),
    ];
    for (final quality in const [40, 20]) {
      final out = await attempt(soft, frameDurationMs, quality);
      if (out != null) return out;
    }

    // Dernier recours : moins d'images, chacune affichée plus longtemps.
    for (final stride in const [2, 3, 4]) {
      if (soft.length < stride * 2) break;
      final fewer = [for (var i = 0; i < soft.length; i += stride) soft[i]];
      // Même durée totale (jamais plus : WhatsApp refuse au-delà de 10 s).
      final ms = (frameDurationMs * soft.length) ~/ fewer.length;
      final out = await attempt(fewer, ms, 20);
      if (out != null) return out;
    }
    return lightest!;
  }

  /// Assemble des WebP individuels en un conteneur RIFF WEBP animé (VP8X + ANIM + ANMF).
  static Uint8List muxFrames(
    List<Uint8List> webpFrames, {
    required int frameDurationMs,
    int width = 512,
    int height = 512,
  }) {
    final framePayloads = <Uint8List>[];
    var hasAlpha = false;

    for (final frame in webpFrames) {
      final extracted = _extractFrameChunks(frame);
      if (extracted.hasAlpha) hasAlpha = true;
      framePayloads.add(extracted.bytes);
    }

    final out = BytesBuilder(copy: false);

    // 1. VP8X (10 octets de payload)
    final vp8x = Uint8List(10);
    vp8x[0] = 0x02 | (hasAlpha ? 0x10 : 0x00); // Animation (+ Alpha)
    _writeUint24LE(vp8x, 4, width - 1);
    _writeUint24LE(vp8x, 7, height - 1);
    _writeChunk(out, 'VP8X', vp8x);

    // 2. ANIM (6 octets : BGRA = 0, loopCount = 0 infini)
    final anim = Uint8List(6);
    _writeChunk(out, 'ANIM', anim);

    // 3. ANMF pour chaque frame
    final dur = frameDurationMs.clamp(10, 0xFFFFFF);
    for (final payload in framePayloads) {
      final header = Uint8List(16);
      // X=0, Y=0
      _writeUint24LE(header, 6, width - 1);
      _writeUint24LE(header, 9, height - 1);
      _writeUint24LE(header, 12, dur);
      // Bit 0 (1 = do not blend) + Bit 1 (1 = dispose to background) => 0x03
      header[15] = 0x03;

      final anmfBody = BytesBuilder(copy: false)
        ..add(header)
        ..add(payload);
      _writeChunk(out, 'ANMF', anmfBody.toBytes());
    }

    final bodyBytes = out.toBytes();
    final riff = BytesBuilder(copy: false);
    riff.add('RIFF'.codeUnits);
    final riffSize = Uint8List(4);
    _writeUint32LE(riffSize, 0, 4 + bodyBytes.length);
    riff.add(riffSize);
    riff.add('WEBP'.codeUnits);
    riff.add(bodyBytes);
    return riff.toBytes();
  }

  static ({Uint8List bytes, bool hasAlpha}) _extractFrameChunks(
    Uint8List webp,
  ) {
    if (webp.length < 12) {
      throw Exception('Frame WebP invalide.');
    }
    final out = BytesBuilder(copy: false);
    var hasAlpha = false;
    var offset = 12;

    while (offset + 8 <= webp.length) {
      final tag = String.fromCharCodes(webp.sublist(offset, offset + 4));
      final size = _readUint32LE(webp, offset + 4);
      final dataStart = offset + 8;
      final dataEnd = (dataStart + size).clamp(0, webp.length);
      final chunkData = webp.sublist(dataStart, dataEnd);

      if (tag == 'ALPH') {
        hasAlpha = true;
        _writeChunk(out, tag, chunkData);
      } else if (tag == 'VP8 ' || tag == 'VP8L') {
        if (tag == 'VP8L') hasAlpha = true;
        _writeChunk(out, tag, chunkData);
      }

      offset = dataStart + size + (size.isOdd ? 1 : 0);
    }

    return (bytes: out.toBytes(), hasAlpha: hasAlpha);
  }

  /// Le même fichier sans EXIF ni XMP : WhatsApp y inscrit le pack d'origine
  /// d'un sticker, qui n'a plus de sens dans un pack Stikio. Les pixels ne
  /// changent pas ; un fichier mal formé est rendu tel quel.
  static Uint8List stripMetadata(Uint8List bytes) {
    if (bytes.length < 30 || String.fromCharCodes(bytes, 12, 16) != 'VP8X') {
      return bytes; // sans VP8X, pas de métadonnées possibles
    }
    final body = BytesBuilder(copy: false);
    var offset = 12;
    while (offset + 8 <= bytes.length) {
      final tag = String.fromCharCodes(bytes, offset, offset + 4);
      final size = _readUint32LE(bytes, offset + 4);
      final start = offset + 8;
      if (start + size > bytes.length) return bytes;
      if (tag != 'EXIF' && tag != 'XMP ') {
        final data = bytes.sublist(start, start + size);
        if (tag == 'VP8X') data[0] &= ~0x0C; // drapeaux EXIF et XMP
        _writeChunk(body, tag, data);
      }
      offset = start + size + (size.isOdd ? 1 : 0);
    }
    final b = body.toBytes();
    final size = Uint8List(4);
    _writeUint32LE(size, 0, 4 + b.length);
    return (BytesBuilder(copy: false)
          ..add('RIFF'.codeUnits)
          ..add(size)
          ..add('WEBP'.codeUnits)
          ..add(b))
        .toBytes();
  }

  /// Emojis associés au sticker, que WhatsApp inscrit en JSON dans l'EXIF.
  static List<String> emojisOf(Uint8List bytes) {
    final list = _whatsAppTags(bytes)['emojis'];
    return [
      if (list is List)
        for (final e in list)
          if (e is String && e.trim().isNotEmpty) e.trim(),
    ];
  }

  /// Le sticker a un son dans WhatsApp. Le fichier n'en porte que l'empreinte.
  static bool hasWhatsAppSound(Uint8List bytes) {
    final hash = _whatsAppTags(bytes)['sound-sha256'];
    return hash is String && hash.isNotEmpty;
  }

  /// JSON que WhatsApp range dans l'EXIF, vide s'il n'y en a pas.
  static Map<String, Object?> _whatsAppTags(Uint8List bytes) {
    var offset = 12;
    while (offset + 8 <= bytes.length) {
      final tag = String.fromCharCodes(bytes, offset, offset + 4);
      final size = _readUint32LE(bytes, offset + 4);
      final start = offset + 8;
      if (tag == 'EXIF' && start + size <= bytes.length) {
        try {
          final text = utf8.decode(
            bytes.sublist(start, start + size),
            allowMalformed: true,
          );
          final json = jsonDecode(
            text.substring(text.indexOf('{'), text.lastIndexOf('}') + 1),
          );
          return json is Map<String, Object?> ? json : const {};
        } catch (_) {
          return const {}; // EXIF d'une photo, pas de WhatsApp
        }
      }
      offset = start + size + (size.isOdd ? 1 : 0);
    }
    return const {};
  }

  static void _writeChunk(BytesBuilder out, String tag, Uint8List payload) {
    out.add(tag.codeUnits);
    final lenBytes = Uint8List(4);
    _writeUint32LE(lenBytes, 0, payload.length);
    out.add(lenBytes);
    out.add(payload);
    if (payload.length.isOdd) out.addByte(0);
  }

  static int _readUint32LE(Uint8List b, int offset) =>
      b[offset] |
      (b[offset + 1] << 8) |
      (b[offset + 2] << 16) |
      (b[offset + 3] << 24);

  static void _writeUint32LE(Uint8List b, int offset, int v) {
    b[offset] = v & 0xFF;
    b[offset + 1] = (v >> 8) & 0xFF;
    b[offset + 2] = (v >> 16) & 0xFF;
    b[offset + 3] = (v >> 24) & 0xFF;
  }

  static void _writeUint24LE(Uint8List b, int offset, int v) {
    b[offset] = v & 0xFF;
    b[offset + 1] = (v >> 8) & 0xFF;
    b[offset + 2] = (v >> 16) & 0xFF;
  }
}

/// Lecture rapide de l'en-tête d'un WebP (dimensions, animation, durées)
/// sans décoder les pixels. Sert au validateur WhatsApp.
class WebpInfo {
  const WebpInfo({
    required this.valid,
    required this.width,
    required this.height,
    required this.animated,
    required this.frameDurationsMs,
  });

  final bool valid;
  final int width;
  final int height;
  final bool animated;
  final List<int> frameDurationsMs;

  /// Format d'un sticker WhatsApp (une photo en WebP a d'autres dimensions).
  bool get isSticker => valid && width == 512 && height == 512;

  int get totalDurationMs => frameDurationsMs.fold(0, (a, b) => a + b);
  int get minFrameDurationMs => frameDurationsMs.isEmpty
      ? 0
      : frameDurationsMs.reduce((a, b) => a < b ? a : b);

  static const invalid = WebpInfo(
    valid: false,
    width: 0,
    height: 0,
    animated: false,
    frameDurationsMs: [],
  );

  static WebpInfo parse(Uint8List b) {
    if (b.length < 30) return invalid;
    if (String.fromCharCodes(b.sublist(0, 4)) != 'RIFF' ||
        String.fromCharCodes(b.sublist(8, 12)) != 'WEBP') {
      return invalid;
    }
    var width = 0;
    var height = 0;
    var animated = false;
    final durations = <int>[];
    var offset = 12;
    while (offset + 8 <= b.length) {
      final tag = String.fromCharCodes(b.sublist(offset, offset + 4));
      final size = WebpAnimator._readUint32LE(b, offset + 4);
      final d = offset + 8;
      if (d + size > b.length && tag != 'ANMF') break;
      switch (tag) {
        case 'VP8X':
          animated = (b[d] & 0x02) != 0;
          width = (b[d + 4] | (b[d + 5] << 8) | (b[d + 6] << 16)) + 1;
          height = (b[d + 7] | (b[d + 8] << 8) | (b[d + 9] << 16)) + 1;
        case 'VP8 ':
          if (width == 0 && size >= 10) {
            width = (b[d + 6] | (b[d + 7] << 8)) & 0x3FFF;
            height = (b[d + 8] | (b[d + 9] << 8)) & 0x3FFF;
          }
        case 'VP8L':
          if (width == 0 && size >= 5) {
            final bits =
                b[d + 1] |
                (b[d + 2] << 8) |
                (b[d + 3] << 16) |
                (b[d + 4] << 24);
            width = (bits & 0x3FFF) + 1;
            height = ((bits >> 14) & 0x3FFF) + 1;
          }
        case 'ANMF':
          if (d + 16 <= b.length) {
            durations.add(b[d + 12] | (b[d + 13] << 8) | (b[d + 14] << 16));
          }
      }
      offset = d + size + (size.isOdd ? 1 : 0);
    }
    return WebpInfo(
      valid: width > 0 && height > 0,
      width: width,
      height: height,
      animated: animated || durations.isNotEmpty,
      frameDurationsMs: durations,
    );
  }
}
