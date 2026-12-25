import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../l10n/locale_controller.dart';
import '../theme/stikio_theme.dart';
import 'trim_timeline.dart' show formatTrimMs;

/// Découpe d'un son, comme une vidéo dans les statuts WhatsApp.
///
/// * tirer une poignée : allonger ou raccourcir. Au maximum, le passage glisse
///   avec le doigt au lieu de s'arrêter ;
/// * glisser le passage : le déplacer. Près d'un bord, le son défile ;
/// * glisser à côté : faire défiler le son sous le passage ;
/// * barre du bas (son long) : aller vite ailleurs.
///
/// Un son long n'est montré que par tranche : sur une chanson entière, un
/// passage de 5 s ne ferait que quelques points de large.
class AudioTrimmer extends StatefulWidget {
  const AudioTrimmer({
    super.key,
    required this.peaks,
    required this.totalMs,
    required this.startMs,
    required this.durationMs,
    required this.onChanged,
    this.onChangeEnd,
    this.onView,
    this.minMs = 500,
    this.maxMs = 10000,
    this.progress,
    this.height = 76,
  });

  /// Largeur d'une poignée (px), de part et d'autre de la sélection.
  static const double handleWidth = 14;
  static const double overviewHeight = 18;
  static const double _gap = 6;

  /// Crêtes 0..1 réparties sur tout le son ; négatif : pas encore chargé.
  final List<double> peaks;
  final int totalMs;
  final int startMs;
  final int durationMs;

  /// Pendant le geste, à chaque mouvement.
  final void Function(int startMs, int durationMs) onChanged;

  /// Doigt levé, si le passage a changé.
  final void Function(int startMs, int durationMs)? onChangeEnd;

  /// Instant au milieu de la partie visible (à charger en premier).
  final ValueChanged<int>? onView;
  final int minMs;
  final int maxMs;

  /// Avancement de la lecture dans la sélection (0..1), ou null.
  final double? progress;
  final double height;

  @override
  State<AudioTrimmer> createState() => _AudioTrimmerState();
}

enum _Drag { move, left, right, scroll, overview }

class _AudioTrimmerState extends State<AudioTrimmer>
    with SingleTickerProviderStateMixin {
  static const double _h = AudioTrimmer.handleWidth;
  static const double _edge = 26;

  /// Distance (px) à pousser au-delà du bord pour défiler à pleine vitesse.
  static const double _push = 80;

  late double _start = widget.startMs.toDouble();
  late double _dur = widget.durationMs.toDouble();

  /// Début de la partie visible (ms).
  double _view = 0;
  double _width = 0;

  int? _pointer;
  _Drag? _drag;
  bool _moved = false;
  double _downX = 0;
  double _x = 0;

  /// Écart entre le doigt et ce qu'il tient, pour que rien ne saute.
  double _grab = 0;
  bool _full = false;

  late final Ticker _ticker = createTicker(_autoScroll);
  Duration _lastTick = Duration.zero;

  double get _total => math.max(1, widget.totalMs).toDouble();
  bool get _locked => widget.totalMs <= widget.minMs;
  bool get _long => _total > widget.maxMs * 2.5;
  double get _span => _long ? widget.maxMs * 2.0 : _total;
  double get _track => math.max(1, _width - 2 * _h);
  double get _msPerPx => _span / _track;
  double get _maxView => _total - _span;
  double get _minDur => math.min(widget.minMs, _total).toDouble();
  double get _maxDur => math.min(widget.maxMs, _total).toDouble();

  /// Début demandé par le doigt quand il déplace le passage.
  double get _wanted => _msAt(_x) - _grab;
  double get _viewEnd => _view + _span;

  double _xOf(double ms) => _h + (ms - _view) / _msPerPx;
  double _msAt(double x) => _view + (x - _h) * _msPerPx;

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(AudioTrimmer old) {
    super.didUpdateWidget(old);
    if (_drag != null) return;
    _start = widget.startMs.toDouble();
    _dur = widget.durationMs.toDouble();
    if (old.startMs != widget.startMs ||
        old.durationMs != widget.durationMs ||
        old.totalMs != widget.totalMs) {
      _reveal();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  /// Ramène le passage dans la partie visible.
  void _reveal() {
    if (_start < _view || _start + _dur > _view + _span) {
      _view = _start + _dur / 2 - _span / 2;
    }
    _view = _view.clamp(0.0, _maxView);
  }

  // ------------------------------------------------------------------ gestes

  void _down(PointerDownEvent e) {
    if (_pointer != null || _locked) return;
    _pointer = e.pointer;
    _x = _downX = e.localPosition.dx;
    _moved = false;
    _full = _dur >= _maxDur - 1;
    final onOverview = _long && e.localPosition.dy > widget.height;
    final sx = _xOf(_start);
    final ex = _xOf(_start + _dur);
    final inner = math.min(10.0, (ex - sx) / 4);
    if (onOverview) {
      _drag = _Drag.overview;
    } else if (_x <= sx + inner && _x >= sx - _h - 16) {
      _drag = _Drag.left;
      _grab = _x - sx;
    } else if (_x >= ex - inner && _x <= ex + _h + 16) {
      _drag = _Drag.right;
      _grab = _x - ex;
    } else if (_x > sx && _x < ex) {
      _drag = _Drag.move;
      _grab = _msAt(_x) - _start;
    } else {
      _drag = _long ? _Drag.scroll : _Drag.move;
      _grab = _dur / 2;
    }
    setState(() {});
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final x = e.localPosition.dx;
    if (!_moved && (x - _downX).abs() < 2) return;
    _moved = true;
    final dx = x - _x;
    _x = x;
    if (_drag == _Drag.scroll) {
      final before = _view;
      _view = (_view - dx * _msPerPx).clamp(0.0, _maxView);
      _set(_start + _view - before, _dur);
    } else {
      _apply();
    }
    if (_pull() != 0 && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    if (!_moved && e is PointerUpEvent) {
      final outside = _x < _xOf(_start) - _h || _x > _xOf(_start + _dur) + _h;
      if (_drag == _Drag.overview) {
        _apply();
      } else if (outside && (_drag == _Drag.move || _drag == _Drag.scroll)) {
        // Toucher à côté : le passage vient sous le doigt.
        _set(_msAt(_x) - _dur / 2, _dur);
      }
    }
    _ticker.stop();
    _pointer = null;
    setState(() {
      _drag = null;
      _reveal();
    });
    final s = _start.round();
    final d = _dur.round();
    if (s != widget.startMs || d != widget.durationMs || _moved) {
      widget.onChangeEnd?.call(s, d);
    }
  }

  /// Place ce que tient le doigt sous [_x].
  void _apply() {
    final end = _start + _dur;
    switch (_drag) {
      case _Drag.move:
        // Le passage reste dans la partie visible : arrivé au bord, c'est le
        // son qui défile dessous.
        _set(_wanted.clamp(_view, math.max(_view, _viewEnd - _dur)), _dur);
      case _Drag.left:
        final s = _msAt(_x - _grab)
            .clamp(_view, math.max(_view, end - _minDur))
            .toDouble();
        _set(s, math.min(end - s, _maxDur));
      case _Drag.right:
        final e = _msAt(_x - _grab)
            .clamp(math.min(_start + _minDur, _viewEnd), _viewEnd);
        final s = math.max(_start, e - _maxDur);
        _set(s, e - s);
      case _Drag.overview:
        final ms = (_x - _h) / _track * _total;
        _start = (ms - _dur / 2).clamp(0.0, math.max(0.0, _total - _dur));
        _view = (_start + _dur / 2 - _span / 2).clamp(0.0, _maxView);
        _set(_start, _dur, force: true);
      case _Drag.scroll || null:
    }
  }

  void _set(double start, double dur, {bool force = false}) {
    final s = start.clamp(0.0, math.max(0.0, _total - dur)).toDouble();
    final full = dur >= _maxDur - 1;
    if (full && !_full) HapticFeedback.lightImpact();
    _full = full;
    if (!force && s == _start && dur == _dur) {
      setState(() {});
      return;
    }
    setState(() {
      _start = s;
      _dur = dur;
    });
    widget.onChanged(s.round(), dur.round());
    if (_long) widget.onView?.call((_view + _span / 2).round());
  }

  /// Force du défilement automatique : −1 (vers le début) à 1, 0 sinon. Le
  /// passage pousse contre le bord, ou le doigt va vers le bord (le toucher ne
  /// suffit pas).
  double _pull() {
    if (!_moved || !_long || _drag == _Drag.scroll || _drag == _Drag.overview) {
      return 0;
    }
    var right = _x > _downX ? (_x - (_width - _h - _edge)) / _edge : 0.0;
    var left = _x < _downX ? (_h + _edge - _x) / _edge : 0.0;
    if (_drag == _Drag.move) {
      final over = (_wanted + _dur - _viewEnd) / _msPerPx;
      final under = (_view - _wanted) / _msPerPx;
      right = math.max(right, over / _push);
      left = math.max(left, under / _push);
    }
    if (right > 0 && _view < _maxView) return math.min(1.0, right);
    if (left > 0 && _view > 0) return -math.min(1.0, left);
    return 0;
  }

  void _autoScroll(Duration elapsed) {
    final pull = _pull();
    if (pull == 0) {
      _ticker.stop();
      return;
    }
    final dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    // Lent si l'on pousse à peine, de plus en plus vite sinon.
    final speed = _span * math.min(2, 0.4 + elapsed.inMilliseconds / 2000);
    _view = (_view + pull * pull.abs() * speed * dt).clamp(0.0, _maxView);
    _apply();
  }

  void _nudge(int ms) {
    _set(_start + ms, _dur);
    setState(_reveal);
    widget.onChangeEnd?.call(_start.round(), _dur.round());
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        _width = c.maxWidth;
        final sx = _xOf(_start);
        final ex = _xOf(_start + _dur);
        final progress = widget.progress;
        String at(double ms) => formatTrimMs(ms.round());
        String range(double by) {
          final s = (_start + by).clamp(0.0, math.max(0.0, _total - _dur));
          return '${at(s.toDouble())} – ${at(s + _dur)}';
        }

        return Semantics(
          label: context.l.cut,
          value: range(0),
          increasedValue: range(500),
          decreasedValue: range(-500),
          onIncrease: _locked ? null : () => _nudge(500),
          onDecrease: _locked ? null : () => _nudge(-500),
          // Le geste est pris dès le premier contact : sinon le panneau qui
          // défile autour le garde, et le passage décroche du doigt.
          child: RawGestureDetector(
            gestures: {
              EagerGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                    EagerGestureRecognizer.new,
                    (_) {},
                  ),
            },
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CustomPaint(
                    size: Size(_width, widget.height),
                    painter: _TrimPainter(
                      peaks: widget.peaks,
                      total: _total,
                      view: _view,
                      span: _span,
                      sx: sx,
                      ex: ex,
                      progressX: progress == null || progress <= 0
                          ? null
                          : sx + (ex - sx) * progress.clamp(0.0, 1.0),
                      active: _drag,
                    ),
                  ),
                  if (_long) ...[
                    const SizedBox(height: AudioTrimmer._gap),
                    RepaintBoundary(
                      child: CustomPaint(
                        size: Size(_width, AudioTrimmer.overviewHeight),
                        painter: _OverviewPainter(
                          peaks: widget.peaks,
                          from: _view / _total,
                          to: (_view + _span) / _total,
                          selFrom: _start / _total,
                          selTo: (_start + _dur) / _total,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Plus haute crête de [peaks] entre deux fractions 0..1 du son ; −1 : pas
/// encore chargé.
double _peakBetween(List<double> peaks, double a, double b) {
  if (peaks.isEmpty) return -1;
  final from = (a * peaks.length).floor().clamp(0, peaks.length - 1);
  final to = math.min(
    peaks.length,
    math.max(from + 1, (b * peaks.length).ceil()),
  );
  var top = -1.0;
  for (var i = from; i < to; i++) {
    top = math.max(top, peaks[i]);
  }
  return top;
}

class _TrimPainter extends CustomPainter {
  _TrimPainter({
    required this.peaks,
    required this.total,
    required this.view,
    required this.span,
    required this.sx,
    required this.ex,
    required this.progressX,
    required this.active,
  });

  final List<double> peaks;
  final double total;
  final double view;
  final double span;
  final double sx;
  final double ex;
  final double? progressX;
  final _Drag? active;

  @override
  void paint(Canvas canvas, Size size) {
    const h = AudioTrimmer.handleWidth;
    const border = 3.0;
    const top = border;
    final bottom = size.height - border;
    final mid = size.height / 2;
    const left = h;
    final right = math.max(left + 1, size.width - h);
    final track = RRect.fromLTRBR(
      left,
      top,
      right,
      bottom,
      const Radius.circular(8),
    );

    canvas.drawRRect(
      track,
      Paint()..color = StikioColors.lavande.withValues(alpha: 0.6),
    );

    // Forme d'onde : violette dans la sélection, grisée en dehors. Les barres
    // sont attachées au temps, pas à l'écran : elles défilent avec le son.
    const pitch = 4.5;
    final msPerBar = span / (right - left) * pitch;
    final amp0 = (bottom - top) / 2 - 5;
    final on = Paint()..color = StikioColors.violet;
    final off = Paint()..color = StikioColors.encre.withValues(alpha: 0.2);
    final waiting = Paint()
      ..color = StikioColors.violet.withValues(alpha: 0.18);
    canvas.save();
    canvas.clipRRect(track);
    for (var k = (view / msPerBar).floor(); ; k++) {
      final t = k * msPerBar;
      final x = left + (t - view) / msPerBar * pitch + pitch / 2;
      if (x > right || t >= total) break;
      final v = _peakBetween(peaks, t / total, (t + msPerBar) / total);
      final amp = math.max(0.06, v) * amp0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, mid), width: 2.7, height: amp * 2),
          const Radius.circular(2),
        ),
        v < 0
            ? waiting
            : x >= sx && x <= ex
            ? on
            : off,
      );
    }
    canvas.restore();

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
      old.view != view ||
      old.span != span ||
      old.total != total ||
      old.progressX != progressX ||
      old.active != active ||
      old.peaks != peaks;
}

/// Son entier en petit : la partie visible encadrée, le passage en violet.
class _OverviewPainter extends CustomPainter {
  _OverviewPainter({
    required this.peaks,
    required this.from,
    required this.to,
    required this.selFrom,
    required this.selTo,
  });

  final List<double> peaks;
  final double from;
  final double to;
  final double selFrom;
  final double selTo;

  @override
  void paint(Canvas canvas, Size size) {
    const h = AudioTrimmer.handleWidth;
    final w = math.max(1.0, size.width - 2 * h);
    final mid = size.height / 2;
    const pitch = 3.0;
    final bars = math.max(1, (w / pitch).floor());
    final on = Paint()..color = StikioColors.violet;
    final off = Paint()..color = StikioColors.encre.withValues(alpha: 0.22);
    for (var i = 0; i < bars; i++) {
      final a = i / bars;
      final b = (i + 1) / bars;
      final amp = math.max(0.12, _peakBetween(peaks, a, b)) * (mid - 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(h + (a + b) / 2 * w, mid),
            width: 1.8,
            height: amp * 2,
          ),
          const Radius.circular(1),
        ),
        b > selFrom && a < selTo ? on : off,
      );
    }
    // Au moins 8 points de large, pour rester visible sur un son très long.
    final c = h + (from + to) / 2 * w;
    final half = math.max(4.0, (to - from) * w / 2);
    canvas.drawRRect(
      RRect.fromLTRBR(
        c - half,
        1,
        c + half,
        size.height - 1,
        const Radius.circular(4),
      ),
      Paint()
        ..color = StikioColors.soleil
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_OverviewPainter old) =>
      old.from != from ||
      old.to != to ||
      old.selFrom != selFrom ||
      old.selTo != selTo ||
      old.peaks != peaks;
}
