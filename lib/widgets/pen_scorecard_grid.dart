import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models/bozo_models.dart';
import '../theme/pen_theme.dart';

/// Hand-drawn blue-pen Bozó scorecard faithfully replicating the user's attached
/// drawing:
///
///        M                  (Player initial centered above the grid)
///
///    Às  | Quadra | Fu
///  ------+--------+------
///  Duque | Quina  | Seg
///  ------+--------+------
///  Terno | Sena   | Quad
///                 |------   (Extra bottom-right stroke for General!)
///                 | Gen
///
class PenScorecardGrid extends StatelessWidget {
  const PenScorecardGrid({
    super.key,
    required this.player,
    required this.playerIndex,
    required this.isActiveTurn,
    required this.showHints,
    this.scorePreviews = const {},
    this.provisionalScore,
    this.onCategoryTap,
  });

  final PlayerState player;
  final int playerIndex;
  final bool isActiveTurn;
  final bool showHints;
  final Map<BozoCategory, int> scorePreviews;
  final ProvisionalScore? provisionalScore;
  final void Function(BozoCategory category)? onCategoryTap;

  @override
  Widget build(BuildContext context) {
    final canInteract = isActiveTurn && onCategoryTap != null && !player.isBot;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Player name drawn above the grid (up to 7 chars + ellipsis if longer)
        _PlayerNameHeader(
          displayName: player.shortDisplayName,
          totalScore: player.totalScore,
          isActiveTurn: isActiveTurn,
          isBot: player.isBot,
        ),
        const SizedBox(height: 4),
        // The iconic blue-pen `#` grid with the bottom-right General stroke
        AspectRatio(
          aspectRatio: 0.78,
          child: CustomPaint(
            painter: _ScorecardGridLinesPainter(
              seed: 17 + playerIndex * 31,
              strokeColor: isActiveTurn
                  ? PenTheme.inkBlue
                  : PenTheme.inkBlue.withValues(alpha: 0.72),
              strokeWidth: isActiveTurn ? 2.5 : 2.1,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final cellW = constraints.maxWidth / 3;
                final cellH = constraints.maxHeight / 4;

                return Stack(
                  children: [
                    for (final category in BozoCategory.values)
                      Positioned(
                        left: category.column * cellW,
                        top: category.row * cellH,
                        width: cellW,
                        height: cellH,
                        child: _ScoreCell(
                          category: category,
                          entry: player.scores[category],
                          provisionalEntry:
                              provisionalScore?.category == category
                                  ? provisionalScore!.entry
                                  : null,
                          previewPoints: canInteract
                              ? scorePreviews[category]
                              : null,
                          showHint: showHints,
                          canTap: canInteract && !player.isFilled(category),
                          onTap: () => onCategoryTap?.call(category),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _PlayerNameHeader extends StatelessWidget {
  const _PlayerNameHeader({
    required this.displayName,
    required this.totalScore,
    required this.isActiveTurn,
    required this.isBot,
  });

  final String displayName;
  final int totalScore;
  final bool isActiveTurn;
  final bool isBot;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            CustomPaint(
              painter: isActiveTurn ? _ActiveUnderlinePainter() : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      softWrap: false,
                      style: PenTheme.initialScript(
                        size: 27,
                        color: isActiveTurn
                            ? PenTheme.inkBlue
                            : PenTheme.inkBlue.withValues(alpha: 0.65),
                      ),
                    ),
                    if (isBot) ...[
                      const SizedBox(width: 3),
                      Text(
                        'bot',
                        style: PenTheme.handwriting(
                          size: 11,
                          color: PenTheme.inkBlueSoft,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$totalScore',
              style: PenTheme.handwriting(
                size: 16,
                weight: FontWeight.w600,
                color: PenTheme.inkBlueSoft,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScoreCell extends StatelessWidget {
  const _ScoreCell({
    required this.category,
    required this.entry,
    this.provisionalEntry,
    required this.previewPoints,
    required this.showHint,
    required this.canTap,
    required this.onTap,
  });

  final BozoCategory category;
  final ScoreEntry? entry;
  final ScoreEntry? provisionalEntry;
  final int? previewPoints;
  final bool showHint;
  final bool canTap;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool isProvisional = entry == null && provisionalEntry != null;
    final bool beatsProvisional = isProvisional &&
        previewPoints != null &&
        previewPoints! > provisionalEntry!.points;
    final bool hasPositivePreview =
        entry == null && !isProvisional && previewPoints != null && previewPoints! > 0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: canTap ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        splashColor: isProvisional
            ? PenTheme.inkProvisional.withValues(alpha: 0.18)
            : PenTheme.inkBlueTint,
        child: Container(
          margin: const EdgeInsets.all(2.5),
          decoration: isProvisional
              ? BoxDecoration(
                  color: PenTheme.inkProvisional.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: PenTheme.inkProvisional.withValues(alpha: 0.72),
                    width: 1.4,
                  ),
                )
              : hasPositivePreview
                  ? BoxDecoration(
                      color: PenTheme.inkBlue.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    )
                  : null,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Subtle category hint in corner/center when empty
              if (showHint && entry == null)
                Align(
                  alignment: (hasPositivePreview || isProvisional)
                      ? Alignment.topLeft
                      : Alignment.center,
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Text(
                      category.shortHint,
                      style: PenTheme.handwriting(
                        size: (hasPositivePreview || isProvisional) ? 10 : 14,
                        weight: FontWeight.w500,
                        color: isProvisional
                            ? PenTheme.inkProvisional.withValues(alpha: 0.55)
                            : PenTheme.inkBlueGhost,
                        height: 1.0,
                      ),
                    ),
                  ),
                ),

              // Provisional doubles score (orange pen) from 1st partner
              if (isProvisional)
                provisionalEntry!.scratched
                    ? CustomPaint(
                        size: const Size(26, 26),
                        painter: _HandDrawnXPainter(
                          seed: category.index * 13 + 7,
                          color: PenTheme.inkProvisional,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${provisionalEntry!.points}',
                            style: PenTheme.handwriting(
                              size: 21,
                              weight: FontWeight.w700,
                              color: PenTheme.inkProvisional,
                              height: 1.0,
                            ),
                          ),
                          if (provisionalEntry!.deBoca)
                            Text(
                              '★',
                              style: TextStyle(
                                fontSize: 10,
                                color: PenTheme.inkProvisional,
                                height: 1.0,
                              ),
                            ),
                        ],
                      ),

              // If 2nd partner beats the provisional score in this same cell, show upgrade hint!
              if (beatsProvisional)
                Align(
                  alignment: Alignment.bottomRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: PenTheme.paperWhite.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '→$previewPoints',
                      style: PenTheme.handwriting(
                        size: 11,
                        weight: FontWeight.w700,
                        color: PenTheme.inkBlue,
                        height: 1.0,
                      ),
                    ),
                  ),
                ),

              // Permanent filled score or hand-drawn X (blue pen)
              if (entry != null)
                entry!.scratched
                    ? CustomPaint(
                        size: const Size(28, 28),
                        painter: _HandDrawnXPainter(
                          seed: category.index * 13 + 7,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${entry!.points}',
                            style: PenTheme.handwriting(
                              size: 22,
                              weight: FontWeight.w700,
                              color: PenTheme.inkBlueDark,
                              height: 1.0,
                            ),
                          ),
                          if (entry!.deBoca)
                            Text(
                              '★',
                              style: TextStyle(
                                fontSize: 10,
                                color: PenTheme.inkGold,
                                height: 1.0,
                              ),
                            ),
                        ],
                      ),

              // Available positive score preview (tappable)
              if (hasPositivePreview)
                Text(
                  '+$previewPoints',
                  style: PenTheme.handwriting(
                    size: 19,
                    weight: FontWeight.w700,
                    color: PenTheme.inkBlueSoft,
                    height: 1.0,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paints the hand-drawn blue ballpoint pen `#` grid + bottom-right General line
/// matching the exact structure from the user's sketch.
class _ScorecardGridLinesPainter extends CustomPainter {
  _ScorecardGridLinesPainter({
    required this.seed,
    required this.strokeColor,
    required this.strokeWidth,
  });

  final int seed;
  final Color strokeColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rng = Random(seed);
    double w(double amp) => (rng.nextDouble() - 0.5) * amp;

    final paint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final col1X = size.width / 3;
    final col2X = (size.width * 2) / 3;
    final row1Y = size.height * 0.25;
    final row2Y = size.height * 0.50;
    final row3Y = size.height * 0.75;

    // 1. Left vertical line (spans Às/Duque/Terno vs Quadra/Quina/Sena — rows 0..2)
    final v1 = Path()
      ..moveTo(col1X + w(2.2), size.height * 0.02 + w(2))
      ..quadraticBezierTo(
        col1X + w(3.0),
        size.height * 0.38,
        col1X + w(2.2),
        size.height * 0.76 + w(3),
      );
    canvas.drawPath(v1, paint);

    // 2. Right vertical line stops right at row3Y (forming an L corner with h3)
    //    so the General cell below has ONLY a top border and no left border.
    final v2EndY = row3Y + w(1.5);
    final v2 = Path()
      ..moveTo(col2X + w(2.2), size.height * 0.02 + w(2))
      ..quadraticBezierTo(
        col2X + w(2.8),
        size.height * 0.38,
        col2X + w(1.6),
        v2EndY,
      );
    canvas.drawPath(v2, paint);

    // 3. First horizontal line across all 3 columns
    final h1 = Path()
      ..moveTo(size.width * 0.03 + w(2), row1Y + w(2.2))
      ..quadraticBezierTo(
        size.width * 0.50,
        row1Y + w(3.2),
        size.width * 0.97 + w(2),
        row1Y + w(2.2),
      );
    canvas.drawPath(h1, paint);

    // 4. Second horizontal line across all 3 columns
    final h2 = Path()
      ..moveTo(size.width * 0.03 + w(2), row2Y + w(2.2))
      ..quadraticBezierTo(
        size.width * 0.50,
        row2Y + w(3.2),
        size.width * 0.97 + w(2),
        row2Y + w(2.2),
      );
    canvas.drawPath(h2, paint);

    // 5. Iconic bottom-right horizontal line extending ONLY across column 3
    //    (separating Quadrada above and General below, exactly as drawn!)
    final h3 = Path()
      ..moveTo(col2X - 2 + w(1.5), row3Y + w(2.0))
      ..quadraticBezierTo(
        col2X + (size.width - col2X) * 0.5,
        row3Y + w(2.2),
        size.width * 0.97 + w(2),
        row3Y + w(2.0),
      );
    canvas.drawPath(h3, paint);
  }

  @override
  bool shouldRepaint(covariant _ScorecardGridLinesPainter oldDelegate) =>
      oldDelegate.seed != seed ||
      oldDelegate.strokeColor != strokeColor ||
      oldDelegate.strokeWidth != strokeWidth;
}

class _HandDrawnXPainter extends CustomPainter {
  _HandDrawnXPainter({required this.seed, this.color});
  final int seed;
  final Color? color;

  @override
  void paint(Canvas canvas, Size size) {
    final rng = Random(seed);
    double j() => (rng.nextDouble() - 0.5) * 2.4;

    final paint = Paint()
      ..color = color ?? PenTheme.inkBlue.withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    final p1 = Path()
      ..moveTo(4 + j(), 4 + j())
      ..quadraticBezierTo(
        size.width * 0.5 + j(),
        size.height * 0.5 + j(),
        size.width - 4 + j(),
        size.height - 4 + j(),
      );
    final p2 = Path()
      ..moveTo(size.width - 4 + j(), 4 + j())
      ..quadraticBezierTo(
        size.width * 0.5 + j(),
        size.height * 0.5 + j(),
        4 + j(),
        size.height - 4 + j(),
      );
    canvas.drawPath(p1, paint);
    canvas.drawPath(p2, paint);
  }

  @override
  bool shouldRepaint(covariant _HandDrawnXPainter oldDelegate) =>
      oldDelegate.seed != seed || oldDelegate.color != color;
}

class _ActiveUnderlinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = PenTheme.inkBlue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    final path = Path()
      ..moveTo(2, size.height - 2)
      ..quadraticBezierTo(
        size.width * 0.5,
        size.height + 1.5,
        size.width - 2,
        size.height - 3,
      );
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
