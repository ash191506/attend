import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Material 3 Expressive shape-morphing loading indicator.
/// Smoothly rotates and springs between 6 organic shapes.
class ExpressiveLoader extends StatefulWidget {
  final double size;
  final Color? color;
  final Color? containerColor;
  final bool contained;

  const ExpressiveLoader({
    super.key,
    this.size = 48,
    this.color,
    this.containerColor,
    this.contained = true,
  });

  @override
  State<ExpressiveLoader> createState() => _ExpressiveLoaderState();
}

class _ExpressiveLoaderState extends State<ExpressiveLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Color shapeColor = widget.color ?? scheme.primary;
    final Color bgColor =
        widget.containerColor ?? scheme.surfaceContainerHighest;

    final Widget morphingShape = AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return CustomPaint(
          size:
              Size.square(widget.contained ? widget.size * 0.56 : widget.size),
          painter: _ExpressiveMorphPainter(
            t: _controller.value,
            color: shapeColor,
          ),
        );
      },
    );

    if (!widget.contained) {
      return SizedBox.square(
        dimension: widget.size,
        child: Center(child: morphingShape),
      );
    }

    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: morphingShape,
    );
  }
}

class _ExpressiveMorphPainter extends CustomPainter {
  final double t;
  final Color color;

  const _ExpressiveMorphPainter({
    required this.t,
    required this.color,
  });

  static const int _shapeCount = 6;
  static const int _samples = 128;
  static const Cubic _springCurve = Cubic(0.34, 1.26, 0.64, 1.0);

  double _shapeRadius(int shapeIndex, double theta) {
    switch (shapeIndex) {
      case 0: // 8-lobe scalloped cookie
        return 0.87 + 0.13 * math.cos(8 * theta);
      case 1: // 4-leaf clover
        return 0.77 + 0.23 * math.cos(4 * theta);
      case 2: // Soft squircle (superellipse)
        final c = math.cos(theta).abs();
        final s = math.sin(theta).abs();
        final denom = math.pow(
          math.pow(c, 3.6) + math.pow(s, 3.6),
          1.0 / 3.6,
        );
        return (0.85 / denom.toDouble()).clamp(0.2, 1.0);
      case 3: // Soft pill / capsule
        return 0.78 + 0.22 * math.cos(2 * theta);
      case 4: // 5-petal burst
        return 0.84 + 0.16 * math.cos(5 * theta);
      case 5: // 3-lobe rounded clover
      default:
        return 0.83 + 0.17 * math.cos(3 * theta);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double scaled = t * _shapeCount;
    final int current = scaled.floor() % _shapeCount;
    final int next = (current + 1) % _shapeCount;
    final double localT = scaled - scaled.floor();

    // Brief beat on each shape, then spring-morph into the next
    final double morphInput = ((localT - 0.14) / 0.86).clamp(0.0, 1.0);
    final double morphProgress = _springCurve.transform(morphInput);

    // Seamless continuous rotation + 60° burst per morph (loops at 4π)
    final double rotation = t * math.pi * 2 +
        (current + Curves.easeInOutQuart.transform(morphInput)) * (math.pi / 3);

    final double maxRadius = math.min(size.width, size.height) / 2;
    final Offset center = Offset(size.width / 2, size.height / 2);

    final Path path = Path();
    for (int i = 0; i <= _samples; i++) {
      final double theta = (i / _samples) * math.pi * 2;
      final double r0 = _shapeRadius(current, theta);
      final double r1 = _shapeRadius(next, theta);
      final double r = (r0 + (r1 - r0) * morphProgress).clamp(0.15, 1.05);

      final double angle = theta + rotation;
      final double x = center.dx + maxRadius * r * math.cos(angle);
      final double y = center.dy + maxRadius * r * math.sin(angle);

      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _ExpressiveMorphPainter old) {
    return old.t != t || old.color != color;
  }
}
