import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

class VoiceWaveform extends StatelessWidget {
  const VoiceWaveform({
    super.key,
    required this.levels,
    this.color = VedaColors.mist,
    this.height = 36,
    this.barWidth = 3.4,
    this.gap = 2.4,
    this.animated = false,
  });

  final List<double> levels;
  final Color color;
  final double height;
  final double barWidth;
  final double gap;
  final bool animated;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _WavePainter(
          levels: List<double>.from(levels),
          color: color,
          barWidth: barWidth,
          gap: gap,
          pulse: animated,
          tick: animated ? DateTime.now().millisecondsSinceEpoch / 400 : 0,
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.levels,
    required this.color,
    required this.barWidth,
    required this.gap,
    required this.pulse,
    required this.tick,
  });

  final List<double> levels;
  final Color color;
  final double barWidth;
  final double gap;
  final bool pulse;
  final double tick;

  @override
  void paint(Canvas canvas, Size size) {
    if (levels.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = barWidth
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.4);

    final step = barWidth + gap;
    final maxBars = math.max(1, (size.width / step).floor());
    final data = levels.length > maxBars ? levels.sublist(levels.length - maxBars) : levels;
    final startX = size.width - (data.length * step);

    for (var i = 0; i < data.length; i++) {
      var t = data[i].clamp(0.08, 1.0);
      if (pulse) {
        t = (t * (0.85 + 0.15 * math.sin(tick + i * 0.35))).clamp(0.08, 1.0);
      }
      final h = size.height * t;
      final x = startX + i * step + barWidth / 2;
      final y1 = (size.height - h) / 2;
      final y2 = y1 + h;
      canvas.drawLine(Offset(x, y1), Offset(x, y2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WavePainter oldDelegate) {
    return oldDelegate.levels != levels ||
        oldDelegate.color != color ||
        oldDelegate.pulse != pulse ||
        oldDelegate.tick != tick;
  }
}

/// Converts recorder dBFS amplitude (-160..0) into a 0..1 visual level.
double normalizeDb(double currentDb) {
  final n = ((currentDb + 45) / 40).clamp(0.08, 1.0);
  return n;
}
