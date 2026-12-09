import 'package:flutter/material.dart';

import '../theme/stikio_theme.dart';

enum StickerShape {
  none('Libre', Icons.crop_free_rounded),
  circle('Cercle', Icons.circle_outlined),
  roundedRect('Arrondi', Icons.rounded_corner_rounded),
  stikioFold('Stikio', Icons.sticky_note_2_outlined),
  heart('Cœur', Icons.favorite_border_rounded),
  star('Étoile', Icons.star_border_rounded),
  bubble('Bulle', Icons.chat_bubble_outline_rounded),
  hexagon('Hexagone', Icons.hexagon_outlined);

  const StickerShape(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum StickerFilter {
  none('Original'),
  vivid('Éclatant'),
  bw('N&B'),
  sepia('Sépia'),
  warm('Chaud'),
  cool('Froid'),
  vintage('Rétro');

  const StickerFilter(this.label);
  final String label;
}

enum StickerTextStyleType {
  outline('Contour'),
  pill('Pastille'),
  shadow('Ombre'),
  plain('Simple');

  const StickerTextStyleType(this.label);
  final String label;
}

enum StickerFontOption {
  bricolage('Bricolage', 'Bricolage Grotesque'),
  dmSans('DM Sans', 'DM Sans'),
  bebas('Impact', 'Bebas Neue'),
  anton('Affiche', 'Anton'),
  bangers('BD', 'Bangers'),
  luckiest('Cartoon', 'Luckiest Guy'),
  marker('Marqueur', 'Permanent Marker'),
  pacifico('Script', 'Pacifico'),
  lobster('Rétro', 'Lobster'),
  pressStart('Pixel', 'Press Start 2P'),
  mono('Mono', 'JetBrains Mono');

  const StickerFontOption(this.label, this.googleFontFamily);
  final String label;
  final String googleFontFamily;
}

class StickerTextLayer {
  StickerTextLayer({
    required this.id,
    required this.text,
    this.offset = const Offset(0, 0.30),
    this.scale = 1.0,
    this.rotation = 0.0,
    this.color = StikioColors.white,
    this.accentColor = StikioColors.encre,
    this.font = StickerFontOption.bricolage,
    this.styleType = StickerTextStyleType.outline,
  });

  final String id;
  String text;
  Offset offset;
  double scale;
  double rotation;
  Color color;
  Color accentColor;
  StickerFontOption font;
  StickerTextStyleType styleType;

  StickerTextLayer copy() => StickerTextLayer(
        id: id,
        text: text,
        offset: offset,
        scale: scale,
        rotation: rotation,
        color: color,
        accentColor: accentColor,
        font: font,
        styleType: styleType,
      );
}

/// Animation appliquée au sticker entier (ou au texte) pour générer
/// un WebP animé, même à partir d'une simple photo.
enum StickerMotion {
  none('Aucune', Icons.block_rounded),
  bounce('Rebond', Icons.sports_basketball_outlined),
  pulse('Pulsation', Icons.favorite_outline_rounded),
  jelly('Gelée', Icons.bubble_chart_outlined),
  shake('Secousse', Icons.vibration_rounded),
  swing('Balancier', Icons.toys_outlined),
  spin('Rotation', Icons.rotate_right_rounded),
  float('Flotte', Icons.cloud_outlined),
  zoom('Zoom', Icons.zoom_in_rounded),
  rainbow('Arc-en-ciel', Icons.palette_outlined),
  typewriter('Machine à écrire', Icons.keyboard_outlined),
  blink('Clignote', Icons.flash_on_rounded);

  const StickerMotion(this.label, this.icon);
  final String label;
  final IconData icon;

  /// Effets qui ne touchent que les calques texte.
  bool get textOnly =>
      this == StickerMotion.rainbow ||
      this == StickerMotion.typewriter ||
      this == StickerMotion.blink;
}

enum StrokeKind { paint, erase, restore }

class DoodleStroke {
  DoodleStroke({
    required this.points,
    required this.color,
    required this.width,
    this.kind = StrokeKind.paint,
  });

  final List<Offset> points;
  final Color color;
  final double width;
  final StrokeKind kind;

  bool get isEraser => kind == StrokeKind.erase;
  bool get isRestore => kind == StrokeKind.restore;

  DoodleStroke copy() => DoodleStroke(
        points: List<Offset>.from(points),
        color: color,
        width: width,
        kind: kind,
      );
}

class EmojiStamp {
  EmojiStamp({
    required this.id,
    required this.emoji,
    this.offset = Offset.zero,
    this.scale = 1.0,
    this.rotation = 0.0,
  });

  final String id;
  String emoji;
  Offset offset;
  double scale;
  double rotation;

  EmojiStamp copy() => EmojiStamp(
        id: id,
        emoji: emoji,
        offset: offset,
        scale: scale,
        rotation: rotation,
      );
}
