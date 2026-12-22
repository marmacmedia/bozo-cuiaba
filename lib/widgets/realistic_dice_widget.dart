import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models/bozo_models.dart';
import '../theme/pen_theme.dart';

/// Photorealistic 3D-shaded ivory/resin Bozó die with recessed glossy pips,
/// contact shadow, 3D flip animation on face change / "Embaixo" inversion,
/// and subtle blue-pen lock indicator when kept on the table.
class RealisticDieWidget extends StatelessWidget {
  const RealisticDieWidget({
    super.key,
    required this.die,
    this.size = 58,
    this.interactive = true,
    this.onTap,
  });

  final DieState die;
  final double size;
  final bool interactive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final face = die.activeFace;

    return GestureDetector(
      onTap: interactive ? onTap : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            transform: Matrix4.identity()
              ..translateByDouble(0.0, die.kept ? -6.0 : 0.0, 0.0, 1.0)
              ..rotateZ(die.kept ? 0.0 : die.tiltRadians),
            child: TweenAnimationBuilder<double>(
              key: ValueKey('${die.id}_${die.rolledWithEmbaixo}_$face'),
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 340),
              curve: Curves.easeOutBack,
              builder: (context, t, _) {
                final angle = (1.0 - t.clamp(0.0, 1.0)) * pi * 0.45;
                final matrix = Matrix4.identity()
                  ..setEntry(3, 2, 0.0025)
                  ..rotateX(die.rolledWithEmbaixo ? angle : -angle * 0.5)
                  ..rotateY(angle * 0.45);
                return Transform(
                  alignment: Alignment.center,
                  transform: matrix,
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(size * 0.21),
                      boxShadow: [
                        // Deep tabletop contact shadow
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: die.kept ? 0.26 : 0.22,
                          ),
                          blurRadius: die.kept ? 12 : 7,
                          offset: Offset(2, die.kept ? 8 : 5),
                        ),
                        // Blue-pen halo when kept on the table
                        if (die.kept)
                          BoxShadow(
                            color: PenTheme.inkBlue.withValues(alpha: 0.35),
                            blurRadius: 0,
                            spreadRadius: 2.2,
                          ),
                      ],
                    ),
                    child: CustomPaint(
                      size: Size.square(size),
                      painter: _RealisticDieFacePainter(
                        face: face,
                        isEmbaixo: die.rolledWithEmbaixo,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 5),
          SizedBox(
            height: 16,
            child: die.kept
                ? Text(
                    'guardado',
                    style: PenTheme.handwriting(
                      size: 12,
                      weight: FontWeight.w700,
                      color: PenTheme.inkBlue,
                      height: 1.0,
                    ),
                  )
                : die.rolledWithEmbaixo
                    ? Text(
                        'embaixo',
                        style: PenTheme.handwriting(
                          size: 12,
                          weight: FontWeight.w700,
                          color: PenTheme.inkGold,
                          height: 1.0,
                        ),
                      )
                    : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _RealisticDieFacePainter extends CustomPainter {
  _RealisticDieFacePainter({
    required this.face,
    required this.isEmbaixo,
  });

  final int face;
  final bool isEmbaixo;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final radius = Radius.circular(size.width * 0.21);
    final rrect = RRect.fromRectAndRadius(rect, radius);

    // 1. Base ivory/bone resin die body with directional 3D lighting
    final bodyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFFFFFFF),
          Color(0xFFF7F3E9),
          Color(0xFFE7DFCE),
          Color(0xFFD5CBB5),
        ],
        stops: [0.0, 0.32, 0.78, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect, bodyPaint);

    // 2. Subtle outer bevel edge
    final bevelPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFFFFFFF),
          Color(0xFFC2B79E),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(0.6), bevelPaint);

    // 3. Soft concave face dish (characteristic of authentic rounded Bozó dice)
    final dishCenter = Offset(size.width * 0.5, size.height * 0.5);
    final dishRadius = size.width * 0.43;
    final dishPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.22, -0.22),
        radius: 0.95,
        colors: [
          const Color(0xFFEEE8D8).withValues(alpha: 0.75),
          const Color(0xFFFAF8F2).withValues(alpha: 0.95),
          const Color(0xFFFFFFFF).withValues(alpha: 0.3),
        ],
        stops: const [0.0, 0.72, 1.0],
      ).createShader(
        Rect.fromCircle(center: dishCenter, radius: dishRadius),
      );
    canvas.drawCircle(dishCenter, dishRadius, dishPaint);

    // 4. Optional subtle gold rim tint when flipped via "Embaixo"
    if (isEmbaixo) {
      final rimPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = PenTheme.inkGold.withValues(alpha: 0.55);
      canvas.drawRRect(rrect.deflate(1.2), rimPaint);
    }

    // 5. Recessed glossy pips
    final pipRadius = size.width * (face == 1 ? 0.115 : 0.088);
    final isRedOne = face == 1;
    for (final norm in _pipPositions(face)) {
      final center = Offset(norm.dx * size.width, norm.dy * size.height);
      _drawRecessedPip(canvas, center, pipRadius, isRed: isRedOne);
    }
  }

  void _drawRecessedPip(
    Canvas canvas,
    Offset center,
    double r, {
    required bool isRed,
  }) {
    // Bottom-right specular rim of carved indent
    canvas.drawCircle(
      center + Offset(r * 0.14, r * 0.14),
      r * 1.04,
      Paint()..color = Colors.white.withValues(alpha: 0.75),
    );

    // Glossy recessed pip fill
    final pipPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.28, 0.28),
        radius: 0.95,
        colors: isRed
            ? const [
                Color(0xFFD9362B),
                Color(0xFFA61D15),
                Color(0xFF6B0F0A),
              ]
            : const [
                Color(0xFF3E3B39),
                Color(0xFF1F1D1C),
                Color(0xFF0A0909),
              ],
        stops: const [0.0, 0.65, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: r));
    canvas.drawCircle(center, r, pipPaint);

    // Tiny glossy specular catchlight
    canvas.drawCircle(
      center + Offset(r * 0.24, r * 0.22),
      r * 0.22,
      Paint()..color = Colors.white.withValues(alpha: isRed ? 0.35 : 0.22),
    );
  }

  List<Offset> _pipPositions(int value) {
    const lo = 0.27;
    const mid = 0.50;
    const hi = 0.73;
    switch (value) {
      case 1:
        return const [Offset(mid, mid)];
      case 2:
        return const [Offset(lo, lo), Offset(hi, hi)];
      case 3:
        return const [Offset(lo, lo), Offset(mid, mid), Offset(hi, hi)];
      case 4:
        return const [
          Offset(lo, lo),
          Offset(hi, lo),
          Offset(lo, hi),
          Offset(hi, hi),
        ];
      case 5:
        return const [
          Offset(lo, lo),
          Offset(hi, lo),
          Offset(mid, mid),
          Offset(lo, hi),
          Offset(hi, hi),
        ];
      case 6:
      default:
        return const [
          Offset(lo, lo),
          Offset(hi, lo),
          Offset(lo, mid),
          Offset(hi, mid),
          Offset(lo, hi),
          Offset(hi, hi),
        ];
    }
  }

  @override
  bool shouldRepaint(covariant _RealisticDieFacePainter oldDelegate) =>
      oldDelegate.face != face || oldDelegate.isEmbaixo != isEmbaixo;
}
