import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';

/// Splash animé de Stikio, posé par-dessus l'appli au démarrage à froid.
///
/// Il reprend l'écran natif à l'identique (pictogramme blanc sur violet), le
/// fait vivre (rebond, coin qui se soulève, barres qui dansent, ondes), écrit
/// « stikio », puis la feuille violette se décolle comme un autocollant pour
/// montrer l'appli. Il attend [ready] (au plus [BrandSplashPainter.maxWait] s) ;
/// un toucher l'abrège. Avec « Supprimer les animations » : simple fondu.
class BrandSplash extends StatefulWidget {
  const BrandSplash({super.key, required this.onDone, this.ready});

  /// Appelé à la fin : retirer le splash de l'arbre.
  final VoidCallback onDone;

  /// Chargement de l'appli : le splash ne part pas avant (erreur comprise).
  final Future<void>? ready;

  @override
  State<BrandSplash> createState() => _BrandSplashState();
}

class _BrandSplashState extends State<BrandSplash>
    with SingleTickerProviderStateMixin {
  final SplashClock _clock = SplashClock();
  late final Ticker _ticker;
  BrandWordmark? _wordmark;
  bool _ready = false;
  bool _reduced = false;
  bool _finished = false;

  /// Temps de l'animation (s), qui avance par pas bornés ([maxStep]).
  double _time = 0;

  @override
  void initState() {
    super.initState();
    final ready = widget.ready;
    if (ready == null) {
      _ready = true;
    } else {
      unawaited(
        ready.then((_) => _ready = true, onError: (Object _) => _ready = true),
      );
    }
    _ticker = createTicker(_onTick)..start();
    unawaited(_loadWordmark());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  Future<void> _loadWordmark() async {
    final word = GoogleFonts.bricolageGrotesque(
      fontSize: BrandWordmark.fontSize,
      height: 1.0,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.03 * BrandWordmark.fontSize,
      color: StikioColors.white,
    );
    final byline = GoogleFonts.dmSans(
      fontSize: 12,
      height: 1.0,
      fontWeight: FontWeight.w700,
      letterSpacing: 3.2,
      color: StikioColors.white.withValues(alpha: 0.8),
    );
    try {
      await GoogleFonts.pendingFonts([word, byline])
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Police pas prête : la police de secours fera l'affaire.
    }
    if (!mounted) return;
    setState(() => _wordmark = BrandWordmark(word: word, byline: byline));
  }

  /// Plus grand pas de l'animation entre deux images, en secondes. Au démarrage
  /// à froid, les premières images peuvent mettre des secondes à s'afficher
  /// (écran natif encore devant) : l'animation reprend là où elle était au lieu
  /// de sauter à la fin.
  static const double maxStep = 0.1;

  Duration? _lastTick;

  void _onTick(Duration elapsed) {
    final last = _lastTick;
    _lastTick = elapsed;
    if (last != null) {
      final step =
          (elapsed - last).inMicroseconds / Duration.microsecondsPerSecond;
      _time += math.min(step, maxStep);
    }
    final t = _time;
    // Le délai maximal, lui, se compte en temps réel.
    final waited = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final exitAt = _clock.exitAt;
    if (exitAt == null) {
      final intro = _reduced
          ? BrandSplashPainter.reducedHold
          : BrandSplashPainter.introEnd;
      if (t >= intro && (_ready || waited >= BrandSplashPainter.maxWait)) {
        _clock.exitAt = t;
      }
    } else {
      final length = _reduced
          ? BrandSplashPainter.reducedExit
          : BrandSplashPainter.exitDuration;
      if (t - exitAt >= length) {
        if (!_finished) {
          _finished = true;
          _ticker.stop();
          widget.onDone();
        }
        return;
      }
    }
    _clock.tick(t);
  }

  /// Un toucher lance tout de suite le décollage.
  void _skip() {
    _clock.exitAt ??= _clock.time;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    _wordmark?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: StikioSystemBars.splash,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _skip,
        child: Semantics(
          label: 'Stikio',
          child: RepaintBoundary(
            child: CustomPaint(
              painter: BrandSplashPainter(
                clock: _clock,
                wordmark: _wordmark,
                reduced: _reduced,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

/// Horloge du splash : temps écoulé et début du décollage, en secondes.
class SplashClock extends ChangeNotifier {
  double time = 0;
  double? exitAt;

  void tick(double t) {
    time = t;
    notifyListeners();
  }
}

/// « stikio » mis en page une fois, lettre par lettre (le « o » en jaune),
/// et la signature « BY CAPSLOCK ».
class BrandWordmark {
  BrandWordmark({required TextStyle word, required TextStyle byline}) {
    const text = 'stikio';
    final full = TextPainter(
      text: TextSpan(text: text, style: word),
      textDirection: TextDirection.ltr,
    )..layout();
    width = full.width;
    height = full.height;
    for (var i = 0; i < text.length; i++) {
      // Position de chaque lettre dans le mot entier : l'approche est gardée.
      lefts.add(full.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dx);
      final style = i == text.length - 1
          ? word.copyWith(color: StikioColors.soleil)
          : word;
      letters.add(
        TextPainter(
          text: TextSpan(text: text[i], style: style),
          textDirection: TextDirection.ltr,
        )..layout(),
      );
    }
    full.dispose();
    this.byline = TextPainter(
      text: TextSpan(text: 'BY CAPSLOCK', style: byline),
      textDirection: TextDirection.ltr,
    )..layout();
    bylineSpacing = byline.letterSpacing ?? 0;
  }

  static const double fontSize = 54;

  final List<TextPainter> letters = [];
  final List<double> lefts = [];
  late final double width;
  late final double height;
  late final TextPainter byline;
  late final double bylineSpacing;

  void dispose() {
    for (final l in letters) {
      l.dispose();
    }
    byline.dispose();
  }
}

/// Dessin du splash à l'instant [SplashClock.time] (dp).
class BrandSplashPainter extends CustomPainter {
  BrandSplashPainter({required this.clock, this.wordmark, this.reduced = false})
    : super(repaint: clock);

  final SplashClock clock;
  final BrandWordmark? wordmark;
  final bool reduced;

  /// Durée minimale de l'intro (s) avant le décollage.
  static const double introEnd = 2.2;

  /// Au-delà (s, temps réel), le splash part même si l'appli charge encore.
  static const double maxWait = 6.0;

  /// Durée du décollage final (s).
  static const double exitDuration = 0.8;

  /// Sans animation : pictogramme fixe, puis fondu (s).
  static const double reducedHold = 0.4;
  static const double reducedExit = 0.3;

  // Mise en page finale (dp) : pictogramme, mot et signature centrés ensemble.
  static const double _finalMarkScale = 0.72;
  static const double _markLift = 46;
  static const double _wordTop = 24;
  static const double _bylineTop = 86;

  static const Curve _peelCurve = Curves.easeInOutCubic;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.time;
    final exitAt = clock.exitAt;
    final bounds = Offset.zero & size;
    final center = bounds.center;

    if (reduced) {
      final fade = exitAt == null
          ? 0.0
          : _unit(t, exitAt, exitAt + reducedExit);
      canvas.saveLayer(
        bounds,
        Paint()..color = Color.fromRGBO(0, 0, 0, 1 - fade),
      );
      canvas.drawRect(bounds, Paint()..color = StikioBrand.splashBackground);
      _drawMark(canvas, center, StikioBrand.splashMarkSize, 0, 1, null);
      canvas.restore();
      return;
    }

    final peel = exitAt == null ? 0.0 : _unit(t, exitAt, exitAt + exitDuration);
    final sheet = _Peel.of(size, _peelCurve.transform(peel));

    canvas.save();
    if (sheet != null) canvas.clipPath(sheet.kept);
    canvas.drawRect(bounds, Paint()..color = StikioBrand.splashBackground);
    _drawContent(canvas, center, t, exitAt);
    canvas.restore();
    sheet?.paint(canvas, bounds);
  }

  void _drawContent(Canvas canvas, Offset center, double t, double? exitAt) {
    // Le pictogramme monte et rapetisse pour laisser la place au mot.
    final lift = Curves.easeInOutCubic.transform(_unit(t, 0.95, 1.40));
    final size =
        StikioBrand.splashMarkSize * _pop(t) * _lerp(1, _finalMarkScale, lift);
    final markCenter = center.translate(0, -_markLift * lift);
    final sound = _unit(t, 0.30, 0.65);

    _drawWaves(canvas, markCenter, size, t, exitAt, sound);
    _drawMark(canvas, markCenter, size, _wiggle(t), _flap(t), _bars(t, sound));
    _drawWordmark(canvas, center, t);
  }

  /// Ondes sonores de part et d'autre du sticker, qui s'éloignent en s'effaçant.
  void _drawWaves(
    Canvas canvas,
    Offset c,
    double markSize,
    double t,
    double? exitAt,
    double amount,
  ) {
    if (amount <= 0) return;
    const start = 0.45, period = 0.34, life = 1.0;
    final lastBirth =
        exitAt ?? t; // plus de nouvelles ondes pendant le décollage
    for (var j = math.max(0, ((t - life - start) / period).ceil()); ; j++) {
      final born = start + j * period;
      if (born > t || born > lastBirth) break;
      final p = (t - born) / life;
      if (p >= 1) continue;
      final r = markSize / 2 * (1.12 + 0.95 * Curves.easeOutCubic.transform(p));
      final alpha = math.pow(1 - p, 1.4) * 0.7 * amount;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = markSize * (0.055 - 0.035 * p)
        ..color = StikioColors.white.withValues(alpha: alpha);
      final rect = Rect.fromCircle(center: c, radius: r);
      canvas.drawArc(rect, -0.52, 1.04, false, paint);
      canvas.drawArc(rect, math.pi - 0.52, 1.04, false, paint);
    }
  }

  static void _drawMark(
    Canvas canvas,
    Offset c,
    double size,
    double angle,
    double flap,
    List<double>? bars,
  ) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    if (angle != 0) canvas.rotate(angle);
    canvas.scale(size / 120);
    canvas.translate(-60, -60);
    paintStikioMark(
      canvas,
      body: StikioColors.white,
      fold: StikioColors.soleil,
      wave: StikioColors.violet,
      bars: bars,
      flap: flap,
      depth: true,
    );
    canvas.restore();
  }

  /// « stikio » : chaque lettre pousse depuis sa ligne de base, l'une après l'autre.
  void _drawWordmark(Canvas canvas, Offset center, double t) {
    final wm = wordmark;
    if (wm == null) return;
    final top = center.dy + _wordTop;
    final left = center.dx - wm.width / 2;
    for (var i = 0; i < wm.letters.length; i++) {
      final from = 1.05 + 0.065 * i;
      final q = _unit(t, from, from + 0.42);
      if (q <= 0) continue;
      final letter = wm.letters[i];
      final scale = Curves.easeOutBack.transform(q);
      final rise = (1 - Curves.easeOutCubic.transform(q)) * 18;
      final alpha = (q * 3).clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(
        left + wm.lefts[i] + letter.width / 2,
        top + wm.height + rise,
      );
      canvas.scale(scale);
      canvas.translate(-letter.width / 2, -wm.height);
      if (alpha < 1) {
        canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
      }
      letter.paint(canvas, Offset.zero);
      if (alpha < 1) canvas.restore();
      canvas.restore();
    }
    final b = Curves.easeOut.transform(_unit(t, 1.55, 1.95));
    if (b <= 0) return;
    final by = wm.byline;
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, b));
    // L'espacement suit aussi la dernière lettre : on le retire pour centrer.
    by.paint(
      canvas,
      Offset(
        center.dx - (by.width - wm.bylineSpacing) / 2,
        center.dy + _bylineTop + (1 - b) * 6,
      ),
    );
    canvas.restore();
  }

  /// Arrivée : léger écrasement, saut, puis ressort amorti.
  static double _pop(double t) {
    if (t < 0.12) return 1;
    if (t < 0.30) {
      return _lerp(
        1,
        0.88,
        Curves.easeOutCubic.transform(_unit(t, 0.12, 0.30)),
      );
    }
    if (t < 0.56) {
      return _lerp(
        0.88,
        1.10,
        Curves.easeOutCubic.transform(_unit(t, 0.30, 0.56)),
      );
    }
    return 1 + 0.10 * _spring(t - 0.56);
  }

  /// Petit déhanché pendant le saut (radians).
  static double _wiggle(double t) {
    if (t < 0.12) return 0;
    if (t < 0.30) {
      return _lerp(
        0,
        -0.10,
        Curves.easeOutCubic.transform(_unit(t, 0.12, 0.30)),
      );
    }
    if (t < 0.56) {
      return _lerp(
        -0.10,
        0.07,
        Curves.easeInOutCubic.transform(_unit(t, 0.30, 0.56)),
      );
    }
    return 0.07 * _spring(t - 0.56);
  }

  /// Le coin se redresse pendant l'écrasement, puis se replie plus fort et revient.
  static double _flap(double t) {
    if (t < 0.12) return 1;
    if (t < 0.30) {
      return _lerp(
        1,
        0.55,
        Curves.easeOutCubic.transform(_unit(t, 0.12, 0.30)),
      );
    }
    if (t < 0.56) {
      return _lerp(
        0.55,
        1.18,
        Curves.easeOutCubic.transform(_unit(t, 0.30, 0.56)),
      );
    }
    return 1 + 0.18 * _spring(t - 0.56);
  }

  /// Oscillation amortie : 1 au départ, puis vers 0.
  static double _spring(double dt) =>
      math.exp(-6 * dt) * math.cos(2 * math.pi * 1.6 * dt);

  // Égaliseur : deux sinus par barre, fréquences et phases différentes.
  static const List<double> _f1 = [1.9, 2.6, 2.2, 2.9, 2.4];
  static const List<double> _f2 = [3.7, 4.3, 5.1, 3.9, 4.7];
  static const List<double> _p1 = [0.0, 1.3, 2.1, 0.7, 2.8];
  static const List<double> _p2 = [1.1, 0.2, 2.6, 1.9, 0.5];

  static List<double> _bars(double t, double amount) => List.generate(5, (i) {
    final v =
        0.34 * math.sin(2 * math.pi * _f1[i] * t + _p1[i]) +
        0.2 * math.sin(2 * math.pi * _f2[i] * t + _p2[i]);
    return 1 + amount * v;
  });

  @override
  bool shouldRepaint(BrandSplashPainter old) =>
      old.clock != clock || old.wordmark != wordmark || old.reduced != reduced;
}

/// Décollage de la feuille violette : pli à 45° parti du coin bas-droit.
class _Peel {
  _Peel._(this.kept, this.removed, this.flap, this.fold, this.travel);

  /// Partie encore collée, partie décollée (on y voit l'appli) et rabat.
  final Path kept;
  final Path removed;
  final Path flap;

  /// Point du pli le plus proche de l'origine, et distance déjà décollée.
  final Offset fold;
  final double travel;

  static const Offset _u = Offset(math.sqrt1_2, math.sqrt1_2);

  static _Peel? of(Size size, double progress) {
    if (progress <= 0) return null;
    final start = (size.width + size.height) * math.sqrt1_2; // pli sur le coin
    final c = _lerp(start, -8, progress);
    final q = _u * c;
    final v = Offset(-_u.dy, _u.dx);
    final big = (size.width + size.height) * 2;
    Path half(double side) => Path()
      ..addPolygon([
        q + v * big,
        q - v * big,
        q - v * big + _u * (big * side),
        q + v * big + _u * (big * side),
      ], true);
    final screen = Path()..addRect(Offset.zero & size);
    final kept = Path.combine(PathOperation.intersect, screen, half(-1));
    final removed = Path.combine(PathOperation.intersect, screen, half(1));
    // Symétrie par rapport au pli : P' = P − 2 (P·u − c) u.
    final m = Float64List.fromList([
      1 - 2 * _u.dx * _u.dx,
      -2 * _u.dx * _u.dy,
      0,
      0,
      -2 * _u.dx * _u.dy,
      1 - 2 * _u.dy * _u.dy,
      0,
      0,
      0,
      0,
      1,
      0,
      2 * c * _u.dx,
      2 * c * _u.dy,
      0,
      1,
    ]);
    return _Peel._(kept, removed, removed.transform(m), q, start - c);
  }

  void paint(Canvas canvas, Rect bounds) {
    // Ombre de la feuille soulevée sur l'appli, le long du pli.
    canvas.save();
    canvas.clipPath(removed);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.linear(fold, fold + _u * 28, const [
          Color(0x40000000),
          Color(0x00000000),
        ]),
    );
    canvas.restore();
    // Ombre du rabat sur la partie encore collée.
    canvas.save();
    canvas.clipPath(kept);
    canvas.drawPath(
      flap.shift(_u * -10),
      Paint()
        ..color = StikioColors.encre.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.restore();
    // Dos jaune, plus sombre près du pli (la courbure).
    final span = math.max(48.0, travel * 0.7);
    canvas.drawPath(
      flap,
      Paint()
        ..shader = ui.Gradient.linear(
          fold,
          fold - _u * span,
          [
            Color.lerp(StikioColors.soleil, StikioColors.soleilDark, 0.5)!,
            StikioColors.soleil,
            const Color(0xFFFFE08A),
          ],
          const [0, 0.3, 1],
        ),
    );
  }
}

double _unit(double t, double a, double b) =>
    ((t - a) / (b - a)).clamp(0.0, 1.0);

double _lerp(double a, double b, double f) => a + (b - a) * f;
