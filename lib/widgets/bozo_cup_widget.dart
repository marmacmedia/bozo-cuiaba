import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models/bozo_models.dart';
import '../theme/pen_theme.dart';

/// Realistic stitched saddle-leather Bozó cup with lively shaking animation
/// and upside-down tabletop slam state.
class BozoCupWidget extends StatefulWidget {
  const BozoCupWidget({
    super.key,
    required this.phase,
    required this.diceCountInCup,
    required this.embaixoActive,
    this.onTapCup,
    this.onHoldStart,
    this.onHoldEnd,
  });

  final TurnPhase phase;
  final int diceCountInCup;
  final bool embaixoActive;
  final VoidCallback? onTapCup;
  final VoidCallback? onHoldStart;
  final VoidCallback? onHoldEnd;

  @override
  State<BozoCupWidget> createState() => _BozoCupWidgetState();
}

class _BozoCupWidgetState extends State<BozoCupWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shakeCtrl;
  double _dragLiftOffset = 0.0;

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant BozoCupWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phase != widget.phase) {
      _dragLiftOffset = 0.0;
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (widget.phase == TurnPhase.shaking) {
      _shakeCtrl.repeat(reverse: true);
    } else {
      _shakeCtrl.stop();
      _shakeCtrl.value = 0.5;
    }
  }

  @override
  void dispose() {
    _shakeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isShaking = widget.phase == TurnPhase.shaking;
    final isCupDown = widget.phase == TurnPhase.cupDown;
    final isReady = widget.phase == TurnPhase.readyToShake;

    return GestureDetector(
      onTap: isCupDown ? widget.onTapCup : null,
      onVerticalDragUpdate: isCupDown
          ? (details) {
              setState(() {
                // Only allow dragging upward (negative dy) up to -56px
                _dragLiftOffset =
                    (_dragLiftOffset + details.delta.dy).clamp(-56.0, 4.0);
              });
            }
          : null,
      onVerticalDragEnd: isCupDown
          ? (details) {
              final velocityY = details.primaryVelocity ?? 0.0;
              if (_dragLiftOffset <= -28.0 || velocityY <= -240.0) {
                setState(() => _dragLiftOffset = 0.0);
                widget.onTapCup?.call();
              } else {
                setState(() => _dragLiftOffset = 0.0);
              }
            }
          : null,
      onVerticalDragCancel: isCupDown
          ? () => setState(() => _dragLiftOffset = 0.0)
          : null,
      onTapDown: (isReady || isShaking)
          ? (_) {
              if (widget.phase == TurnPhase.readyToShake) {
                widget.onHoldStart?.call();
              }
            }
          : null,
      onTapUp: (isReady || isShaking)
          ? (_) {
              if (widget.phase == TurnPhase.shaking) {
                widget.onHoldEnd?.call();
              }
            }
          : null,
      onTapCancel: (isReady || isShaking)
          ? () {
              if (widget.phase == TurnPhase.shaking) {
                widget.onHoldEnd?.call();
              }
            }
          : null,
      child: AnimatedBuilder(
        animation: _shakeCtrl,
        builder: (context, child) {
          final wave = sin(_shakeCtrl.value * pi * 2);
          final dx = isShaking ? wave * 11.0 : 0.0;
          final dy = isShaking
              ? (cos(_shakeCtrl.value * pi * 4) * 7.0)
              : isCupDown
                  ? _dragLiftOffset
                  : 0.0;
          final tilt = isShaking
              ? wave * 0.22
              : isCupDown
                  ? (_dragLiftOffset * 0.002)
                  : -0.08;

          return Transform.translate(
            offset: Offset(dx, dy),
            child: Transform.rotate(
              angle: tilt,
              child: child,
            ),
          );
        },
        child: SizedBox(
          width: 118,
          height: 126,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size(110, 118),
                painter: _LeatherCupPainter(
                  upsideDown: isCupDown,
                  embaixoGlow: widget.embaixoActive,
                ),
              ),
              // Dice count or status stamp on cup
              Positioned(
                top: isCupDown ? 38 : 48,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.embaixoActive)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: PenTheme.paperWhite.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: PenTheme.inkGold,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          'EMBAIXO!',
                          style: PenTheme.handwriting(
                            size: 13,
                            weight: FontWeight.w700,
                            color: PenTheme.inkGold,
                            height: 1.0,
                          ),
                        ),
                      )
                    else
                      Text(
                        isCupDown
                            ? '↑ Levantar'
                            : isShaking
                                ? 'Sacudindo...'
                                : '${widget.diceCountInCup} dado${widget.diceCountInCup == 1 ? '' : 's'}',
                        style: PenTheme.handwriting(
                          size: 15,
                          weight: FontWeight.w700,
                          color: const Color(0xFFF3E6D3),
                        ),
                      ),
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

class _LeatherCupPainter extends CustomPainter {
  _LeatherCupPainter({
    required this.upsideDown,
    required this.embaixoGlow,
  });

  final bool upsideDown;
  final bool embaixoGlow;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Tabletop shadow beneath cup
    final shadowRect = Rect.fromCenter(
      center: Offset(w * 0.5, h * 0.93),
      width: upsideDown ? w * 0.86 : w * 0.66,
      height: 16,
    );
    canvas.drawOval(
      shadowRect,
      Paint()
        ..color = Colors.black.withValues(alpha: upsideDown ? 0.28 : 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    // Tapered leather cup silhouette (wide mouth at top when upright, wide mouth at bottom when slammed)
    final topHalf = upsideDown ? w * 0.30 : w * 0.42;
    final botHalf = upsideDown ? w * 0.42 : w * 0.30;
    final topY = h * 0.14;
    final botY = h * 0.88;
    final cx = w * 0.5;

    final bodyPath = Path()
      ..moveTo(cx - topHalf, topY)
      ..lineTo(cx + topHalf, topY)
      ..lineTo(cx + botHalf, botY)
      ..quadraticBezierTo(cx, botY + 10, cx - botHalf, botY)
      ..close();

    final leatherGradient = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: const [
          Color(0xFF3E2215),
          Color(0xFF7D4C30),
          Color(0xFF915B3B),
          Color(0xFF5D341F),
          Color(0xFF31190F),
        ],
        stops: const [0.0, 0.25, 0.48, 0.78, 1.0],
      ).createShader(Rect.fromLTWH(0, topY, w, botY - topY));

    canvas.drawPath(bodyPath, leatherGradient);

    // Optional gold glow rim when Embaixo is active
    if (embaixoGlow) {
      canvas.drawPath(
        bodyPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..color = PenTheme.inkGold.withValues(alpha: 0.85),
      );
    }

    // Subtle saddle stitching along left/right contour
    final stitchPaint = Paint()
      ..color = const Color(0xFFD9B68C).withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    for (double t = 0.12; t < 0.88; t += 0.11) {
      final y1 = topY + (botY - topY) * t;
      final y2 = topY + (botY - topY) * (t + 0.055);
      final xOff1 = topHalf + (botHalf - topHalf) * t - 7;
      final xOff2 = topHalf + (botHalf - topHalf) * (t + 0.055) - 7;
      canvas.drawLine(Offset(cx + xOff1, y1), Offset(cx + xOff2, y2), stitchPaint);
    }

    // Top ellipse (open felt mouth when upright, flat leather base when upside-down)
    final topOval = Rect.fromCenter(
      center: Offset(cx, topY),
      width: topHalf * 2,
      height: 18,
    );

    if (upsideDown) {
      // Closed leather base facing up
      canvas.drawOval(
        topOval,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF8B5636), Color(0xFF4B2818)],
          ).createShader(topOval),
      );
      canvas.drawOval(
        topOval,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xFF2B150B),
      );
    } else {
      // Dark felt interior of the cup mouth
      canvas.drawOval(
        topOval,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0xFF1A0F0A), Color(0xFF3E2417)],
          ).createShader(topOval),
      );
      // Rolled leather rim highlight
      canvas.drawOval(
        topOval,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.8
          ..color = const Color(0xFF9A6443),
      );
    }

    // Decorative leather band near the rim
    final bandY = upsideDown ? botY - 14 : topY + 14;
    final bandHalf = upsideDown ? botHalf - 2 : topHalf - 2;
    final bandPath = Path()
      ..moveTo(cx - bandHalf, bandY)
      ..quadraticBezierTo(cx, bandY + 8, cx + bandHalf, bandY);
    canvas.drawPath(
      bandPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xFF2A140A).withValues(alpha: 0.65),
    );
  }

  @override
  bool shouldRepaint(covariant _LeatherCupPainter oldDelegate) =>
      oldDelegate.upsideDown != upsideDown ||
      oldDelegate.embaixoGlow != embaixoGlow;
}
