import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme/pen_theme.dart';

/// Simple button styled like a hand-drawn blue ballpoint pen box on paper.
class PenButton extends StatelessWidget {
  const PenButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.filled = false,
    this.accentColor = PenTheme.inkBlue,
    this.subtitle,
    this.enabled = true,
    this.compact = false,
    this.onTapDown,
    this.onTapUp,
    this.onTapCancel,
  });

  final String label;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onTap;
  final GestureTapDownCallback? onTapDown;
  final GestureTapUpCallback? onTapUp;
  final VoidCallback? onTapCancel;
  final bool filled;
  final Color accentColor;
  final bool enabled;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = enabled ? accentColor : accentColor.withValues(alpha: 0.35);
    final textColor = filled ? PenTheme.paperWhite : effectiveColor;

    return GestureDetector(
      onTap: enabled ? onTap : null,
      onTapDown: enabled ? onTapDown : null,
      onTapUp: enabled ? onTapUp : null,
      onTapCancel: enabled ? onTapCancel : null,
      child: CustomPaint(
        painter: _HandDrawnBorderPainter(
          color: effectiveColor,
          fillColor: filled ? effectiveColor : Colors.white.withValues(alpha: 0.72),
          seed: label.hashCode,
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 18,
            vertical: compact ? 8 : 12,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: compact ? 18 : 22, color: textColor),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: PenTheme.handwriting(
                        size: compact ? 17 : 20,
                        weight: FontWeight.w700,
                        color: textColor,
                        height: 1.05,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        textAlign: TextAlign.center,
                        style: PenTheme.handwriting(
                          size: 13,
                          weight: FontWeight.w500,
                          color: textColor.withValues(alpha: 0.85),
                          height: 1.0,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HandDrawnBorderPainter extends CustomPainter {
  _HandDrawnBorderPainter({
    required this.color,
    required this.fillColor,
    required this.seed,
  });

  final Color color;
  final Color fillColor;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rng = Random(seed);
    double j(double max) => (rng.nextDouble() - 0.5) * max;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(12),
    );
    canvas.drawRRect(rrect, Paint()..color = fillColor);

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(10 + j(1.5), 1.5 + j(1.2))
      ..quadraticBezierTo(
        size.width * 0.5,
        0.5 + j(2.0),
        size.width - 10 + j(1.5),
        1.8 + j(1.2),
      )
      ..quadraticBezierTo(
        size.width - 1.2,
        1.8,
        size.width - 1.5 + j(1.2),
        10 + j(1.5),
      )
      ..quadraticBezierTo(
        size.width - 0.8 + j(1.8),
        size.height * 0.5,
        size.width - 1.8 + j(1.2),
        size.height - 10 + j(1.5),
      )
      ..quadraticBezierTo(
        size.width - 1.8,
        size.height - 1.5,
        size.width - 10 + j(1.5),
        size.height - 1.5 + j(1.2),
      )
      ..quadraticBezierTo(
        size.width * 0.5,
        size.height - 0.6 + j(2.0),
        10 + j(1.5),
        size.height - 1.8 + j(1.2),
      )
      ..quadraticBezierTo(
        1.5,
        size.height - 1.8,
        1.6 + j(1.2),
        size.height - 10 + j(1.5),
      )
      ..quadraticBezierTo(
        0.9 + j(1.8),
        size.height * 0.5,
        1.8 + j(1.2),
        10 + j(1.5),
      )
      ..quadraticBezierTo(
        1.8,
        1.5,
        10 + j(1.5),
        1.5 + j(1.2),
      );

    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(covariant _HandDrawnBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.seed != seed;
}
