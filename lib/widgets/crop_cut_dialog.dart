import '../l10n/locale_controller.dart';

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';

enum _CropMode { rect, circle, polygon, lasso }

/// Écran modal pour rogner (rectangle + ratios), découper en cercle,
/// en polygone (points posés au doigt) ou aux ciseaux (lasso libre).
class CropCutDialog extends StatefulWidget {
  const CropCutDialog({super.key, required this.image});
  final ui.Image image;

  @override
  State<CropCutDialog> createState() => _CropCutDialogState();
}

class _CropCutDialogState extends State<CropCutDialog> {
  _CropMode _mode = _CropMode.rect;
  double? _aspectRatio; // null = libre

  // Rectangle normalisé [0..1]
  Rect _cropRect = const Rect.fromLTWH(0.08, 0.08, 0.84, 0.84);
  int? _activeHandle; // 0=TL, 1=TR, 2=BL, 3=BR, 4=move

  // Lasso libre (points normalisés [0..1])
  List<Offset> _lassoPoints = [];
  Offset? _lassoCursor;
  bool _processing = false;

  // Polygone : sommets posés un à un (normalisés), déplaçables au doigt.
  List<Offset> _polyPoints = [];
  int? _dragVertex;

  bool get _usesFrame => _mode == _CropMode.rect || _mode == _CropMode.circle;

  void _setMode(_CropMode mode) {
    setState(() {
      _mode = mode;
      _lassoCursor = null;
    });
    // Le cercle est toujours rond : cadre carré en pixels.
    if (mode == _CropMode.circle) _setAspect(1.0);
  }

  Offset _norm(Offset local, Size box) => Offset(
    (local.dx / box.width).clamp(0.0, 1.0),
    (local.dy / box.height).clamp(0.0, 1.0),
  );

  int? _vertexAt(Offset local, Size box) {
    const hitPx = 28.0;
    int? best;
    var bestD = hitPx;
    for (var i = 0; i < _polyPoints.length; i++) {
      final p = Offset(
        _polyPoints[i].dx * box.width,
        _polyPoints[i].dy * box.height,
      );
      final d = (p - local).distance;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  void _setAspect(double? ratio) {
    setState(() {
      _aspectRatio = ratio;
      if (ratio == null) return;
      final imgRatio = widget.image.width / widget.image.height;
      // On ajuste la hauteur ou largeur pour respecter ratio en pixels
      var w = 0.8;
      var h = (w * imgRatio) / ratio;
      if (h > 0.85) {
        h = 0.85;
        w = (h * ratio) / imgRatio;
      }
      _cropRect = Rect.fromCenter(
        center: const Offset(0.5, 0.5),
        width: w.clamp(0.15, 1.0),
        height: h.clamp(0.15, 1.0),
      );
    });
  }

  void _onRectPanStart(DragStartDetails d, Size box) {
    final pos = Offset(
      (d.localPosition.dx / box.width).clamp(0.0, 1.0),
      (d.localPosition.dy / box.height).clamp(0.0, 1.0),
    );
    const hit = 0.09;
    if ((pos - _cropRect.topLeft).distance < hit) {
      _activeHandle = 0;
    } else if ((pos - _cropRect.topRight).distance < hit) {
      _activeHandle = 1;
    } else if ((pos - _cropRect.bottomLeft).distance < hit) {
      _activeHandle = 2;
    } else if ((pos - _cropRect.bottomRight).distance < hit) {
      _activeHandle = 3;
    } else if (_cropRect.contains(pos)) {
      _activeHandle = 4;
    } else {
      _activeHandle = null;
    }
  }

  void _onRectPanUpdate(DragUpdateDetails d, Size box) {
    if (_activeHandle == null) return;
    final dx = d.delta.dx / box.width;
    final dy = d.delta.dy / box.height;
    const minSize = 0.14;

    setState(() {
      if (_activeHandle == 4) {
        final nl = (_cropRect.left + dx).clamp(0.0, 1.0 - _cropRect.width);
        final nt = (_cropRect.top + dy).clamp(0.0, 1.0 - _cropRect.height);
        _cropRect = Rect.fromLTWH(nl, nt, _cropRect.width, _cropRect.height);
        return;
      }

      var left = _cropRect.left;
      var top = _cropRect.top;
      var right = _cropRect.right;
      var bottom = _cropRect.bottom;

      if (_activeHandle == 0 || _activeHandle == 2) {
        left = (left + dx).clamp(0.0, right - minSize);
      }
      if (_activeHandle == 1 || _activeHandle == 3) {
        right = (right + dx).clamp(left + minSize, 1.0);
      }
      if (_activeHandle == 0 || _activeHandle == 1) {
        top = (top + dy).clamp(0.0, bottom - minSize);
      }
      if (_activeHandle == 2 || _activeHandle == 3) {
        bottom = (bottom + dy).clamp(top + minSize, 1.0);
      }

      if (_aspectRatio != null) {
        final imgRatio = widget.image.width / widget.image.height;
        final desiredH = ((right - left) * imgRatio) / _aspectRatio!;
        if (top + desiredH <= 1.0 && desiredH >= minSize) {
          bottom = top + desiredH;
        } else {
          return;
        }
      }

      _cropRect = Rect.fromLTRB(left, top, right, bottom);
    });
  }

  Future<void> _apply() async {
    final pts = _mode == _CropMode.polygon ? _polyPoints : _lassoPoints;
    if (_mode == _CropMode.polygon && pts.length < 3) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l.cropNeed3)));
      return;
    }
    if (!_usesFrame && pts.length < 3) {
      Navigator.pop(context, widget.image);
      return;
    }
    setState(() => _processing = true);
    try {
      final img = _usesFrame
          ? await CropShapes.frame(
              widget.image,
              _cropRect,
              oval: _mode == _CropMode.circle,
            )
          : await CropShapes.outline(widget.image, pts);
      if (mounted) Navigator.pop(context, img);
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  Widget _buildControls() {
    if (_mode == _CropMode.circle) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Text(
          context.l.cropCircleHint,
          style: StikioTypography.caption(context),
        ),
      );
    }
    if (_mode == _CropMode.polygon) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _polyPoints.length < 3
                    ? context.l.cropPolyStart(_polyPoints.length)
                    : context.l.cropPolyAdjust(_polyPoints.length),
                style: StikioTypography.caption(context),
              ),
            ),
            if (_polyPoints.isNotEmpty) ...[
              StickerChip(
                label: context.l.undo,
                selected: false,
                leading: const Icon(Icons.undo_rounded, size: 18),
                onTap: () => setState(
                  () => _polyPoints = [..._polyPoints]..removeLast(),
                ),
              ),
              const SizedBox(width: 8),
              StickerChip(
                label: context.l.clear,
                selected: false,
                onTap: () => setState(() => _polyPoints = []),
              ),
            ],
          ],
        ),
      );
    }
    if (_mode == _CropMode.rect) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              StickerChip(
                label: context.l.cropFree,
                selected: _aspectRatio == null,
                onTap: () => _setAspect(null),
              ),
              const SizedBox(width: 8),
              StickerChip(
                label: context.l.cropSquare,
                selected: _aspectRatio == 1.0,
                onTap: () => _setAspect(1.0),
              ),
              const SizedBox(width: 8),
              StickerChip(
                label: '4:3',
                selected: _aspectRatio == 4 / 3,
                onTap: () => _setAspect(4 / 3),
              ),
              const SizedBox(width: 8),
              StickerChip(
                label: '16:9',
                selected: _aspectRatio == 16 / 9,
                onTap: () => _setAspect(16 / 9),
              ),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l.cropLassoHint,
              style: StikioTypography.caption(context),
            ),
          ),
          if (_lassoPoints.isNotEmpty)
            StickerChip(
              label: context.l.restart,
              selected: false,
              onTap: () => setState(() => _lassoPoints = []),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final img = widget.image;
    final imgRatio = img.width / img.height;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: 60,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Center(
            child: StickerCircleButton(
              icon: Icons.close_rounded,
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ),
        title: Text(context.l.cropTitle),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  StickerChip(
                    label: context.l.cropCrop,
                    selected: _mode == _CropMode.rect,
                    leading: const Icon(Icons.crop_rounded, size: 18),
                    onTap: () => _setMode(_CropMode.rect),
                  ),
                  const SizedBox(width: 8),
                  StickerChip(
                    label: context.l.cropCircle,
                    selected: _mode == _CropMode.circle,
                    leading: const Icon(Icons.circle_outlined, size: 18),
                    onTap: () => _setMode(_CropMode.circle),
                  ),
                  const SizedBox(width: 8),
                  StickerChip(
                    label: context.l.cropPolygon,
                    selected: _mode == _CropMode.polygon,
                    leading: const Icon(Icons.pentagon_outlined, size: 18),
                    onTap: () => _setMode(_CropMode.polygon),
                  ),
                  const SizedBox(width: 8),
                  StickerChip(
                    label: context.l.cropScissors,
                    selected: _mode == _CropMode.lasso,
                    leading: const Icon(Icons.content_cut_rounded, size: 18),
                    onTap: () => _setMode(_CropMode.lasso),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: AspectRatio(
                  aspectRatio: imgRatio,
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final box = Size(c.maxWidth, c.maxHeight);
                      return GestureDetector(
                        onTapUp: _mode != _CropMode.polygon
                            ? null
                            : (d) {
                                if (_vertexAt(d.localPosition, box) != null) {
                                  return; // un sommet : c'est un déplacement
                                }
                                HapticFeedback.selectionClick();
                                setState(
                                  () => _polyPoints = [
                                    ..._polyPoints,
                                    _norm(d.localPosition, box),
                                  ],
                                );
                              },
                        onPanStart: (d) {
                          if (_usesFrame) {
                            _onRectPanStart(d, box);
                          } else if (_mode == _CropMode.polygon) {
                            _dragVertex = _vertexAt(d.localPosition, box);
                            if (_dragVertex != null) {
                              setState(
                                () => _lassoCursor = _polyPoints[_dragVertex!],
                              );
                            }
                          } else {
                            final pt = Offset(
                              (d.localPosition.dx / box.width).clamp(0.0, 1.0),
                              (d.localPosition.dy / box.height).clamp(0.0, 1.0),
                            );
                            setState(() {
                              _lassoPoints = [pt];
                              _lassoCursor = pt;
                            });
                          }
                        },
                        onPanUpdate: (d) {
                          if (_usesFrame) {
                            _onRectPanUpdate(d, box);
                          } else if (_mode == _CropMode.polygon) {
                            final v = _dragVertex;
                            if (v == null) return;
                            final pt = _norm(d.localPosition, box);
                            setState(() {
                              _polyPoints[v] = pt;
                              _lassoCursor = pt;
                            });
                          } else {
                            final pt = Offset(
                              (d.localPosition.dx / box.width).clamp(0.0, 1.0),
                              (d.localPosition.dy / box.height).clamp(0.0, 1.0),
                            );
                            setState(() {
                              _lassoPoints.add(pt);
                              _lassoCursor = pt;
                            });
                          }
                        },
                        onPanEnd: (_) {
                          _dragVertex = null;
                          if (_lassoCursor != null) {
                            setState(() => _lassoCursor = null);
                          }
                        },
                        child: CustomPaint(
                          painter: _CropOverlayPainter(
                            image: img,
                            mode: _mode,
                            cropRect: _cropRect,
                            lassoPoints: _mode == _CropMode.polygon
                                ? _polyPoints
                                : _lassoPoints,
                            lassoCursor: _lassoCursor,
                          ),
                          child: const SizedBox.expand(),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          // Hauteur fixe : l'image ne bouge pas quand les boutons apparaissent.
          SizedBox(
            height: 56,
            child: Align(
              alignment: Alignment.topCenter,
              child: _buildControls(),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: StickerButton(
                label: _processing
                    ? context.l.cropCutting
                    : context.l.cropApply,
                icon: Icons.check_rounded,
                loading: _processing,
                expanded: true,
                onPressed: _processing ? null : _apply,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CropOverlayPainter extends CustomPainter {
  _CropOverlayPainter({
    required this.image,
    required this.mode,
    required this.cropRect,
    required this.lassoPoints,
    this.lassoCursor,
  });

  final ui.Image image;
  final _CropMode mode;
  final Rect cropRect;
  final List<Offset> lassoPoints;
  final Offset? lassoCursor;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      full,
      Paint()..filterQuality = FilterQuality.high,
    );

    if (mode == _CropMode.rect || mode == _CropMode.circle) {
      final r = Rect.fromLTRB(
        cropRect.left * size.width,
        cropRect.top * size.height,
        cropRect.right * size.width,
        cropRect.bottom * size.height,
      );

      // Voile sombre autour du rectangle
      final circle = mode == _CropMode.circle;
      final mask = Path()
        ..addRect(full)
        ..fillType = PathFillType.evenOdd;
      if (circle) {
        mask.addOval(r);
      } else {
        mask.addRect(r);
      }
      canvas.drawPath(
        mask,
        Paint()..color = StikioColors.encre.withValues(alpha: 0.55),
      );

      // Bordure & poignées
      final border = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = StikioColors.soleil;
      if (circle) {
        canvas.drawOval(r, border);
        canvas.drawRect(
          r,
          border
            ..strokeWidth = 1
            ..color = StikioColors.soleil.withValues(alpha: 0.5),
        );
      } else {
        canvas.drawRect(r, border);
      }

      final handlePaint = Paint()..color = StikioColors.soleil;
      for (final corner in [
        r.topLeft,
        r.topRight,
        r.bottomLeft,
        r.bottomRight,
      ]) {
        canvas.drawCircle(corner, 8, handlePaint);
        canvas.drawCircle(
          corner,
          8,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = StikioColors.encre,
        );
      }
      return;
    }

    // Polygone : forme fermée + sommets
    if (mode == _CropMode.polygon) {
      final pts = [
        for (final p in lassoPoints)
          Offset(p.dx * size.width, p.dy * size.height),
      ];
      if (pts.length >= 3) {
        final mask = Path()
          ..addRect(full)
          ..addPolygon(pts, true)
          ..fillType = PathFillType.evenOdd;
        canvas.drawPath(
          mask,
          Paint()..color = StikioColors.encre.withValues(alpha: 0.45),
        );
      }
      if (pts.length >= 2) {
        canvas.drawPath(
          Path()..addPolygon(pts, pts.length >= 3),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeJoin = StrokeJoin.round
            ..color = StikioColors.soleil,
        );
      }
      for (var i = 0; i < pts.length; i++) {
        canvas.drawCircle(
          pts[i],
          9,
          Paint()..color = i == 0 ? StikioColors.violet : StikioColors.soleil,
        );
        canvas.drawCircle(
          pts[i],
          9,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = StikioColors.encre,
        );
      }
    }

    // Mode Lasso
    if (mode == _CropMode.lasso && lassoPoints.length >= 2) {
      final path = Path()
        ..moveTo(
          lassoPoints.first.dx * size.width,
          lassoPoints.first.dy * size.height,
        );
      for (var i = 1; i < lassoPoints.length; i++) {
        path.lineTo(
          lassoPoints[i].dx * size.width,
          lassoPoints[i].dy * size.height,
        );
      }
      if (lassoPoints.length >= 3) {
        final fillPath = Path.from(path)..close();
        canvas.drawPath(
          fillPath,
          Paint()..color = StikioColors.violet.withValues(alpha: 0.22),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = StikioColors.soleil,
      );
    }

    // Loupe de précision 2x pendant le tracé au doigt
    if (lassoCursor != null) {
      const loupeRadius = 42.0;
      final placeRight = lassoCursor!.dx < 0.5;
      final loupeCenter = Offset(
        placeRight ? size.width - loupeRadius - 12 : loupeRadius + 12,
        loupeRadius + 12,
      );
      canvas.save();
      canvas.clipPath(
        Path()
          ..addOval(Rect.fromCircle(center: loupeCenter, radius: loupeRadius)),
      );
      canvas.drawCircle(
        loupeCenter,
        loupeRadius,
        Paint()..color = StikioColors.encre,
      );
      final srcCenter = Offset(
        lassoCursor!.dx * image.width,
        lassoCursor!.dy * image.height,
      );
      final srcSize = math.min(image.width, image.height) * 0.28;
      canvas.drawImageRect(
        image,
        Rect.fromCenter(center: srcCenter, width: srcSize, height: srcSize),
        Rect.fromCircle(center: loupeCenter, radius: loupeRadius),
        Paint()..filterQuality = FilterQuality.high,
      );
      // Viseur central
      final cross = Paint()
        ..color = StikioColors.soleil
        ..strokeWidth = 1.5;
      canvas.drawLine(
        loupeCenter - const Offset(10, 0),
        loupeCenter + const Offset(10, 0),
        cross,
      );
      canvas.drawLine(
        loupeCenter - const Offset(0, 10),
        loupeCenter + const Offset(0, 10),
        cross,
      );
      canvas.restore();
      canvas.drawCircle(
        loupeCenter,
        loupeRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = StikioColors.soleil,
      );
    }
  }

  @override
  bool shouldRepaint(_CropOverlayPainter old) => true;
}

/// Calculs de découpe (coordonnées normalisées 0..1 de l'image source).
/// Tout ce qui est hors de la forme devient transparent.
abstract final class CropShapes {
  static Paint get _paint => Paint()
    ..filterQuality = FilterQuality.high
    ..isAntiAlias = true;

  /// Rectangle (ou ovale inscrit dans le rectangle si [oval]).
  static Future<ui.Image> frame(ui.Image src, Rect norm, {bool oval = false}) {
    final iw = src.width.toDouble();
    final ih = src.height.toDouble();
    final srcRect = Rect.fromLTRB(
      norm.left * iw,
      norm.top * ih,
      norm.right * iw,
      norm.bottom * ih,
    );
    final outW = srcRect.width.round().clamp(16, 1600);
    final outH = srcRect.height.round().clamp(16, 1600);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final out = Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble());
    if (oval) canvas.clipPath(Path()..addOval(out));
    canvas.drawImageRect(src, srcRect, out, _paint);
    return rec.endRecording().toImage(outW, outH);
  }

  /// Contour fermé (polygone ou tracé libre), recadré sur sa boîte englobante.
  static Future<ui.Image> outline(ui.Image src, List<Offset> norm) {
    assert(norm.length >= 3);
    final iw = src.width.toDouble();
    final ih = src.height.toDouble();
    final pts = [for (final p in norm) Offset(p.dx * iw, p.dy * ih)];
    final bounds = (Path()..addPolygon(pts, true)).getBounds();
    final boxW = bounds.width.round().clamp(16, 1600);
    final boxH = bounds.height.round().clamp(16, 1600);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)
      ..translate(-bounds.left, -bounds.top)
      ..clipPath(Path()..addPolygon(pts, true));
    canvas.drawImage(src, Offset.zero, _paint);
    return rec.endRecording().toImage(boxW, boxH);
  }
}
