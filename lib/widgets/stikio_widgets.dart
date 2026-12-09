import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/stikio_theme.dart';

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

    // Corps du sticker avec coin inférieur droit coupé (72, 112) -> (112, 72)
    final bodyPath = Path()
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
    canvas.drawPath(bodyPath, Paint()..color = bodyColor);

    // Coin replié Soleil
    final foldPath = Path()
      ..moveTo(112, 72)
      ..lineTo(72, 112)
      ..lineTo(72, 72)
      ..close();
    canvas.drawPath(foldPath, Paint()..color = foldColor);

    // 5 barres d'onde sonore
    final wavePaint = Paint()..color = waveColor;
    const bars = [
      Rect.fromLTWH(26, 43, 8, 18),
      Rect.fromLTWH(38, 32, 8, 40),
      Rect.fromLTWH(50, 24, 8, 56),
      Rect.fromLTWH(62, 35, 8, 34),
      Rect.fromLTWH(74, 44, 8, 16),
    ];
    for (final r in bars) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(4)),
        wavePaint,
      );
    }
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
      RRect.fromRectAndRadius(const Rect.fromLTWH(6, 9, 2.6, 6), const Radius.circular(1.3)),
      p,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(10.7, 6, 2.6, 12), const Radius.circular(1.3)),
      p,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(15.4, 9, 2.6, 6), const Radius.circular(1.3)),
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
      transform: Matrix4.translationValues(0, (relief != null && _pressed) ? 3 : 0, 0),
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
