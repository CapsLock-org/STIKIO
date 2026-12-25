import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/stikio_theme.dart';

/// Forme d'onde qui ondule pendant l'import ou l'ouverture d'un son.
class SoundLoading extends StatefulWidget {
  const SoundLoading({super.key, required this.label, this.height = 42});

  final String label;
  final double height;

  @override
  State<SoundLoading> createState() => _SoundLoadingState();
}

class _SoundLoadingState extends State<SoundLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.label,
      liveRegion: true,
      child: CustomPaint(
        size: Size(double.infinity, widget.height),
        painter: _WavePainter(_wave),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.wave) : super(repaint: wave);

  final Animation<double> wave;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      Paint()..color = StikioColors.lavande.withValues(alpha: 0.6),
    );
    const pitch = 7.0;
    final bars = (size.width / pitch).floor();
    final mid = size.height / 2;
    for (var i = 0; i < bars; i++) {
      final v = 0.5 + 0.5 * math.sin((wave.value - i / 14) * 2 * math.pi);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset((i + 0.5) * pitch, mid),
            width: 3.5,
            height: (0.12 + 0.5 * v) * size.height,
          ),
          const Radius.circular(2),
        ),
        Paint()..color = StikioColors.violet.withValues(alpha: 0.25 + 0.5 * v),
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.wave != wave;
}
