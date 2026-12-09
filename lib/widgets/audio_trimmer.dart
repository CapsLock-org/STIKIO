import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';

import '../theme/stikio_theme.dart';

/// Forme d'onde avec une fenêtre de sélection déplaçable et redimensionnable.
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
  static const double _handleHit = 26;
  _Drag? _drag;
  double _grabMs = 0;

  int get _total => math.max(1, widget.totalMs);
  bool get _locked => widget.totalMs <= widget.minMs;

  void _start(Offset p, double w) {
    if (_locked) return;
    final sx = widget.startMs / _total * w;
    final ex = (widget.startMs + widget.durationMs) / _total * w;
    final ms = p.dx / w * _total;
    if ((p.dx - sx).abs() <= _handleHit) {
      _drag = _Drag.left;
    } else if ((p.dx - ex).abs() <= _handleHit) {
      _drag = _Drag.right;
    } else {
      _drag = _Drag.move;
      if (p.dx < sx || p.dx > ex) {
        // Toucher hors sélection : on la centre sur le doigt.
        _grabMs = widget.durationMs / 2;
        _apply(ms, w);
        return;
      }
      _grabMs = ms - widget.startMs;
    }
  }

  void _apply(double ms, double w) {
    ms = ms.clamp(0.0, _total.toDouble());
    var start = widget.startMs.toDouble();
    var dur = widget.durationMs.toDouble();
    final maxDur = math.min(widget.maxMs, _total).toDouble();
    final minDur = math.min(widget.minMs, _total).toDouble();
    switch (_drag) {
      case _Drag.move:
        start = (ms - _grabMs).clamp(0.0, math.max(0.0, _total - dur));
      case _Drag.left:
        final end = start + dur;
        final lo = math.max(0.0, end - maxDur);
        final hi = math.max(lo, end - minDur);
        start = ms.clamp(lo, hi);
        dur = end - start;
      case _Drag.right:
        final lo = start + minDur;
        final hi = math.max(lo, math.min(_total.toDouble(), start + maxDur));
        dur = ms.clamp(lo, hi) - start;
      case null:
        return;
    }
    widget.onChanged(start.round(), dur.round());
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          // Le glissement part du point touché (sinon la fenêtre « décroche » du doigt).
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: (d) => _start(d.localPosition, w),
          onHorizontalDragUpdate: (d) => _apply(d.localPosition.dx / w * _total, w),
          onHorizontalDragEnd: (_) {
            _drag = null;
            widget.onChangeEnd?.call();
          },
          onTapUp: (d) {
            if (_locked) return;
            _start(d.localPosition, w);
            _drag = null;
            widget.onChangeEnd?.call();
          },
          child: SizedBox(
            height: widget.height,
            width: w,
            child: CustomPaint(
              painter: _TrimPainter(
                peaks: widget.peaks,
                start: widget.startMs / _total,
                end: (widget.startMs + widget.durationMs) / _total,
                progress: widget.progress,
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
    required this.start,
    required this.end,
    this.progress,
  });

  final List<double> peaks;
  final double start;
  final double end;
  final double? progress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final mid = h / 2;
    final n = math.max(1, peaks.length);
    final barW = w / n;
    final sx = start * w;
    final ex = end * w;

    final bg = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14));
    canvas.drawRRect(bg, Paint()..color = StikioColors.lavande.withValues(alpha: 0.6));

    final on = Paint()..color = StikioColors.violet;
    final off = Paint()..color = StikioColors.encre.withValues(alpha: 0.22);
    for (var i = 0; i < peaks.length; i++) {
      final x = i * barW + barW / 2;
      final amp = math.max(0.06, peaks[i]) * (h / 2 - 8);
      final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, mid), width: math.max(1.5, barW * 0.6), height: amp * 2),
        const Radius.circular(2),
      );
      canvas.drawRRect(r, x >= sx && x <= ex ? on : off);
    }

    // Fenêtre de sélection.
    final sel = RRect.fromRectAndRadius(
      Rect.fromLTRB(sx, 1.5, ex, h - 1.5),
      const Radius.circular(12),
    );
    canvas.drawRRect(sel, Paint()..color = StikioColors.soleil.withValues(alpha: 0.16));
    canvas.drawRRect(
      sel,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = StikioColors.violet,
    );
    // Poignées.
    final handle = Paint()..color = StikioColors.violet;
    for (final x in [sx, ex]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, mid), width: 8, height: h * 0.46),
          const Radius.circular(4),
        ),
        handle,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, mid), width: 2.5, height: h * 0.22),
          const Radius.circular(2),
        ),
        Paint()..color = StikioColors.white,
      );
    }

    final p = progress;
    if (p != null && p > 0) {
      final px = sx + (ex - sx) * p.clamp(0.0, 1.0);
      canvas.drawLine(
        Offset(px, 6),
        Offset(px, h - 6),
        Paint()
          ..color = StikioColors.soleilDark
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_TrimPainter old) =>
      old.start != start || old.end != end || old.progress != progress || old.peaks != peaks;
}
