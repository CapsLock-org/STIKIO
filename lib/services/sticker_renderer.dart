import '../l10n/locale_controller.dart';

import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/sticker_draft.dart';
import '../theme/stikio_theme.dart';
import 'webp_animator.dart';
import 'whatsapp_service.dart';

/// Dessine le sticker complet (fond/forme, image + filtres + gomme, contour die-cut,
/// dessin, tampons emoji, textes) dans un carré 1:1.
/// Le même painter sert à l'aperçu temps réel et au rendu final 512x512 (WYSIWYG).
class StickerPainter extends CustomPainter {
  StickerPainter({
    this.image,
    this.scale = 1.0,
    this.offset = Offset.zero,
    this.rotation = 0.0,
    this.flipH = false,
    this.flipV = false,
    this.shape = StickerShape.none,
    this.backgroundColor,
    this.outlineWidth = 0.0,
    this.outlineColor = StikioColors.white,
    this.hasShadow = false,
    this.filter = StickerFilter.none,
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.eraserStrokes = const [],
    this.doodleStrokes = const [],
    this.stamps = const [],
    this.textLayers = const [],
    this.selectedLayerId,
    this.showGuides = false,
    this.restoreImage,
    this.motion = StickerMotion.none,
    this.motionT = 0.0,
  });

  final ui.Image? image;

  /// Image d'origine (avant détourage) utilisée par le pinceau « Restaurer ».
  final ui.Image? restoreImage;

  /// Animation globale et progression de la boucle [0..1).
  final StickerMotion motion;
  final double motionT;
  final double scale;
  final Offset offset;
  final double rotation;
  final bool flipH;
  final bool flipV;

  final StickerShape shape;
  final Color? backgroundColor;
  final double outlineWidth;
  final Color outlineColor;
  final bool hasShadow;

  final StickerFilter filter;
  final double brightness;
  final double contrast;

  final List<DoodleStroke> eraserStrokes;
  final List<DoodleStroke> doodleStrokes;
  final List<EmojiStamp> stamps;
  final List<StickerTextLayer> textLayers;

  /// Uniquement pour l'aperçu (null lors de l'export).
  final String? selectedLayerId;
  final bool showGuides;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final rect = Offset.zero & Size.square(side);
    canvas.save();
    canvas.clipRect(rect);
    canvas.save();
    _applyMotion(canvas, side);

    // 1. Rendu de la base (forme + image + gomme) dans un layer isolé
    // pour pouvoir appliquer le contour die-cut et l'ombre portée autour de la silhouette.
    final hasBaseContent = image != null || backgroundColor != null;
    if (hasBaseContent) {
      if (outlineWidth > 0 || hasShadow) {
        final scaledOutline = (outlineWidth / 512.0) * side;

        // Ombre portée
        if (hasShadow) {
          canvas.saveLayer(
            rect,
            Paint()
              ..imageFilter = ui.ImageFilter.compose(
                outer: ui.ImageFilter.blur(
                  sigmaX: side * 0.015,
                  sigmaY: side * 0.015,
                ),
                inner: scaledOutline > 0
                    ? ui.ImageFilter.dilate(
                        radiusX: scaledOutline,
                        radiusY: scaledOutline,
                      )
                    : ui.ImageFilter.blur(sigmaX: 0, sigmaY: 0),
              )
              ..colorFilter = ColorFilter.mode(
                StikioColors.encre.withValues(alpha: 0.28),
                BlendMode.srcIn,
              ),
          );
          canvas.translate(0, side * 0.014);
          _paintBaseShapeAndImage(canvas, side);
          canvas.restore();
        }

        // Contour die-cut (dilatation du canal alpha)
        if (scaledOutline > 0) {
          canvas.saveLayer(
            rect,
            Paint()
              ..imageFilter = ui.ImageFilter.dilate(
                radiusX: scaledOutline,
                radiusY: scaledOutline,
              )
              ..colorFilter = ColorFilter.mode(outlineColor, BlendMode.srcIn),
          );
          _paintBaseShapeAndImage(canvas, side);
          canvas.restore();
        }
      }

      // Contenu principal (forme + image)
      _paintBaseShapeAndImage(canvas, side);
    }

    // 2. Traits de dessin libre
    for (final stroke in doodleStrokes) {
      _paintStroke(canvas, side, stroke);
    }

    // 3. Tampons emoji
    for (final stamp in stamps) {
      _paintStamp(canvas, side, stamp);
    }

    // 4. Calques texte
    for (var i = 0; i < textLayers.length; i++) {
      final layer = textLayers[i];
      if (layer.text.trim().isEmpty) continue;
      _paintTextLayer(canvas, side, layer, i);
    }
    canvas.restore(); // fin de l'animation globale

    // 5. Guides de centrage (aperçu uniquement)
    if (showGuides) {
      final guidePaint = Paint()
        ..color = StikioColors.violet.withValues(alpha: 0.45)
        ..strokeWidth = 1;
      canvas.drawLine(Offset(side / 2, 0), Offset(side / 2, side), guidePaint);
      canvas.drawLine(Offset(0, side / 2), Offset(side, side / 2), guidePaint);
    }

    canvas.restore();
  }

  void _paintBaseShapeAndImage(Canvas canvas, double side) {
    final rect = Offset.zero & Size.square(side);
    final pad = outlineWidth > 0
        ? (outlineWidth / 512.0) * side + side * 0.015
        : 0.0;
    final hasMask = shape != StickerShape.none || backgroundColor != null;

    Path? clipPath;
    if (hasMask) {
      final effectiveShape = shape == StickerShape.none
          ? StickerShape.roundedRect
          : shape;
      clipPath = buildShapePath(effectiveShape, side, inset: pad);
    }

    canvas.save();
    if (clipPath != null) {
      canvas.clipPath(clipPath);
    }

    if (backgroundColor != null) {
      canvas.drawRect(rect, Paint()..color = backgroundColor!);
    }

    final img = image;
    if (img != null) {
      canvas.saveLayer(rect, Paint());
      _drawTransformedImage(canvas, side, img);

      // Gomme / restauration manuelles, dans l'ordre (sur l'image uniquement).
      final restoreSrc = restoreImage;
      for (final stroke in eraserStrokes) {
        if (stroke.isRestore) {
          if (restoreSrc == null) continue;
          canvas.saveLayer(rect, Paint());
          _paintStroke(canvas, side, stroke, maskOnly: true);
          canvas.saveLayer(rect, Paint()..blendMode = BlendMode.srcIn);
          _drawTransformedImage(canvas, side, restoreSrc);
          canvas.restore();
          canvas.restore();
        } else {
          _paintStroke(canvas, side, stroke, forceEraser: true);
        }
      }
      canvas.restore();
    }

    // Coin replié si forme Stikio avec fond uni
    if (shape == StickerShape.stikioFold && backgroundColor != null) {
      final inset = pad + side * 0.06;
      final inner = side - inset * 2;
      final foldSize = inner * 0.32;
      final right = inset + inner;
      final bottom = inset + inner;
      final foldPath = Path()
        ..moveTo(right, bottom - foldSize)
        ..lineTo(right - foldSize, bottom)
        ..lineTo(right - foldSize, bottom - foldSize)
        ..close();
      final foldColor = backgroundColor == StikioColors.soleil
          ? StikioColors.white
          : StikioColors.soleil;
      canvas.drawPath(foldPath, Paint()..color = foldColor);
    }

    canvas.restore();
  }

  /// Dessine [img] avec la transformation courante (zoom, position, rotation,
  /// miroirs) et les filtres de couleur.
  void _drawTransformedImage(Canvas canvas, double side, ui.Image img) {
    final iw = img.width.toDouble();
    final ih = img.height.toDouble();
    final s = math.min(side / iw, side / ih) * scale;
    final w = iw * s;
    final h = ih * s;

    canvas.save();
    final cx = side / 2 + offset.dx * side;
    final cy = side / 2 + offset.dy * side;
    canvas.translate(cx, cy);
    if (rotation != 0) canvas.rotate(rotation);
    if (flipH || flipV) canvas.scale(flipH ? -1 : 1, flipV ? -1 : 1);

    final imgPaint = Paint()
      ..filterQuality = FilterQuality.high
      ..isAntiAlias = true;
    final cf = buildColorFilter(filter, brightness, contrast);
    if (cf != null) imgPaint.colorFilter = cf;

    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, iw, ih),
      Rect.fromCenter(center: Offset.zero, width: w, height: h),
      imgPaint,
    );
    canvas.restore();
  }

  /// Transformation globale pour la frame [motionT] de l'animation.
  void _applyMotion(Canvas canvas, double side) {
    if (motion == StickerMotion.none || motion.textOnly) return;
    final t = motionT;
    final w = 2 * math.pi * t;
    final c = side / 2;
    switch (motion) {
      case StickerMotion.bounce:
        final up = math.sin(math.pi * t);
        canvas.translate(0, -side * 0.08 * up);
        // Léger écrasement au contact du « sol ».
        final squash = math.pow(1 - up, 6).toDouble() * 0.08;
        canvas.translate(c, side);
        canvas.scale(1 + squash, 1 - squash);
        canvas.translate(-c, -side);
      case StickerMotion.pulse:
        final k = 1 + 0.07 * math.sin(w);
        _scaleAround(canvas, c, c, k, k);
      case StickerMotion.jelly:
        final k = 0.07 * math.sin(w);
        _scaleAround(canvas, c, side * 0.9, 1 + k, 1 - k);
      case StickerMotion.shake:
        canvas.translate(side * 0.025 * math.sin(w * 4), 0);
        _rotateAround(canvas, c, c, 0.08 * math.sin(w * 3));
      case StickerMotion.swing:
        _rotateAround(canvas, c, side * 0.06, 0.20 * math.sin(w));
      case StickerMotion.spin:
        _rotateAround(canvas, c, c, w);
      case StickerMotion.float:
        canvas.translate(0, side * 0.04 * math.sin(w));
        _rotateAround(canvas, c, c, 0.05 * math.sin(w + math.pi / 3));
      case StickerMotion.zoom:
        final k = 0.82 + 0.18 * math.sin(math.pi * t);
        _scaleAround(canvas, c, c, k, k);
      case StickerMotion.none:
      case StickerMotion.rainbow:
      case StickerMotion.typewriter:
      case StickerMotion.blink:
        break;
    }
  }

  static void _scaleAround(
    Canvas canvas,
    double x,
    double y,
    double sx,
    double sy,
  ) {
    canvas.translate(x, y);
    canvas.scale(sx, sy);
    canvas.translate(-x, -y);
  }

  static void _rotateAround(Canvas canvas, double x, double y, double angle) {
    canvas.translate(x, y);
    canvas.rotate(angle);
    canvas.translate(-x, -y);
  }

  void _paintStroke(
    Canvas canvas,
    double side,
    DoodleStroke stroke, {
    bool forceEraser = false,
    bool maskOnly = false,
  }) {
    if (stroke.points.isEmpty) return;
    final p = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..strokeWidth = (stroke.width / 512.0) * side;

    if (maskOnly) {
      p.color = const Color(0xFFFFFFFF);
    } else if (forceEraser || stroke.isEraser) {
      p.blendMode = BlendMode.clear;
    } else {
      p.color = stroke.color;
    }

    if (stroke.points.length == 1) {
      final pt = stroke.points.first * side;
      canvas.drawCircle(pt, p.strokeWidth / 2, p..style = PaintingStyle.fill);
      return;
    }

    final path = Path()
      ..moveTo(stroke.points.first.dx * side, stroke.points.first.dy * side);
    for (var i = 1; i < stroke.points.length; i++) {
      final prev = stroke.points[i - 1] * side;
      final curr = stroke.points[i] * side;
      final mid = (prev + curr) / 2;
      path.quadraticBezierTo(prev.dx, prev.dy, mid.dx, mid.dy);
    }
    path.lineTo(stroke.points.last.dx * side, stroke.points.last.dy * side);
    canvas.drawPath(path, p);
  }

  void _paintStamp(Canvas canvas, double side, EmojiStamp stamp) {
    final fontSize = side * 0.18 * stamp.scale;
    final tp = TextPainter(
      text: TextSpan(
        text: stamp.emoji,
        style: TextStyle(fontSize: fontSize),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    canvas.save();
    final center = Offset(
      side / 2 + stamp.offset.dx * side,
      side / 2 + stamp.offset.dy * side,
    );
    canvas.translate(center.dx, center.dy);
    if (stamp.rotation != 0) canvas.rotate(stamp.rotation);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));

    if (selectedLayerId == stamp.id) {
      final box = Rect.fromCenter(
        center: Offset.zero,
        width: tp.width + 12,
        height: tp.height + 12,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(8)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = StikioColors.violet,
      );
    }
    canvas.restore();
  }

  /// Police d'un calque texte (aussi pour les aperçus du studio).
  static TextStyle fontStyle(StickerFontOption font, double fontSize) {
    final base = switch (font) {
      StickerFontOption.bricolage => GoogleFonts.bricolageGrotesque(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.03 * fontSize,
      ),
      StickerFontOption.dmSans => GoogleFonts.dmSans(
        fontWeight: FontWeight.w700,
      ),
      StickerFontOption.bebas => GoogleFonts.bebasNeue(
        fontWeight: FontWeight.w400,
        letterSpacing: 1.5,
      ),
      StickerFontOption.anton => GoogleFonts.anton(),
      StickerFontOption.bangers => GoogleFonts.bangers(letterSpacing: 1.2),
      StickerFontOption.luckiest => GoogleFonts.luckiestGuy(),
      StickerFontOption.marker => GoogleFonts.permanentMarker(),
      StickerFontOption.pacifico => GoogleFonts.pacifico(
        fontWeight: FontWeight.w400,
      ),
      StickerFontOption.lobster => GoogleFonts.lobster(),
      StickerFontOption.pressStart => GoogleFonts.pressStart2p(),
      StickerFontOption.mono => GoogleFonts.jetBrainsMono(
        fontWeight: FontWeight.w700,
      ),
    };
    return base.copyWith(fontSize: fontSize);
  }

  void _paintTextLayer(
    Canvas canvas,
    double side,
    StickerTextLayer layer,
    int index,
  ) {
    final fontSize = side * 0.12 * layer.scale;
    final maxWidth = side * 0.90;

    // Effets d'animation propres au texte.
    if (motion == StickerMotion.blink && (motionT * 4).floor().isOdd) return;
    var text = layer.text.trim();
    if (motion == StickerMotion.typewriter) {
      final chars = text.characters;
      final visible = (chars.length * math.min(1.0, motionT / 0.75)).ceil();
      if (visible <= 0) return;
      text = chars.take(visible).toString();
    }
    var fillColor = layer.color;
    if (motion == StickerMotion.rainbow) {
      fillColor = HSVColor.fromAHSV(
        1,
        (motionT * 360 + index * 47) % 360,
        0.82,
        1,
      ).toColor();
    }

    TextStyle resolveStyle(Paint? foreground, Color? color) {
      final base = fontStyle(layer.font, fontSize);
      return base.copyWith(
        fontSize: fontSize,
        height: 1.08,
        color: foreground == null ? color : null,
        foreground: foreground,
      );
    }

    TextPainter layoutText(Paint? foreground, Color? color) {
      return TextPainter(
        text: TextSpan(text: text, style: resolveStyle(foreground, color)),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 4,
        ellipsis: '…',
      )..layout(maxWidth: maxWidth);
    }

    final fill = layoutText(null, fillColor);
    final pos = Offset(-fill.width / 2, -fill.height / 2);

    canvas.save();
    final center = Offset(
      side / 2 + layer.offset.dx * side,
      side / 2 + layer.offset.dy * side,
    );
    canvas.translate(center.dx, center.dy);
    if (layer.rotation != 0) canvas.rotate(layer.rotation);

    switch (layer.styleType) {
      case StickerTextStyleType.outline:
        final strokePaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2.0, fontSize * 0.16)
          ..strokeJoin = StrokeJoin.round
          ..color = layer.accentColor;
        layoutText(strokePaint, null).paint(canvas, pos);
        fill.paint(canvas, pos);
      case StickerTextStyleType.pill:
        final padH = fontSize * 0.42;
        final padV = fontSize * 0.22;
        final pillRect = Rect.fromCenter(
          center: Offset.zero,
          width: fill.width + padH * 2,
          height: fill.height + padV * 2,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(pillRect, Radius.circular(side * 0.05)),
          Paint()..color = layer.accentColor,
        );
        fill.paint(canvas, pos);
      case StickerTextStyleType.shadow:
        final shadowTp = layoutText(null, layer.accentColor);
        shadowTp.paint(canvas, pos + Offset(fontSize * 0.07, fontSize * 0.07));
        fill.paint(canvas, pos);
      case StickerTextStyleType.plain:
        fill.paint(canvas, pos);
    }

    if (selectedLayerId == layer.id) {
      final selRect = Rect.fromCenter(
        center: Offset.zero,
        width: fill.width + 18,
        height: fill.height + 14,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(selRect, const Radius.circular(8)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = StikioColors.violet,
      );
    }

    canvas.restore();
  }

  /// Construit le tracé de découpe de forme centré dans [side].
  static Path buildShapePath(
    StickerShape shape,
    double side, {
    double inset = 0,
  }) {
    final m = inset + side * 0.06;
    final s = side - m * 2;
    final cx = side / 2;
    final cy = side / 2;
    final r = s / 2;

    switch (shape) {
      case StickerShape.none:
        return Path()..addRect(Offset.zero & Size.square(side));
      case StickerShape.circle:
        return Path()
          ..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));
      case StickerShape.roundedRect:
        return Path()..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(m, m, s, s),
            Radius.circular(s * 0.22),
          ),
        );
      case StickerShape.stikioFold:
        final corner = s * 0.25;
        final fold = s * 0.32;
        final right = m + s;
        final bottom = m + s;
        return Path()
          ..moveTo(m + corner, m)
          ..lineTo(right - corner, m)
          ..arcToPoint(
            Offset(right, m + corner),
            radius: Radius.circular(corner),
          )
          ..lineTo(right, bottom - fold)
          ..lineTo(right - fold, bottom)
          ..lineTo(m + corner, bottom)
          ..arcToPoint(
            Offset(m, bottom - corner),
            radius: Radius.circular(corner),
          )
          ..lineTo(m, m + corner)
          ..arcToPoint(Offset(m + corner, m), radius: Radius.circular(corner))
          ..close();
      case StickerShape.heart:
        return Path()
          ..moveTo(cx, m + s * 0.90)
          ..cubicTo(
            m + s * 0.05,
            m + s * 0.62,
            m,
            m + s * 0.24,
            m + s * 0.26,
            m + s * 0.14,
          )
          ..cubicTo(
            m + s * 0.42,
            m + s * 0.08,
            cx,
            m + s * 0.24,
            cx,
            m + s * 0.30,
          )
          ..cubicTo(
            cx,
            m + s * 0.24,
            m + s * 0.58,
            m + s * 0.08,
            m + s * 0.74,
            m + s * 0.14,
          )
          ..cubicTo(
            m + s,
            m + s * 0.24,
            m + s * 0.95,
            m + s * 0.62,
            cx,
            m + s * 0.90,
          )
          ..close();
      case StickerShape.star:
        final path = Path();
        const points = 5;
        final outer = r;
        final inner = r * 0.46;
        for (var i = 0; i < points * 2; i++) {
          final radius = i.isEven ? outer : inner;
          final angle = -math.pi / 2 + i * math.pi / points;
          final x = cx + math.cos(angle) * radius;
          final y = cy + math.sin(angle) * radius;
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        return path..close();
      case StickerShape.bubble:
        final bubbleBottom = m + s * 0.80;
        final rad = s * 0.20;
        return Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(m, m + s * 0.04, m + s, bubbleBottom),
              Radius.circular(rad),
            ),
          )
          ..moveTo(m + s * 0.24, bubbleBottom - 2)
          ..lineTo(m + s * 0.14, m + s * 0.96)
          ..lineTo(m + s * 0.42, bubbleBottom - 2)
          ..close();
      case StickerShape.hexagon:
        final path = Path();
        for (var i = 0; i < 6; i++) {
          final angle = -math.pi / 2 + i * math.pi / 3;
          final x = cx + math.cos(angle) * r;
          final y = cy + math.sin(angle) * r;
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        return path..close();
    }
  }

  static ColorFilter? buildColorFilter(
    StickerFilter filter,
    double brightness,
    double contrast,
  ) {
    if (filter == StickerFilter.none && brightness == 0 && contrast == 1.0) {
      return null;
    }

    // Matrice de base : contraste + luminosité
    final b = brightness * 255.0;
    final c = contrast;
    final t = (1.0 - c) * 128.0 + b;
    var m = <double>[
      c,
      0,
      0,
      0,
      t,
      0,
      c,
      0,
      0,
      t,
      0,
      0,
      c,
      0,
      t,
      0,
      0,
      0,
      1,
      0,
    ];

    List<double> mul(List<double> a, List<double> x) {
      final out = List<double>.filled(20, 0);
      for (var r = 0; r < 4; r++) {
        for (var col = 0; col < 5; col++) {
          double v = 0;
          for (var k = 0; k < 4; k++) {
            v += a[r * 5 + k] * x[k * 5 + col];
          }
          if (col == 4) v += a[r * 5 + 4];
          out[r * 5 + col] = v;
        }
      }
      return out;
    }

    switch (filter) {
      case StickerFilter.none:
        break;
      case StickerFilter.vivid:
        m = mul([
          1.25,
          -0.1,
          -0.1,
          0,
          5,
          -0.1,
          1.25,
          -0.1,
          0,
          5,
          -0.1,
          -0.1,
          1.25,
          0,
          5,
          0,
          0,
          0,
          1,
          0,
        ], m);
      case StickerFilter.bw:
        m = mul([
          0.33,
          0.59,
          0.11,
          0,
          0,
          0.33,
          0.59,
          0.11,
          0,
          0,
          0.33,
          0.59,
          0.11,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ], m);
      case StickerFilter.sepia:
        m = mul([
          0.393,
          0.769,
          0.189,
          0,
          0,
          0.349,
          0.686,
          0.168,
          0,
          0,
          0.272,
          0.534,
          0.131,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ], m);
      case StickerFilter.warm:
        m = mul([
          1.12,
          0,
          0,
          0,
          10,
          0,
          1.03,
          0,
          0,
          4,
          0,
          0,
          0.88,
          0,
          -6,
          0,
          0,
          0,
          1,
          0,
        ], m);
      case StickerFilter.cool:
        m = mul([
          0.90,
          0,
          0,
          0,
          -4,
          0,
          1.02,
          0,
          0,
          4,
          0,
          0,
          1.15,
          0,
          12,
          0,
          0,
          0,
          1,
          0,
        ], m);
      case StickerFilter.vintage:
        m = mul([
          0.9,
          0.15,
          0.05,
          0,
          12,
          0.05,
          0.9,
          0.1,
          0,
          8,
          0.05,
          0.1,
          0.75,
          0,
          18,
          0,
          0,
          0,
          1,
          0,
        ], m);
    }

    return ColorFilter.matrix(m);
  }

  @override
  bool shouldRepaint(StickerPainter old) => true;
}

class StickerRenderer {
  static const int stickerSize = 512; // exigence WhatsApp
  static const int trayIconSize = 96; // exigence WhatsApp
  static const int maxStickerBytes =
      100 * 1024; // 100 Ko pour un sticker statique
  static const int maxTrayBytes = 50 * 1024; // 50 Ko pour l'icône du pack

  /// Durée maximale d'une animation importée (WhatsApp : 10 s max).
  static const int maxAnimationMs = 8000;

  static Future<ui.Image> decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  /// Décode toutes les frames d'un GIF / WebP animé (ou une seule pour une
  /// image fixe), redimensionnées à [maxSide] max, en limitant le nombre de
  /// frames et la durée totale pour rester dans les limites WhatsApp.
  static Future<({List<ui.Image> frames, int frameDurationMs})> decodeFrames(
    Uint8List bytes, {
    int maxFrames = 36,
    int maxSide = 512,
  }) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final w = descriptor.width;
    final h = descriptor.height;
    final ratio = math.min(1.0, maxSide / math.max(w, h));
    final codec = await descriptor.instantiateCodec(
      targetWidth: math.max(1, (w * ratio).round()),
      targetHeight: math.max(1, (h * ratio).round()),
    );
    final total = codec.frameCount;
    final all = <ui.Image>[];
    // Durées déjà connues (WebP) : seules les images utiles restent en mémoire
    // (1 Mo chacune, et un sticker peut en avoir plusieurs centaines).
    final keep = _sampledFrames(
      WebpInfo.parse(bytes).frameDurationsMs,
      total,
      maxFrames,
    );
    var elapsed = 0;
    for (var i = 0; i < total; i++) {
      final f = await codec.getNextFrame();
      final d = f.duration.inMilliseconds <= 0
          ? 100
          : f.duration.inMilliseconds;
      if (total > 1 && elapsed + d > maxAnimationMs && all.isNotEmpty) {
        f.image.dispose();
        break;
      }
      if (keep == null || keep.contains(i)) {
        all.add(f.image);
      } else {
        f.image.dispose();
      }
      elapsed += d;
    }
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();

    if (all.length <= 1) {
      return (frames: all, frameDurationMs: 0);
    }
    var frames = all;
    if (all.length > maxFrames) {
      final step = all.length / maxFrames;
      frames = [for (var i = 0; i < maxFrames; i++) all[(i * step).floor()]];
      for (final img in all) {
        if (!frames.contains(img)) img.dispose();
      }
    }
    final avg = (elapsed / frames.length).round().clamp(20, 1000);
    return (frames: frames, frameDurationMs: avg);
  }

  /// Rangs des images gardées d'une animation trop fournie, ou null s'il faut
  /// toutes les garder (ou si les durées ne sont pas connues d'avance).
  static Set<int>? _sampledFrames(
    List<int> durations,
    int total,
    int maxFrames,
  ) {
    if (total <= maxFrames || durations.length != total) return null;
    var count = 0;
    var elapsed = 0;
    for (final ms in durations) {
      final d = ms <= 0 ? 100 : ms;
      if (count > 0 && elapsed + d > maxAnimationMs) break;
      elapsed += d;
      count++;
    }
    if (count <= maxFrames) return null;
    final step = count / maxFrames;
    return {for (var i = 0; i < maxFrames; i++) (i * step).floor()};
  }

  /// Détourage IA (ML Kit, sur l'appareil). Renvoie null si indisponible.
  /// [crop] recadre sur le sujet ; sinon l'image garde ses dimensions
  /// (nécessaire pour le pinceau « Restaurer » qui superpose l'original).
  static Future<ui.Image?> removeBackgroundAI(
    ui.Image src, {
    bool crop = true,
  }) async {
    final data = await src.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    final out = await WhatsAppService.segmentSubject(data.buffer.asUint8List());
    if (out == null) return null;
    final img = await decode(out);
    return crop ? cropToContent(img) : img;
  }

  /// Recadre l'image sur sa zone non transparente (+ marge) pour que le sujet
  /// détouré remplisse le sticker.
  static Future<ui.Image> cropToContent(
    ui.Image src, {
    double margin = 0.04,
  }) async {
    final data = await src.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return src;
    final px = data.buffer.asUint8List();
    final w = src.width;
    final h = src.height;
    var minX = w, minY = h, maxX = -1, maxY = -1;
    for (var y = 0; y < h; y++) {
      final row = y * w * 4;
      for (var x = 0; x < w; x++) {
        if (px[row + x * 4 + 3] > 12) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < 0) return src; // tout est transparent
    final pad = (math.max(maxX - minX, maxY - minY) * margin).round();
    final l = math.max(0, minX - pad);
    final t = math.max(0, minY - pad);
    final r = math.min(w, maxX + 1 + pad);
    final b = math.min(h, maxY + 1 + pad);
    if (l == 0 && t == 0 && r == w && b == h) return src;
    final rec = ui.PictureRecorder();
    Canvas(rec).drawImageRect(
      src,
      Rect.fromLTRB(l.toDouble(), t.toDouble(), r.toDouble(), b.toDouble()),
      Rect.fromLTWH(0, 0, (r - l).toDouble(), (b - t).toDouble()),
      Paint()..filterQuality = FilterQuality.high,
    );
    return rec.endRecording().toImage(r - l, b - t);
  }

  /// Supprime automatiquement le fond uni connecté aux bords de l'image (flood-fill).
  static Future<ui.Image> removeBackgroundFloodFill(
    ui.Image src, {
    double tolerance = 0.18,
  }) async {
    final w = src.width;
    final h = src.height;
    final data = await src.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return src;

    final bytes = Uint8List.fromList(data.buffer.asUint8List());
    final visited = Uint8List(w * h);
    final queue = Queue<int>();

    int pxIndex(int x, int y) => y * w + x;

    // Échantillonne les 4 coins pour détecter la couleur de fond
    final corners = [
      pxIndex(0, 0),
      pxIndex(w - 1, 0),
      pxIndex(0, h - 1),
      pxIndex(w - 1, h - 1),
    ];

    int rSum = 0, gSum = 0, bSum = 0;
    for (final idx in corners) {
      final o = idx * 4;
      rSum += bytes[o];
      gSum += bytes[o + 1];
      bSum += bytes[o + 2];
    }
    final bgR = rSum ~/ 4;
    final bgG = gSum ~/ 4;
    final bgB = bSum ~/ 4;

    final maxDist = tolerance * 441.67; // sqrt(255^2 * 3)
    final softDist = maxDist * 1.25;

    double colorDist(int idx) {
      final o = idx * 4;
      final dr = bytes[o] - bgR;
      final dg = bytes[o + 1] - bgG;
      final db = bytes[o + 2] - bgB;
      return math.sqrt(dr * dr + dg * dg + db * db);
    }

    for (var x = 0; x < w; x++) {
      queue.add(pxIndex(x, 0));
      queue.add(pxIndex(x, h - 1));
    }
    for (var y = 0; y < h; y++) {
      queue.add(pxIndex(0, y));
      queue.add(pxIndex(w - 1, y));
    }

    while (queue.isNotEmpty) {
      final idx = queue.removeFirst();
      if (visited[idx] != 0) continue;
      visited[idx] = 1;

      final o = idx * 4;
      if (bytes[o + 3] == 0) {
        // Déjà transparent : on continue à travers
      } else {
        final d = colorDist(idx);
        if (d <= maxDist) {
          bytes[o + 3] = 0;
        } else if (d <= softDist) {
          final alphaFactor = ((d - maxDist) / (softDist - maxDist)).clamp(
            0.0,
            1.0,
          );
          bytes[o + 3] = (bytes[o + 3] * alphaFactor).round();
          continue;
        } else {
          continue;
        }
      }

      final x = idx % w;
      final y = idx ~/ w;
      if (x > 0 && visited[idx - 1] == 0) queue.add(idx - 1);
      if (x + 1 < w && visited[idx + 1] == 0) queue.add(idx + 1);
      if (y > 0 && visited[idx - w] == 0) queue.add(idx - w);
      if (y + 1 < h && visited[idx + w] == 0) queue.add(idx + w);
    }

    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: w,
      height: h,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  /// Rend le sticker en PNG 512x512 haute qualité.
  static Future<Uint8List> renderPng(StickerPainter painter) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    painter.paint(canvas, Size(stickerSize.toDouble(), stickerSize.toDouble()));
    final picture = recorder.endRecording();
    final image = await picture.toImage(stickerSize, stickerSize);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw Exception("Impossible d'encoder l'image.");
    return data.buffer.asUint8List();
  }

  /// Rend le sticker en WebP 512x512 de 100 Ko max.
  ///
  /// Limite vérifiée sur WhatsApp Business 2.26.47 : un statique de 161 Ko
  /// est refusé, le même à 83 Ko passe. On baisse d'abord la qualité, puis on
  /// adoucit l'image (moins de détail fin = fichier plus léger).
  static Future<Uint8List> renderWebp(StickerPainter painter) async {
    final png = await renderPng(painter);
    return encodeStaticWebp(png);
  }

  /// Encode un PNG 512×512 en WebP statique sous [maxBytes].
  static Future<Uint8List> encodeStaticWebp(
    Uint8List png, {
    int maxBytes = maxStickerBytes,
  }) async {
    Future<Uint8List> enc(Uint8List src, int quality) =>
        FlutterImageCompress.compressWithList(
          src,
          minWidth: stickerSize,
          minHeight: stickerSize,
          quality: quality,
          format: CompressFormat.webp,
        );

    Uint8List? lightest;
    bool keep(Uint8List out) {
      if (lightest == null || out.length < lightest!.length) lightest = out;
      return out.length <= maxBytes;
    }

    for (var quality = 90; quality >= 10; quality -= 10) {
      final out = await enc(png, quality);
      if (keep(out)) return out;
    }
    // Image très détaillée (bruit, photo nette) : on adoucit.
    for (final factor in const [0.75, 0.5, 0.35]) {
      final soft = await softenPng(png, factor);
      for (final quality in const [60, 35, 15]) {
        final out = await enc(soft, quality);
        if (keep(out)) return out;
      }
    }
    return lightest!;
  }

  /// Réduit puis ré-agrandit un PNG carré : même taille, moins de détail
  /// fin. Sert à passer sous les limites de poids de WhatsApp.
  static Future<Uint8List> softenPng(Uint8List png, double factor) async {
    final side = math.max(16, (stickerSize * factor).round());
    final codec = await ui.instantiateImageCodec(
      png,
      targetWidth: side,
      targetHeight: side,
    );
    final small = (await codec.getNextFrame()).image;
    codec.dispose();
    try {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawImageRect(
        small,
        Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
        Rect.fromLTWH(0, 0, stickerSize.toDouble(), stickerSize.toDouble()),
        Paint()..filterQuality = FilterQuality.high,
      );
      final img = await rec.endRecording().toImage(stickerSize, stickerSize);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      if (data == null) return png;
      return data.buffer.asUint8List();
    } finally {
      small.dispose();
    }
  }

  /// Icône du pack : PNG 96x96 (< 50 Ko) générée depuis un sticker.
  static Future<Uint8List> trayPng(Uint8List webpBytes) async {
    // On décode la 1re image en taille réelle puis on la REDESSINE à la taille
    // voulue : pour un WebP animé, Android ignore targetWidth/targetHeight et
    // l'icône sortait en 512×512 (≈190 Ko au lieu de 96×96).
    final codec = await ui.instantiateImageCodec(webpBytes);
    final first = (await codec.getNextFrame()).image;
    codec.dispose();
    Uint8List? last;
    try {
      for (final size in const [trayIconSize, 80, 64]) {
        final rec = ui.PictureRecorder();
        Canvas(rec).drawImageRect(
          first,
          Rect.fromLTWH(0, 0, first.width.toDouble(), first.height.toDouble()),
          Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
          Paint()
            ..filterQuality = FilterQuality.high
            ..isAntiAlias = true,
        );
        final img = await rec.endRecording().toImage(size, size);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        img.dispose();
        if (data == null) continue;
        last = data.buffer.asUint8List();
        if (last.length <= maxTrayBytes) return last;
      }
    } finally {
      first.dispose();
    }
    if (last == null) throw Exception(tr.trayCreateFailed);
    return last;
  }
}
