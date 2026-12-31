import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/stikio_theme.dart';

/// Réglages communs à l'icône, à l'écran de démarrage natif et au splash animé.
class StikioBrand {
  StikioBrand._();

  /// Fond de l'écran de démarrage (natif puis animé).
  static const Color splashBackground = StikioColors.violet;

  /// Côté (dp) de la boîte 120 × 120 du pictogramme sur l'écran natif :
  /// le splash animé démarre exactement là pour que la relève ne se voie pas.
  static const double splashMarkSize = 150;
}

/// Barres d'onde du pictogramme (boîte 120 × 120) : x, hauteur, centrées en y = 52.
const List<double> _markBarX = [26, 38, 50, 62, 74];
const List<double> _markBarHeight = [18, 40, 56, 34, 16];

/// Hauteur maximale d'une barre animée : elle reste dans le corps du sticker.
const double stikioMarkBarMax = 76;

/// Corps du sticker, coin inférieur droit coupé de (112, 72) à (72, 112).
Path stikioMarkBody() => Path()
  ..moveTo(36, 8)
  ..lineTo(84, 8)
  ..arcToPoint(const Offset(112, 36), radius: const Radius.circular(28))
  ..lineTo(112, 72)
  ..lineTo(72, 112)
  ..lineTo(36, 112)
  ..arcToPoint(const Offset(8, 84), radius: const Radius.circular(28))
  ..lineTo(8, 36)
  ..arcToPoint(const Offset(36, 8), radius: const Radius.circular(28))
  ..close();

/// Coin replié : triangle posé sur la coupe, sommet glissant sur la diagonale.
/// [flap] = 1 : comme le logo ; 0 : coin dressé (vu de profil) ; < 0 : recollé.
Path stikioMarkFlap(double flap) {
  final apex = 92 - 20 * flap;
  return Path()
    ..moveTo(112, 72)
    ..lineTo(72, 112)
    ..lineTo(apex, apex)
    ..close();
}

/// Dessine le pictogramme Stikio dans une boîte de 120 × 120 (canvas déjà mis
/// à l'échelle). [bars] : facteur de hauteur de chaque barre (1 = logo).
/// [depth] : ombres douces et dos du coin nuancé (icône, écran de démarrage).
void paintStikioMark(
  Canvas canvas, {
  Color body = StikioColors.violet,
  Color fold = StikioColors.soleil,
  Color wave = StikioColors.white,
  List<double>? bars,
  double flap = 1,
  bool depth = false,
}) {
  final bodyPath = stikioMarkBody();
  if (depth) {
    canvas.drawPath(
      bodyPath.shift(const Offset(0, 3)),
      Paint()
        ..color = StikioColors.encre.withValues(alpha: 0.30)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
    );
  }
  canvas.drawPath(bodyPath, Paint()..color = body);

  final wavePaint = Paint()..color = wave;
  for (var i = 0; i < _markBarX.length; i++) {
    final f = bars == null ? 1.0 : bars[i];
    final h = (_markBarHeight[i] * f).clamp(8.0, stikioMarkBarMax);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(_markBarX[i], 52 - h / 2, 8, h),
        const Radius.circular(4),
      ),
      wavePaint,
    );
  }

  // Le coin passe au-dessus des barres : décollé, il les recouvre.
  if (flap.abs() < 0.02) return;
  final flapPath = stikioMarkFlap(flap);
  if (flap < 0) {
    // Recollé : on voit la face avant, de la couleur du corps.
    canvas.drawPath(flapPath, Paint()..color = body);
    return;
  }
  if (!depth) {
    canvas.drawPath(flapPath, Paint()..color = fold);
    return;
  }
  // Ombre du coin sur le corps, puis dos du sticker plus sombre près du pli.
  canvas.save();
  canvas.clipPath(bodyPath);
  canvas.drawPath(
    flapPath.shift(const Offset(-1.5, -1.5)),
    Paint()
      ..color = StikioColors.encre.withValues(alpha: 0.22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
  );
  canvas.restore();
  final apex = 92 - 20 * flap;
  canvas.drawPath(
    flapPath,
    Paint()
      ..shader = ui.Gradient.linear(const Offset(92, 92), Offset(apex, apex), [
        Color.lerp(fold, StikioColors.soleilDark, 0.35)!,
        fold,
      ]),
  );
}

/// Pictogramme officiel Stikio : autocollant avec coin décollé + 5 barres d'onde.
class StikioMark extends StatelessWidget {
  const StikioMark({
    super.key,
    this.size = 34,
    this.bodyColor = StikioColors.violet,
    this.foldColor = StikioColors.soleil,
    this.waveColor = StikioColors.white,
  });

  final double size;
  final Color bodyColor;
  final Color foldColor;
  final Color waveColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _StikioMarkPainter(
          bodyColor: bodyColor,
          foldColor: foldColor,
          waveColor: waveColor,
        ),
      ),
    );
  }
}

class _StikioMarkPainter extends CustomPainter {
  const _StikioMarkPainter({
    required this.bodyColor,
    required this.foldColor,
    required this.waveColor,
  });

  final Color bodyColor;
  final Color foldColor;
  final Color waveColor;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 120.0;
    canvas.save();
    canvas.scale(s, s);
    paintStikioMark(canvas, body: bodyColor, fold: foldColor, wave: waveColor);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StikioMarkPainter old) =>
      old.bodyColor != bodyColor ||
      old.foldColor != foldColor ||
      old.waveColor != waveColor;
}

/// Logo complet : pictogramme + wordmark "stikio" avec le "o" violet.
class StikioLogo extends StatelessWidget {
  const StikioLogo({
    super.key,
    this.markSize = 34,
    this.fontSize = 28,
    this.showByline = false,
  });

  final double markSize;
  final double fontSize;
  final bool showByline;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        StikioMark(size: markSize),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            RichText(
              text: TextSpan(
                style: GoogleFonts.bricolageGrotesque(
                  fontSize: fontSize,
                  height: 1.0,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.03 * fontSize,
                  color: StikioColors.encre,
                ),
                children: const [
                  TextSpan(text: 'stiki'),
                  TextSpan(
                    text: 'o',
                    style: TextStyle(color: StikioColors.violet),
                  ),
                ],
              ),
            ),
            if (showByline)
              Text(
                'BY CAPSLOCK',
                style: GoogleFonts.dmSans(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 3.0,
                  color: StikioColors.encreDouce,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Icône onde sonore à 3 barres (issue du design system "sp").
class SoundWaveIcon extends StatelessWidget {
  const SoundWaveIcon({
    super.key,
    this.size = 16,
    this.color = StikioColors.white,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _SoundWavePainter(color)),
    );
  }
}

class _SoundWavePainter extends CustomPainter {
  const _SoundWavePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 24.0;
    canvas.save();
    canvas.scale(s, s);
    final p = Paint()..color = color;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(6, 9, 2.6, 6),
        const Radius.circular(1.3),
      ),
      p,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(10.7, 6, 2.6, 12),
        const Radius.circular(1.3),
      ),
      p,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(15.4, 9, 2.6, 6),
        const Radius.circular(1.3),
      ),
      p,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SoundWavePainter old) => old.color != color;
}

enum StickerButtonVariant { primary, secondary, accent }

/// Bouton signature Stikio : hauteur 52-56 px, rayon 16, relief plein 4 px façon autocollant.
class StickerButton extends StatefulWidget {
  const StickerButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = StickerButtonVariant.primary,
    this.height = 52,
    this.expanded = false,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final StickerButtonVariant variant;
  final double height;
  final bool expanded;
  final bool loading;

  @override
  State<StickerButton> createState() => _StickerButtonState();
}

class _StickerButtonState extends State<StickerButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.loading;

    Color bg;
    Color fg;
    Color? relief;
    Border? border;

    if (!enabled) {
      bg = StikioColors.lavandeDisabled;
      fg = StikioColors.textDisabled;
      relief = null;
      border = null;
    } else {
      switch (widget.variant) {
        case StickerButtonVariant.primary:
          bg = StikioColors.violet;
          fg = StikioColors.white;
          relief = StikioColors.violetDark;
        case StickerButtonVariant.secondary:
          bg = StikioColors.white;
          fg = StikioColors.violet;
          relief = null;
          border = Border.all(color: StikioColors.violet, width: 2);
        case StickerButtonVariant.accent:
          bg = StikioColors.soleil;
          fg = StikioColors.encre;
          relief = StikioColors.soleilDark;
      }
    }

    final hasRelief = relief != null;
    final offsetY = hasRelief && _pressed ? 3.0 : 0.0;

    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      height: widget.height,
      transform: Matrix4.translationValues(0, offsetY, 0),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(StikioRadius.lg),
        border: border,
        boxShadow: hasRelief
            ? [
                BoxShadow(
                  color: relief,
                  offset: Offset(0, _pressed ? 1 : 4),
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: widget.expanded ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.loading) ...[
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
            ),
            const SizedBox(width: 10),
          ] else if (widget.icon != null) ...[
            Icon(widget.icon, size: 20, color: fg),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.dmSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: hasRelief ? 4 : 0),
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTap: enabled
            ? () {
                HapticFeedback.lightImpact();
                widget.onPressed!();
              }
            : null,
        child: content,
      ),
    );
  }
}

/// Bouton circulaire icône 44px minimum (cible tactile charter).
class StickerCircleButton extends StatefulWidget {
  const StickerCircleButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 44,
    this.backgroundColor = StikioColors.lavande,
    this.iconColor = StikioColors.encre,
    this.reliefColor,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final Color backgroundColor;
  final Color iconColor;
  final Color? reliefColor;

  @override
  State<StickerCircleButton> createState() => _StickerCircleButtonState();
}

class _StickerCircleButtonState extends State<StickerCircleButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final relief = enabled ? widget.reliefColor : null;

    Widget btn = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: widget.size,
      height: widget.size,
      transform: Matrix4.translationValues(
        0,
        (relief != null && _pressed) ? 3 : 0,
        0,
      ),
      decoration: BoxDecoration(
        color: enabled ? widget.backgroundColor : StikioColors.lavandeDisabled,
        shape: BoxShape.circle,
        boxShadow: relief != null
            ? [
                BoxShadow(
                  color: relief,
                  offset: Offset(0, _pressed ? 1 : 4),
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: Icon(
        widget.icon,
        size: widget.size * 0.48,
        color: enabled ? widget.iconColor : StikioColors.textDisabled,
      ),
    );

    if (relief != null) {
      btn = Padding(padding: const EdgeInsets.only(bottom: 4), child: btn);
    }

    final gesture = GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      onTap: enabled
          ? () {
              HapticFeedback.lightImpact();
              widget.onPressed!();
            }
          : null,
      child: btn,
    );

    if (widget.tooltip != null) {
      return Tooltip(message: widget.tooltip!, child: gesture);
    }
    return gesture;
  }
}

/// Puce interactive (44 px de haut, rayon 22, bordure 2px Violet quand active).
class StickerChip extends StatelessWidget {
  const StickerChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.leading,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: StikioColors.lavande,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? StikioColors.violet : Colors.transparent,
            width: 2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 6)],
            Text(
              label,
              style: GoogleFonts.dmSans(
                fontSize: 15,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? StikioColors.violet : StikioColors.encre,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bouton d'enregistrement micro (72 px, #C62F3B, halo #F6D3D6).
class RecordHaloButton extends StatefulWidget {
  const RecordHaloButton({
    super.key,
    required this.recording,
    required this.onTap,
  });

  final bool recording;
  final VoidCallback onTap;

  @override
  State<RecordHaloButton> createState() => _RecordHaloButtonState();
}

class _RecordHaloButtonState extends State<RecordHaloButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void didUpdateWidget(RecordHaloButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.recording && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!widget.recording && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.value = 0;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.mediumImpact();
        widget.onTap();
      },
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) {
          final halo = widget.recording ? 8.0 + _ctrl.value * 8.0 : 8.0;
          return Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: StikioColors.erreur,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: StikioColors.erreurHalo,
                  spreadRadius: halo,
                  blurRadius: 0,
                ),
              ],
            ),
            child: Icon(
              widget.recording ? Icons.stop_rounded : Icons.mic_rounded,
              size: 32,
              color: StikioColors.white,
            ),
          );
        },
      ),
    );
  }
}

/// Grande tuile « d'où ça vient » : icône et un mot.
class SourceTile extends StatelessWidget {
  const SourceTile({
    super.key,
    required this.label,
    required this.icon,
    required this.height,
    required this.onTap,
    this.primary = false,
  });
  final String label;
  final IconData icon;
  final bool primary;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    void tap() {
      HapticFeedback.selectionClick();
      onTap();
    }

    return Semantics(
      button: true,
      label: label,
      onTap: tap,
      excludeSemantics: true,
      child: Material(
        color: primary ? StikioColors.violet : StikioColors.lavande,
        borderRadius: BorderRadius.circular(StikioRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(StikioRadius.lg),
          onTap: tap,
          child: SizedBox(
            height: height,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: height >= 90 ? 30 : 26,
                  color: primary ? StikioColors.white : StikioColors.violet,
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: primary ? StikioColors.white : StikioColors.encre,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
