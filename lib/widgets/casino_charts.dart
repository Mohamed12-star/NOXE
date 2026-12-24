import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Une barre d'histogramme : part observée et part théorique d'une classe.
class HistogramBar {
  final String label;
  final double observed, theoretical;
  const HistogramBar(this.label, this.observed, this.theoretical);
}

/// Histogramme animé : barres = fréquences observées, trait = loi théorique.
class DistributionChart extends StatelessWidget {
  final List<HistogramBar> bars;
  final Color color;

  const DistributionChart({super.key, required this.bars, this.color = const Color(0xFF7C4DFF)});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) =>
          CustomPaint(size: const Size(double.infinity, 190), painter: _HistogramPainter(bars, color, t)),
    );
  }
}

class _HistogramPainter extends CustomPainter {
  final List<HistogramBar> bars;
  final Color color;
  final double t;

  _HistogramPainter(this.bars, this.color, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    const bottom = 34.0, top = 18.0;
    final h = size.height - bottom - top;
    final maxV = bars.map((b) => math.max(b.observed, b.theoretical)).fold<double>(0.01, math.max);
    final slot = size.width / bars.length;
    final barW = slot * 0.56;
    final grid = Paint()
      ..color = const Color(0x14000000)
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = top + h * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    for (var i = 0; i < bars.length; i++) {
      final b = bars[i];
      final cx = slot * i + slot / 2;
      final bh = h * (b.observed / maxV) * t;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - barW / 2, top + h - bh, barW, bh),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      );
      canvas.drawRRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color, color.withValues(alpha: .55)],
          ).createShader(rect.outerRect),
      );
      // Trait de la loi théorique.
      final ty = top + h - h * (b.theoretical / maxV);
      canvas.drawLine(
        Offset(cx - slot * 0.4, ty),
        Offset(cx + slot * 0.4, ty),
        Paint()
          ..color = const Color(0xFFFF8A00)
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
      _text(canvas, b.label, Offset(cx, size.height - bottom + 8), 10.5, const Color(0xFF6B7280));
      if (t > .95) {
        _text(
          canvas,
          '${(b.observed * 100).toStringAsFixed(0)}%',
          Offset(cx, top + h - bh - 15),
          10,
          const Color(0xFF374151),
        );
      }
    }
  }

  void _text(Canvas canvas, String s, Offset center, double size, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontSize: size, color: color, fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy));
  }

  @override
  bool shouldRepaint(_HistogramPainter old) => old.t != t || old.bars != bars;
}

/// Courbe de calibration : probabilité annoncée (x) vs fréquence observée (y).
/// La diagonale = calibration parfaite ; la taille d'un point = effectif.
class CalibrationChart extends StatelessWidget {
  final List<({double predicted, double observed, int count})> points;

  const CalibrationChart({super.key, required this.points});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(aspectRatio: 1.5, child: CustomPaint(painter: _CalibrationPainter(points)));
  }
}

class _CalibrationPainter extends CustomPainter {
  final List<({double predicted, double observed, int count})> points;

  _CalibrationPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 28.0;
    final w = size.width - pad * 1.5, h = size.height - pad * 1.5;
    Offset at(double x, double y) => Offset(pad + x * w, size.height - pad - y * h);
    final axis = Paint()
      ..color = const Color(0x22000000)
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      canvas.drawLine(at(0, i / 4), at(1, i / 4), axis);
      canvas.drawLine(at(i / 4, 0), at(i / 4, 1), axis);
    }
    canvas.drawLine(
      at(0, 0),
      at(1, 1),
      Paint()
        ..color = const Color(0xFFFF8A00)
        ..strokeWidth = 2,
    );
    final maxC = points.fold<int>(1, (a, p) => math.max(a, p.count));
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final o = at(points[i].predicted, points[i].observed);
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF7C4DFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    for (final p in points) {
      canvas.drawCircle(at(p.predicted, p.observed), 4 + 6 * p.count / maxC, Paint()..color = const Color(0xFF7C4DFF));
    }
    void label(String s, Offset o) {
      final tp = TextPainter(
        text: TextSpan(
          text: s,
          style: const TextStyle(fontSize: 10, color: Color(0xFF6B7280)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, o);
    }

    label('0', at(0, 0) + const Offset(-10, 2));
    label('100 %', at(1, 0) + const Offset(-24, 4));
    label('100 %', at(0, 1) + const Offset(-27, -6));
    label('annoncé →', at(.5, 0) + const Offset(-24, 6));
  }

  @override
  bool shouldRepaint(_CalibrationPainter old) => old.points != points;
}

/// Barre de probabilité animée (0 à 1).
class ProbabilityBar extends StatelessWidget {
  final double value;
  final Color color;
  final ({double low, double high})? interval;

  const ProbabilityBar({super.key, required this.value, required this.color, this.interval});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.isNaN ? 0 : value.clamp(0, 1)),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => LayoutBuilder(
        builder: (context, c) => SizedBox(
          height: 10,
          child: Stack(
            children: [
              Container(
                decoration: BoxDecoration(color: color.withValues(alpha: .14), borderRadius: BorderRadius.circular(6)),
              ),
              if (interval != null)
                Positioned(
                  left: c.maxWidth * interval!.low.clamp(0, 1),
                  width: c.maxWidth * (interval!.high - interval!.low).clamp(0, 1),
                  top: 0,
                  bottom: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .28),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
              FractionallySizedBox(
                widthFactor: v,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [color.withValues(alpha: .75), color]),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
