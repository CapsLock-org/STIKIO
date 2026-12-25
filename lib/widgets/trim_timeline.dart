import '../l10n/locale_controller.dart';

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/stikio_theme.dart';

/// Ce que l'on déplace sur la frise.
enum TrimEdge { start, end, window, playhead }

/// « 1,234 s », ou « 1:02,345 » au-delà d'une minute.
String formatTrimMs(int ms) {
  final v = math.max(0, ms);
  final m = v ~/ 60000;
  final s = (v % 60000) ~/ 1000;
  final frac = (v % 1000).toString().padLeft(3, '0');
  final sep = tr.localeName == 'fr' ? ',' : '.';
  return m > 0
      ? '$m:${s.toString().padLeft(2, "0")}$sep$frac'
      : '$s$sep$frac\u00A0s';
}

/// Frise de découpe : vignettes, passage gardé entre deux poignées, tête de
/// lecture.
///
/// * glisser une poignée : réglage rapide ; à la durée maximale, le passage
///   glisse avec elle (comme dans les statuts WhatsApp) ;
/// * glisser le passage : le décaler sans changer sa durée ;
/// * appui long puis glisser : réglage fin ([fineMsPerPixel] ms par point),
///   avec une règle graduée et la valeur à la milliseconde ;
/// * toucher ailleurs : déplacer la tête de lecture.
class TrimTimeline extends StatefulWidget {
  const TrimTimeline({
    super.key,
    required this.durationMs,
    required this.startMs,
    required this.endMs,
    required this.onChanged,
    this.positionMs,
    this.thumbnails = const [],
    this.minLengthMs = 300,
    this.maxLengthMs = 5000,
    this.fineMsPerPixel = 2.0,
    this.onEditStart,
    this.onEditEnd,
    this.onSeek,
  });

  final int durationMs;
  final int startMs;
  final int endMs;

  /// Tête de lecture (null : masquée).
  final int? positionMs;
  final List<Uint8List> thumbnails;
  final int minLengthMs;
  final int maxLengthMs;

  /// Réglage fin : millisecondes par point de déplacement du doigt.
  final double fineMsPerPixel;

  final void Function(int startMs, int endMs, TrimEdge edge) onChanged;
  final void Function(TrimEdge edge, bool fine)? onEditStart;
  final void Function(TrimEdge edge)? onEditEnd;

  /// Tête de lecture déplacée par l'utilisateur.
  final ValueChanged<int>? onSeek;

  static const double handleWidth = 16;
  static const double stripHeight = 56;
  static const double topHeight = 46;

  @override
  State<TrimTimeline> createState() => _TrimTimelineState();
}

class _TrimTimelineState extends State<TrimTimeline> {
  static const double _h = TrimTimeline.handleWidth;
  static const double _stripTop = 6;

  double _width = 0;
  TrimEdge? _edge;
  bool _fine = false;
  double _downX = 0;
  int _originMs = 0;
  int _originEndMs = 0;

  /// Valeur en cours de réglage (affichée au-dessus de la frise).
  int? _liveMs;
  int _lastTick = 0;
  bool _atLimit = false;

  double get _track => math.max(1, _width - 2 * _h);
  int get _dur => math.max(1, widget.durationMs);
  double _x(int ms) => _h + ms / _dur * _track;
  int _msAt(double x) =>
      ((x - _h) / _track * _dur).round().clamp(0, widget.durationMs);

  double get _coarsePerPx => _dur / _track;

  /// Jamais plus grossier qu'un tiers du réglage rapide (vidéos très courtes).
  double get _finePerPx => math.min(widget.fineMsPerPixel, _coarsePerPx / 3);

  int _clampStart(int raw, int end) =>
      raw.clamp(0, math.max(0, end - widget.minLengthMs));

  int _clampEnd(int raw, int start) => raw.clamp(
    math.min(widget.durationMs, start + widget.minLengthMs),
    widget.durationMs,
  );

  /// Déplace un bord ; l'autre suit au-delà de la durée maximale.
  void _setEdge(TrimEdge edge, int value) {
    final s = widget.startMs;
    final e = widget.endMs;
    if (edge == TrimEdge.start) {
      widget.onChanged(value, math.min(e, value + widget.maxLengthMs), edge);
    } else {
      widget.onChanged(math.max(s, value - widget.maxLengthMs), value, edge);
    }
  }

  TrimEdge _pick(double x) {
    final xs = _x(widget.startMs);
    final xe = _x(widget.endMs);
    final inner = math.min(10.0, (xe - xs) / 4);
    final nearStart = x >= xs - _h - 14 && x <= xs + inner;
    final nearEnd = x >= xe - inner && x <= xe + _h + 14;
    if (nearStart && nearEnd) {
      return (x - (xs - _h / 2)).abs() <= (x - (xe + _h / 2)).abs()
          ? TrimEdge.start
          : TrimEdge.end;
    }
    if (nearStart) return TrimEdge.start;
    if (nearEnd) return TrimEdge.end;
    if (x > xs && x < xe) return TrimEdge.window;
    return TrimEdge.playhead;
  }

  void _begin(double x, {required bool fine}) {
    final edge = _pick(x);
    _edge = edge;
    _fine = fine;
    _downX = x;
    _atLimit = false;
    switch (edge) {
      case TrimEdge.start:
        _originMs = widget.startMs;
      case TrimEdge.end:
        _originMs = widget.endMs;
      case TrimEdge.window:
        _originMs = widget.startMs;
        _originEndMs = widget.endMs;
      case TrimEdge.playhead:
        _originMs = fine ? (widget.positionMs ?? _msAt(x)) : _msAt(x);
    }
    _lastTick = _originMs ~/ 50;
    if (fine) HapticFeedback.mediumImpact();
    widget.onEditStart?.call(edge, fine);
    if (edge == TrimEdge.playhead) widget.onSeek?.call(_originMs);
    setState(() => _liveMs = _originMs);
  }

  /// [dx] : déplacement horizontal total depuis l'appui.
  void _move(double dx) {
    final edge = _edge;
    if (edge == null) return;
    final delta = (dx * (_fine ? _finePerPx : _coarsePerPx)).round();
    final int raw;
    final int value;
    switch (edge) {
      case TrimEdge.start:
        raw = _originMs + delta;
        value = _clampStart(raw, widget.endMs);
        if (value != widget.startMs) _setEdge(edge, value);
      case TrimEdge.end:
        raw = _originMs + delta;
        value = _clampEnd(raw, widget.startMs);
        if (value != widget.endMs) _setEdge(edge, value);
      case TrimEdge.window:
        final len = _originEndMs - _originMs;
        raw = _originMs + delta;
        value = raw.clamp(0, math.max(0, widget.durationMs - len));
        if (value != widget.startMs) widget.onChanged(value, value + len, edge);
      case TrimEdge.playhead:
        raw = _fine ? _originMs + delta : _msAt(_downX + dx);
        value = raw.clamp(0, widget.durationMs);
        widget.onSeek?.call(value);
    }
    final limited = value != raw;
    if (limited && !_atLimit) HapticFeedback.lightImpact();
    _atLimit = limited;
    if (_fine && value ~/ 50 != _lastTick) {
      _lastTick = value ~/ 50;
      HapticFeedback.selectionClick();
    }
    setState(() => _liveMs = value);
  }

  void _finish() {
    final edge = _edge;
    if (edge == null) return;
    setState(() {
      _edge = null;
      _fine = false;
      _liveMs = null;
    });
    widget.onEditEnd?.call(edge);
  }

  void _tapUp(TapUpDetails d) {
    final edge = _pick(d.localPosition.dx);
    if (edge == TrimEdge.start || edge == TrimEdge.end) return;
    widget.onSeek?.call(_msAt(d.localPosition.dx));
  }

  /// Lecteur d'écran : ±100 ms par geste.
  void _nudge(TrimEdge edge, int delta) {
    _setEdge(
      edge,
      edge == TrimEdge.start
          ? _clampStart(widget.startMs + delta, widget.endMs)
          : _clampEnd(widget.endMs + delta, widget.startMs),
    );
    widget.onEditEnd?.call(edge);
  }

  TextStyle _digits(
    double size,
    Color color, {
    FontWeight weight = FontWeight.w700,
  }) => GoogleFonts.dmSans(
    fontSize: size,
    fontWeight: weight,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth;
        final xs = _x(widget.startMs);
        final xe = _x(widget.endMs);
        final pos = _edge == TrimEdge.playhead ? _liveMs : widget.positionMs;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: TrimTimeline.topHeight, child: _buildTop()),
            SizedBox(
              height: TrimTimeline.stripHeight + 2 * _stripTop,
              child: RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: {
                  TapGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        TapGestureRecognizer
                      >(TapGestureRecognizer.new, (r) => r.onTapUp = _tapUp),
                  HorizontalDragGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        HorizontalDragGestureRecognizer
                      >(
                        HorizontalDragGestureRecognizer.new,
                        (r) => r
                          ..dragStartBehavior = DragStartBehavior.down
                          ..onStart = ((d) =>
                              _begin(d.localPosition.dx, fine: false))
                          ..onUpdate = ((d) =>
                              _move(d.localPosition.dx - _downX))
                          ..onEnd = ((_) => _finish())
                          ..onCancel = (() {
                            if (!_fine) _finish();
                          }),
                      ),
                  LongPressGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        LongPressGestureRecognizer
                      >(
                        () => LongPressGestureRecognizer(
                          duration: const Duration(milliseconds: 300),
                        ),
                        (r) => r
                          ..onLongPressStart = ((d) =>
                              _begin(d.localPosition.dx, fine: true))
                          ..onLongPressMoveUpdate = ((d) =>
                              _move(d.offsetFromOrigin.dx))
                          ..onLongPressEnd = ((_) => _finish())
                          ..onLongPressCancel = (() {
                            if (_fine) _finish();
                          }),
                      ),
                },
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: _h,
                      right: _h,
                      top: _stripTop,
                      height: TrimTimeline.stripHeight,
                      child: RepaintBoundary(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: _buildStrip(),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _TrimPainter(
                          xs: xs,
                          xe: xe,
                          handle: _h,
                          top: _stripTop,
                          height: TrimTimeline.stripHeight,
                          trackLeft: _h,
                          trackRight: _width - _h,
                          playheadX: pos == null ? null : _x(pos),
                          active: _edge,
                          fine: _fine,
                        ),
                      ),
                    ),
                    Positioned(
                      left: xs - _h - 6,
                      width: _h + 12,
                      top: 0,
                      bottom: 0,
                      child: _handleSemantics(
                        TrimEdge.start,
                        tr.trimStart,
                        widget.startMs,
                      ),
                    ),
                    Positioned(
                      left: xe - 6,
                      width: _h + 12,
                      top: 0,
                      bottom: 0,
                      child: _handleSemantics(
                        TrimEdge.end,
                        tr.trimEnd,
                        widget.endMs,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            _buildLabels(),
          ],
        );
      },
    );
  }

  Widget _handleSemantics(TrimEdge edge, String label, int ms) {
    int after(int delta) => edge == TrimEdge.start
        ? _clampStart(widget.startMs + delta, widget.endMs)
        : _clampEnd(widget.endMs + delta, widget.startMs);
    return Semantics(
      label: label,
      value: formatTrimMs(ms),
      increasedValue: formatTrimMs(after(100)),
      decreasedValue: formatTrimMs(after(-100)),
      onIncrease: () => _nudge(edge, 100),
      onDecrease: () => _nudge(edge, -100),
      child: const SizedBox.expand(),
    );
  }

  Widget _buildStrip() {
    final thumbs = widget.thumbnails;
    if (thumbs.isEmpty) return const ColoredBox(color: StikioColors.lavande);
    return Row(
      children: [
        for (final t in thumbs)
          Expanded(
            child: Image.memory(
              t,
              fit: BoxFit.cover,
              height: TrimTimeline.stripHeight,
              gaplessPlayback: true,
            ),
          ),
      ],
    );
  }

  Widget _buildTop() {
    final edge = _edge;
    if (edge == null) {
      return Row(
        key: const ValueKey('trim-hint'),
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.touch_app_rounded,
            size: 16,
            color: StikioColors.encreDouce,
          ),
          const SizedBox(width: 6),
          Text(context.l.trimHint, style: StikioTypography.caption(context)),
        ],
      );
    }
    final ms =
        _liveMs ??
        switch (edge) {
          TrimEdge.end => widget.endMs,
          TrimEdge.playhead => widget.positionMs ?? 0,
          _ => widget.startMs,
        };
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: _fine ? StikioColors.violet : StikioColors.encre,
        borderRadius: BorderRadius.circular(StikioRadius.pill),
      ),
      child: Text(formatTrimMs(ms), style: _digits(13.5, StikioColors.white)),
    );
    if (!_fine) {
      return Align(alignment: Alignment.bottomCenter, child: pill);
    }
    return Stack(
      key: const ValueKey('trim-fine'),
      children: [
        Positioned.fill(
          top: 22,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => const LinearGradient(
              colors: [
                Color(0x00000000),
                Color(0xFF000000),
                Color(0xFF000000),
                Color(0x00000000),
              ],
              stops: [0, 0.25, 0.75, 1],
            ).createShader(r),
            child: CustomPaint(
              painter: _RulerPainter(centerMs: ms, msPerPx: _finePerPx),
            ),
          ),
        ),
        Align(alignment: Alignment.topCenter, child: pill),
      ],
    );
  }

  Widget _buildLabels() {
    final edge = _edge;
    final startHot = edge == TrimEdge.start || edge == TrimEdge.window;
    final endHot = edge == TrimEdge.end || edge == TrimEdge.window;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Text(
            formatTrimMs(widget.startMs),
            style: _digits(
              13,
              startHot ? StikioColors.violet : StikioColors.encreDouce,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: StikioColors.lavande,
              borderRadius: BorderRadius.circular(StikioRadius.pill),
            ),
            child: Text(
              formatTrimMs(widget.endMs - widget.startMs),
              style: _digits(14, StikioColors.violet, weight: FontWeight.w800),
            ),
          ),
          const Spacer(),
          Text(
            formatTrimMs(widget.endMs),
            style: _digits(
              13,
              endHot ? StikioColors.violet : StikioColors.encreDouce,
            ),
          ),
        ],
      ),
    );
  }
}

/// Voile hors du passage, cadre jaune à poignées, tête de lecture.
class _TrimPainter extends CustomPainter {
  _TrimPainter({
    required this.xs,
    required this.xe,
    required this.handle,
    required this.top,
    required this.height,
    required this.trackLeft,
    required this.trackRight,
    required this.playheadX,
    required this.active,
    required this.fine,
  });

  final double xs;
  final double xe;
  final double handle;
  final double top;
  final double height;
  final double trackLeft;
  final double trackRight;
  final double? playheadX;
  final TrimEdge? active;
  final bool fine;

  @override
  void paint(Canvas canvas, Size size) {
    final bottom = top + height;
    final mid = top + height / 2;

    canvas.save();
    canvas.clipRRect(
      RRect.fromLTRBR(
        trackLeft,
        top,
        trackRight,
        bottom,
        const Radius.circular(10),
      ),
    );
    final scrim = Paint()..color = StikioColors.encre.withValues(alpha: 0.58);
    if (xs > trackLeft) {
      canvas.drawRect(Rect.fromLTRB(trackLeft, top, xs, bottom), scrim);
    }
    if (xe < trackRight) {
      canvas.drawRect(Rect.fromLTRB(xe, top, trackRight, bottom), scrim);
    }
    canvas.restore();

    final frame = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(
        RRect.fromLTRBR(
          xs - handle,
          top - 3,
          xe + handle,
          bottom + 3,
          const Radius.circular(10),
        ),
      )
      ..addRRect(
        RRect.fromLTRBR(
          xs,
          top + 1,
          math.max(xs, xe),
          bottom - 1,
          const Radius.circular(3),
        ),
      );
    canvas.drawShadow(frame, StikioColors.encre, 2, false);
    canvas.drawPath(frame, Paint()..color = StikioColors.soleil);

    final grip = Paint()
      ..color = StikioColors.encre
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (final (cx, edge) in [
      (xs - handle / 2, TrimEdge.start),
      (xe + handle / 2, TrimEdge.end),
    ]) {
      final hot = active == edge || active == TrimEdge.window;
      final len = hot ? 24.0 : 16.0;
      canvas.drawLine(
        Offset(cx, mid - len / 2),
        Offset(cx, mid + len / 2),
        grip,
      );
      if (fine && active == edge) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(cx, mid),
              width: handle + 12,
              height: height + 16,
            ),
            const Radius.circular(12),
          ),
          Paint()
            ..color = StikioColors.violet
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
      }
    }

    final px = playheadX;
    if (px != null) {
      final x = px.clamp(trackLeft, trackRight).toDouble();
      final bar = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x, mid),
          width: 3.5,
          height: height + 12,
        ),
        const Radius.circular(2),
      );
      canvas.drawRRect(
        bar.shift(const Offset(0, 1)),
        Paint()..color = const Color(0x40000000),
      );
      canvas.drawRRect(bar, Paint()..color = StikioColors.white);
    }
  }

  @override
  bool shouldRepaint(_TrimPainter old) =>
      old.xs != xs ||
      old.xe != xe ||
      old.playheadX != playheadX ||
      old.active != active ||
      old.fine != fine ||
      old.trackRight != trackRight;
}

/// Règle du réglage fin : un trait toutes les 10 ms, plus long toutes les
/// 50 et 100 ms ; elle défile sous le repère central.
class _RulerPainter extends CustomPainter {
  _RulerPainter({required this.centerMs, required this.msPerPx});

  final int centerMs;
  final double msPerPx;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final base = size.height - 2;
    final span = cx * msPerPx;
    final first = ((centerMs - span) / 10).floor() * 10;
    final last = centerMs + span;
    final minor = Paint()
      ..color = StikioColors.encreDouce.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    final major = Paint()
      ..color = StikioColors.encre
      ..strokeWidth = 1.5;
    for (var t = math.max(0, first); t <= last; t += 10) {
      final x = cx + (t - centerMs) / msPerPx;
      final len = t % 100 == 0 ? 14.0 : (t % 50 == 0 ? 9.0 : 5.0);
      canvas.drawLine(
        Offset(x, base - len),
        Offset(x, base),
        t % 100 == 0 ? major : minor,
      );
    }
    canvas.drawLine(
      Offset(cx, base - 20),
      Offset(cx, base + 2),
      Paint()
        ..color = StikioColors.violet
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.centerMs != centerMs || old.msPerPx != msPerPx;
}
