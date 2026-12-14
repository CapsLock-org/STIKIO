import '../l10n/locale_controller.dart';
import 'package:flutter/material.dart';

import '../theme/stikio_theme.dart';

enum StickerShape {
  none(Icons.crop_free_rounded),
  circle(Icons.circle_outlined),
  roundedRect(Icons.rounded_corner_rounded),
  stikioFold(Icons.sticky_note_2_outlined),
  heart(Icons.favorite_border_rounded),
  star(Icons.star_border_rounded),
  bubble(Icons.chat_bubble_outline_rounded),
  hexagon(Icons.hexagon_outlined);

  const StickerShape(this.icon);
  final IconData icon;

  /// Nom affiché, dans la langue courante.
  String get label => switch (this) {
    none => tr.shapeNone,
    circle => tr.shapeCircle,
    roundedRect => tr.shapeRoundedRect,
    stikioFold => tr.shapeStikioFold,
    heart => tr.shapeHeart,
    star => tr.shapeStar,
    bubble => tr.shapeBubble,
    hexagon => tr.shapeHexagon,
  };
}

enum StickerFilter {
  none(),
  vivid(),
  bw(),
  sepia(),
  warm(),
  cool(),
  vintage();

  const StickerFilter();

  /// Nom affiché, dans la langue courante.
  String get label => switch (this) {
    none => tr.filterNone,
    vivid => tr.filterVivid,
    bw => tr.filterBw,
    sepia => tr.filterSepia,
    warm => tr.filterWarm,
    cool => tr.filterCool,
    vintage => tr.filterVintage,
  };
}

enum StickerTextStyleType {
  outline(),
  pill(),
  shadow(),
  plain();

  const StickerTextStyleType();

  /// Nom affiché, dans la langue courante.
  String get label => switch (this) {
    outline => tr.textStyleOutline,
    pill => tr.textStylePill,
    shadow => tr.textStyleShadow,
    plain => tr.textStylePlain,
  };
}

enum StickerFontOption {
  bricolage('Bricolage Grotesque'),
  dmSans('DM Sans'),
  bebas('Bebas Neue'),
  anton('Anton'),
  bangers('Bangers'),
  luckiest('Luckiest Guy'),
  marker('Permanent Marker'),
  pacifico('Pacifico'),
  lobster('Lobster'),
  pressStart('Press Start 2P'),
  mono('JetBrains Mono');

  const StickerFontOption(this.googleFontFamily);
  final String googleFontFamily;

  /// Nom affiché, dans la langue courante.
  String get label => switch (this) {
    bricolage => tr.fontBricolage,
    dmSans => tr.fontDmSans,
    bebas => tr.fontBebas,
    anton => tr.fontAnton,
    bangers => tr.fontBangers,
    luckiest => tr.fontLuckiest,
    marker => tr.fontMarker,
    pacifico => tr.fontPacifico,
    lobster => tr.fontLobster,
    pressStart => tr.fontPressStart,
    mono => tr.fontMono,
  };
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
  none(Icons.block_rounded),
  bounce(Icons.sports_basketball_outlined),
  pulse(Icons.favorite_outline_rounded),
  jelly(Icons.bubble_chart_outlined),
  shake(Icons.vibration_rounded),
  swing(Icons.toys_outlined),
  spin(Icons.rotate_right_rounded),
  float(Icons.cloud_outlined),
  zoom(Icons.zoom_in_rounded),
  rainbow(Icons.palette_outlined),
  typewriter(Icons.keyboard_outlined),
  blink(Icons.flash_on_rounded);

  const StickerMotion(this.icon);
  final IconData icon;

  /// Effets qui ne touchent que les calques texte.
  bool get textOnly =>
      this == StickerMotion.rainbow ||
      this == StickerMotion.typewriter ||
      this == StickerMotion.blink;

  /// Nom affiché, dans la langue courante.
  String get label => switch (this) {
    none => tr.motionNone,
    bounce => tr.motionBounce,
    pulse => tr.motionPulse,
    jelly => tr.motionJelly,
    shake => tr.motionShake,
    swing => tr.motionSwing,
    spin => tr.motionSpin,
    float => tr.motionFloat,
    zoom => tr.motionZoom,
    rainbow => tr.motionRainbow,
    typewriter => tr.motionTypewriter,
    blink => tr.motionBlink,
  };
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
