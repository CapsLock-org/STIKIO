import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';

import '../theme/stikio_theme.dart';

/// Forme d'onde avec une fenêtre de sélection déplaçable et redimensionnable.
///
/// Même dessin que « Couper » d'une vidéo : cadre jaune, poignées posées hors
/// de la sélection. Un son gardé en entier montre donc toujours ses deux
/// poignées, au lieu d'un simple contour collé aux bords.
class AudioTrimmer extends StatefulWidget {
  const AudioTrimmer({
    super.key,
    required this.peaks,
    required this.totalMs,
    required this.startMs,
    required this.durationMs,
    required this.onChanged,
    this.onChangeEnd,
    this.minMs = 500,
    this.maxMs = 10000,
    this.progress,
    this.height = 76,
  });

  /// Largeur d'une poignée (px), de part et d'autre de la sélection.
  static const double handleWidth = 14;

  final List<double> peaks;
  final int totalMs;
  final int startMs;
  final int durationMs;
  final void Function(int startMs, int durationMs) onChanged;
  final VoidCallback? onChangeEnd;
  final int minMs;
  final int maxMs;

  /// Avancement de la lecture dans la sélection (0..1), ou null.
  final double? progress;
  final double height;

  @override
  State<AudioTrimmer> createState() => _AudioTrimmerState();
}

enum _Drag { move, left, right }

class _AudioTrimmerState extends State<AudioTrimmer> {
  static const double _h = AudioTrimmer.handleWidth;
  static const double _handleHit = 24;
  _Drag? _drag;

  /// Prise du doigt : en ms dans la sélection (déplacement), en px depuis le
  /// bord tenu (poignée), pour que rien ne saute au premier mouvement.
  double _grab = 0;

  int get _total => math.max(1, widget.totalMs);
  bool get _locked => widget.totalMs <= widget.minMs;

  static double _trackWidth(double w) => math.max(1.0, w - 2 * _h);
  double _xOf(num ms, double w) => _h + ms / _total * _trackWidth(w);
  double _msOf(double x, double w) =>
      ((x - _h) / _trackWidth(w) * _total).clamp(0.0, _total.toDouble());

  void _start(Offset p, double w) {
    if (_locked) return;
    final sx = _xOf(widget.startMs, w);
    final ex = _xOf(widget.startMs + widget.durationMs, w);
    final dl = (p.dx - (sx - _h / 2)).abs();
    final dr = (p.dx - (ex + _h / 2)).abs();
    if (math.min(dl, dr) <= _handleHit) {
      _drag = dl <= dr ? _Drag.left : _Drag.right;
      _grab = p.dx - (_drag == _Drag.left ? sx : ex);
      return;
    }
    _drag = _Drag.move;
    if (p.dx < sx || p.dx > ex) {
      // Toucher hors sélection : on la centre sur le doigt.
      _grab = widget.durationMs / 2;
      _apply(p.dx, w);
      return;
    }
    _grab = _msOf(p.dx, w) - widget.startMs;
  }

  void _apply(double x, double w) {
    final total = _total.toDouble();
    var start = widget.startMs.toDouble();
    var dur = widget.durationMs.toDouble();
    final maxDur = math.min(widget.maxMs, _total).toDouble();
    final minDur = math.min(widget.minMs, _total).toDouble();
    switch (_drag) {
      case _Drag.move:
        start = (_msOf(x, w) - _grab).clamp(0.0, math.max(0.0, total - dur));
      case _Drag.left:
        final end = start + dur;
        final lo = math.max(0.0, end - maxDur);
        final hi = math.max(lo, end - minDur);
        start = _msOf(x - _grab, w).clamp(lo, hi);
        dur = end - start;
      case _Drag.right:
        final lo = start + minDur;
        final hi = math.max(lo, math.min(total, start + maxDur));
        dur = _msOf(x - _grab, w).clamp(lo, hi) - start;
      case null:
        return;
    }
    widget.onChanged(start.round(), dur.round());
  }

  void _end() {
    setState(() => _drag = null);
    widget.onChangeEnd?.call();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final progress = widget.progress;
        final sx = _xOf(widget.startMs, w);
        final ex = _xOf(widget.startMs + widget.durationMs, w);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          // Le glissement part du point touché (sinon la fenêtre « décroche » du doigt).
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: (d) {
            _start(d.localPosition, w);
            setState(() {});
          },
          onHorizontalDragUpdate: (d) => _apply(d.localPosition.dx, w),
          onHorizontalDragEnd: (_) => _end(),
          onHorizontalDragCancel: () => setState(() => _drag = null),
          onTapUp: (d) {
            if (_locked) return;
            _start(d.localPosition, w);
            _end();
          },
          child: SizedBox(
            height: widget.height,
            width: w,
            child: CustomPaint(
              painter: _TrimPainter(
                peaks: widget.peaks,
                sx: sx,
                ex: ex,
                progressX: progress == null || progress <= 0
                    ? null
                    : sx + (ex - sx) * progress.clamp(0.0, 1.0),
                active: _drag,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TrimPainter extends CustomPainter {
  _TrimPainter({
    required this.peaks,
    required this.sx,
    required this.ex,
    required this.progressX,
    required this.active,
  });

  final List<double> peaks;
  final double sx;
  final double ex;
  final double? progressX;
  final _Drag? active;

  @override
  void paint(Canvas canvas, Size size) {
    const h = AudioTrimmer.handleWidth;
    const border = 3.0;
    final top = border;
    final bottom = size.height - border;
    final mid = size.height / 2;
    final left = h;
    final right = math.max(left + 1, size.width - h);

    canvas.drawRRect(
      RRect.fromLTRBR(left, top, right, bottom, const Radius.circular(8)),
      Paint()..color = StikioColors.lavande.withValues(alpha: 0.6),
    );

    // Forme d'onde : violette dans la sélection, grisée en dehors.
    final n = math.max(1, peaks.length);
    final barW = (right - left) / n;
    final amp0 = (bottom - top) / 2 - 5;
    final on = Paint()..color = StikioColors.violet;
    final off = Paint()..color = StikioColors.encre.withValues(alpha: 0.2);
    for (var i = 0; i < peaks.length; i++) {
      final x = left + i * barW + barW / 2;
      final amp = math.max(0.06, peaks[i]) * amp0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, mid),
            width: math.max(1.5, barW * 0.6),
            height: amp * 2,
          ),
          const Radius.circular(2),
        ),
        x >= sx && x <= ex ? on : off,
      );
    }

    // Cadre jaune autour de la sélection, poignées dehors.
    final frame = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(
        RRect.fromLTRBR(
          sx - h,
          0,
          ex + h,
          size.height,
          const Radius.circular(9),
        ),
      )
      ..addRRect(
        RRect.fromLTRBR(
          sx,
          top,
          math.max(sx, ex),
          bottom,
          const Radius.circular(3),
        ),
      );
    canvas.drawShadow(frame, StikioColors.encre, 1.5, false);
    canvas.drawPath(frame, Paint()..color = StikioColors.soleil);

    final grip = Paint()
      ..color = StikioColors.encre
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (final (cx, edge) in [
      (sx - h / 2, _Drag.left),
      (ex + h / 2, _Drag.right),
    ]) {
      final hot = active == edge || active == _Drag.move;
      final len = math.min(hot ? 22.0 : 14.0, size.height * 0.5);
      canvas.drawLine(
        Offset(cx, mid - len / 2),
        Offset(cx, mid + len / 2),
        grip,
      );
    }

    final px = progressX;
    if (px != null) {
      canvas.drawLine(
        Offset(px, top + 4),
        Offset(px, bottom - 4),
        Paint()
          ..color = StikioColors.encre
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_TrimPainter old) =>
      old.sx != sx ||
      old.ex != ex ||
      old.progressX != progressX ||
      old.active != active ||
      old.peaks != peaks;
}
