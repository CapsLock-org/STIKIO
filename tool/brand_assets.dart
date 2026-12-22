// Images de marque générées à partir du pictogramme (lib/widgets/stikio_widgets.dart),
// pour que l'icône, l'écran natif et le splash animé restent identiques.
//
//   flutter test tool/brand_assets.dart       → assets/brand/*.png
//   dart run flutter_launcher_icons           → icônes Android, iOS, web, Windows, macOS
//   dart run flutter_native_splash:create     → écran de démarrage natif
//
// Avec SPLASH_PREVIEW=<dossier>, écrit aussi une planche d'images du splash animé.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stikio/theme/stikio_theme.dart';
import 'package:stikio/widgets/brand_splash.dart';
import 'package:stikio/widgets/stikio_widgets.dart';

const _dir = 'assets/brand';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('images de marque', () async {
    // iOS, web : carré plein (le système arrondit lui-même).
    await _png('$_dir/icon.png', 1024, 1024, (c) {
      _violet(c, const Rect.fromLTWH(0, 0, 1024, 1024));
      _mark(c, const Offset(512, 512), 600);
    });
    // Android < 8 et Windows : carré arrondi détouré.
    await _png('$_dir/icon_legacy.png', 1024, 1024, (c) {
      final r = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: const Offset(512, 512),
          width: 880,
          height: 880,
        ),
        const Radius.circular(200),
      );
      c.save();
      c.clipRRect(r);
      _violet(c, r.outerRect);
      c.restore();
      _mark(c, const Offset(512, 512), 560);
    });
    // macOS : gabarit Big Sur (forme 824 px, ombre portée).
    await _png('$_dir/icon_macos.png', 1024, 1024, (c) {
      final r = RRect.fromRectAndRadius(
        const Rect.fromLTWH(100, 100, 824, 824),
        const Radius.circular(185),
      );
      c.drawRRect(
        r.shift(const Offset(0, 10)),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.30)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      );
      c.save();
      c.clipRRect(r);
      _violet(c, r.outerRect);
      c.restore();
      _mark(c, const Offset(512, 512), 480);
    });
    // Android 8+ : icône adaptative (fond + premier plan dans la zone sûre de 66 dp).
    await _png('$_dir/icon_background.png', 1024, 1024, (c) {
      _violet(c, const Rect.fromLTWH(0, 0, 1024, 1024));
    });
    await _png('$_dir/icon_foreground.png', 1024, 1024, (c) {
      _mark(c, const Offset(512, 512), 450);
    });
    // Android 13+ : icône à thème (une couleur, barres et pli évidés).
    await _png('$_dir/icon_monochrome.png', 1024, 1024, (c) {
      _silhouette(c, const Offset(512, 512), 450);
    });
    // Écran natif : 150 dp à 4x, centré (avant Android 12 et iOS)…
    const native = StikioBrand.splashMarkSize * 4;
    await _png('$_dir/splash.png', 680, 680, (c) {
      _mark(c, const Offset(340, 340), native);
    });
    // … et Android 12+ : image 1152 px (288 dp), visible dans un cercle de 768 px.
    await _png('$_dir/splash_android12.png', 1152, 1152, (c) {
      _mark(c, const Offset(576, 576), native);
    });

    // Fiche Play Store (upload manuel dans la Console).
    await _font(
      'BrandWord',
      'assets/google_fonts/BricolageGrotesque-ExtraBold.ttf',
    );
    await _font('BrandByline', 'assets/google_fonts/DMSans-Bold.ttf');
    // Icône 512×512 (carré plein, sans transparence).
    await _png('store/play/icon_512.png', 512, 512, (c) {
      _violet(c, const Rect.fromLTWH(0, 0, 512, 512));
      _mark(c, const Offset(256, 256), 300);
    });
    // Image de présentation 1024×500.
    await _png('store/play/feature_1024x500.png', 1024, 500, (c) {
      _violet(c, const Rect.fromLTWH(0, 0, 1024, 500));
      // Halo doux à gauche derrière le pictogramme.
      c.drawCircle(
        const Offset(280, 250),
        210,
        Paint()
          ..shader = ui.Gradient.radial(const Offset(280, 250), 210, [
            Colors.white.withValues(alpha: 0.14),
            Colors.white.withValues(alpha: 0),
          ]),
      );
      _mark(c, const Offset(280, 250), 280);
      final word = TextPainter(
        text: const TextSpan(
          text: 'stikio',
          style: TextStyle(
            fontFamily: 'BrandWord',
            fontSize: 92,
            height: 1.0,
            letterSpacing: -2.5,
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final byline = TextPainter(
        text: TextSpan(
          text: 'BY CAPSLOCK',
          style: TextStyle(
            fontFamily: 'BrandByline',
            fontSize: 18,
            height: 1.0,
            letterSpacing: 4.2,
            color: Colors.white.withValues(alpha: 0.82),
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      const textLeft = 480.0;
      final blockH = word.height + 18 + byline.height;
      final top = (500 - blockH) / 2;
      word.paint(c, Offset(textLeft, top));
      byline.paint(c, Offset(textLeft + 4, top + word.height + 18));
    });
  });

  test('planche du splash animé', () async {
    await _font(
      'BrandWord',
      'assets/google_fonts/BricolageGrotesque-ExtraBold.ttf',
    );
    await _font('BrandByline', 'assets/google_fonts/DMSans-Bold.ttf');
    final wordmark = BrandWordmark(
      word: const TextStyle(
        fontFamily: 'BrandWord',
        fontSize: BrandWordmark.fontSize,
        height: 1.0,
        letterSpacing: -0.03 * BrandWordmark.fontSize,
        color: StikioColors.white,
      ),
      byline: TextStyle(
        fontFamily: 'BrandByline',
        fontSize: 12,
        height: 1.0,
        letterSpacing: 3.2,
        color: StikioColors.white.withValues(alpha: 0.8),
      ),
    );
    const screen = Size(411, 914);
    const scale = 0.5;
    const exitAt = BrandSplashPainter.introEnd;
    const times = [
      0.0, 0.2, 0.32, 0.45, 0.6, 0.8, 1.0, 1.15, //
      1.3, 1.5, 1.8, 2.2, 2.4, 2.6, 2.75, 2.92,
    ];
    const cols = 8;
    final w = screen.width * scale, h = screen.height * scale;
    final out = Platform.environment['SPLASH_PREVIEW']!;
    await _png('$out/splash_planche.png', (w * cols).round(), (h * 2).round(), (
      c,
    ) {
      for (var i = 0; i < times.length; i++) {
        final clock = SplashClock()
          ..time = times[i]
          ..exitAt = times[i] >= exitAt ? exitAt : null;
        c.save();
        c.translate((i % cols) * w, (i ~/ cols) * h);
        c.scale(scale);
        c.clipRect(Offset.zero & screen);
        _fakeApp(c, screen);
        BrandSplashPainter(clock: clock, wordmark: wordmark).paint(c, screen);
        c.restore();
      }
    });
    // Icônes telles qu'un lanceur les montre (192 px) : rond, carré arrondi,
    // à thème (Android 13), ancienne icône, iOS.
    final images = <String, ui.Image>{};
    for (final n in [
      'icon',
      'icon_background',
      'icon_foreground',
      'icon_monochrome',
      'icon_legacy',
    ]) {
      images[n] = await _load('$_dir/$n.png');
    }
    await _png('$out/icones_apercu.png', 5 * 224, 224, (c) {
      c.drawRect(
        const Rect.fromLTWH(0, 0, 5 * 224, 224),
        Paint()..color = const Color(0xFFDDE3EA),
      );
      // Couche 108 dp → 288 px ; fenêtre visible 72 dp → 192 px.
      void adaptive(double x, Path mask, {bool themed = false}) {
        c.save();
        c.translate(x + 16, 16);
        c.clipPath(mask);
        if (themed) {
          c.drawRect(
            const Rect.fromLTWH(0, 0, 192, 192),
            Paint()..color = const Color(0xFFE8DEF8),
          );
          _drawImage(
            c,
            images['icon_monochrome']!,
            const Rect.fromLTWH(-48, -48, 288, 288),
            tint: const Color(0xFF4A3D6B),
          );
        } else {
          _drawImage(
            c,
            images['icon_background']!,
            const Rect.fromLTWH(-48, -48, 288, 288),
          );
          _drawImage(
            c,
            images['icon_foreground']!,
            const Rect.fromLTWH(-48, -48, 288, 288),
          );
        }
        c.restore();
      }

      final circle = Path()..addOval(const Rect.fromLTWH(0, 0, 192, 192));
      final squircle = Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(0, 0, 192, 192),
            const Radius.circular(56),
          ),
        );
      adaptive(0, circle);
      adaptive(224, squircle);
      adaptive(448, circle, themed: true);
      _drawImage(
        c,
        images['icon_legacy']!,
        const Rect.fromLTWH(672 + 16, 16, 192, 192),
      );
      c.save();
      c.translate(896 + 16, 16);
      c.clipRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 0, 192, 192),
          const Radius.circular(43),
        ),
      );
      _drawImage(c, images['icon']!, const Rect.fromLTWH(0, 0, 192, 192));
      c.restore();
    });
  }, skip: Platform.environment['SPLASH_PREVIEW'] == null);
}

/// Fond violet des icônes : léger dégradé et halo derrière le pictogramme.
void _violet(Canvas c, Rect r) {
  c.drawRect(
    r,
    Paint()
      ..shader = ui.Gradient.linear(r.topLeft, r.bottomRight, const [
        Color(0xFF7D4FFF),
        Color(0xFF5B2CE9),
      ]),
  );
  c.drawRect(
    r,
    Paint()
      ..shader = ui.Gradient.radial(r.center, r.width * 0.42, [
        Colors.white.withValues(alpha: 0.16),
        Colors.white.withValues(alpha: 0),
      ]),
  );
}

/// Pictogramme blanc (coin jaune, barres violettes) avec ses ombres.
void _mark(Canvas c, Offset center, double box) {
  c.save();
  c.translate(center.dx - box / 2, center.dy - box / 2);
  c.scale(box / 120);
  paintStikioMark(
    c,
    body: StikioColors.white,
    fold: StikioColors.soleil,
    wave: StikioColors.violet,
    depth: true,
  );
  c.restore();
}

/// Silhouette blanche : barres évidées, coin séparé du corps par un trait vide.
void _silhouette(Canvas c, Offset center, double box) {
  c.save();
  c.translate(center.dx - box / 2, center.dy - box / 2);
  c.scale(box / 120);
  // Dessin noir et blanc, puis luminance → opacité (bords lissés gardés).
  c.saveLayer(
    const Rect.fromLTWH(-4, -4, 128, 128),
    Paint()
      ..colorFilter = const ColorFilter.matrix([
        0, 0, 0, 0, 255, //
        0, 0, 0, 0, 255,
        0, 0, 0, 0, 255,
        1, 0, 0, 0, 0,
      ]),
  );
  c.drawRect(
    const Rect.fromLTWH(-4, -4, 128, 128),
    Paint()..color = Colors.black,
  );
  paintStikioMark(
    c,
    body: Colors.white,
    fold: Colors.white,
    wave: Colors.black,
  );
  final gap = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4;
  c.drawLine(const Offset(72, 72), const Offset(114, 72), gap);
  c.drawLine(const Offset(72, 72), const Offset(72, 114), gap);
  c.restore();
  c.restore();
}

/// Appli factice sous le splash, pour voir le décollage sur la planche.
void _fakeApp(Canvas c, Size s) {
  c.drawRect(Offset.zero & s, Paint()..color = StikioColors.papier);
  final card = Paint()..color = StikioColors.lavande;
  c.drawRRect(
    RRect.fromLTRBR(16, 70, s.width - 16, 250, const Radius.circular(16)),
    card,
  );
  c.drawRRect(
    RRect.fromLTRBR(16, 270, s.width - 16, 450, const Radius.circular(16)),
    card,
  );
  c.drawRect(
    Rect.fromLTWH(0, s.height - 64, s.width, 64),
    Paint()..color = StikioColors.white,
  );
}

Future<ui.Image> _load(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  return (await codec.getNextFrame()).image;
}

void _drawImage(Canvas c, ui.Image image, Rect dst, {Color? tint}) {
  final src = Rect.fromLTWH(
    0,
    0,
    image.width.toDouble(),
    image.height.toDouble(),
  );
  final paint = Paint()..filterQuality = FilterQuality.high;
  if (tint != null) paint.colorFilter = ColorFilter.mode(tint, BlendMode.srcIn);
  c.drawImageRect(image, src, dst, paint);
}

Future<void> _font(String family, String file) async {
  final bytes = File(file).readAsBytesSync();
  await (FontLoader(
    family,
  )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

Future<void> _png(
  String path,
  int w,
  int h,
  void Function(Canvas c) draw,
) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  final image = await recorder.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(data!.buffer.asUint8List());
}
