import 'dart:math';

import '../models/bozo_models.dart';
import 'bozo_rules.dart';

/// Decision returned by the Bozó Bot after inspecting the table and opponents.
class BotDecision {
  const BotDecision({
    required this.shouldStopAndScore,
    this.categoryToScore,
    this.dieIdsToKeep = const {},
  });

  final bool shouldStopAndScore;
  final BozoCategory? categoryToScore;
  final Set<int> dieIdsToKeep;
}

/// Above-average strategic AI opponent modeled on real Cuiabá Bozó tactics:
///
/// 1. **1st column (Às, Duque, Terno) as escape/sacrifice column:**
///    Protects the high-value 2nd column (Quadra, Quina, Sena) for 3+ dice.
///    Prefers scoring low in Às/Duque (or even scratching Às/Duque) rather than
///    burning Quina for 10 (2 dice) or Sena for 12 (2 dice) early/mid-game.
///
/// 2. **Opponent-aware General cutting ("torar o General"):**
///    Because General has low probability (~4–6%), the Bot is willing to cut
///    General instead of burning 2-die Quina (10) or Sena (12) — especially
///    when the opponent has already scratched General. Conversely, if an
///    opponent already scored General (40 pts), the Bot protects General so it
///    retains comeback potential.
///
/// 3. **Free-shot chasing & short-scoring awareness:**
///    - On roll 2 with 4-of-a-kind and General open, locks the 4 dice and takes
///      a risk-free shot at General (worst case still Quadrada 30).
///    - Knows Fu is only 10 pts in Cuiabá short scoring (15 de boca), so won't
///      settle for normal Fu (10) when holding triple 6s (18+) or 5s (15+) with
///      Sena/Quina/Quadrada open.
///    - Never wastes Roll 1 locking a weak pair of 1s or 2s when 2nd/3rd column
///      targets are still open.
///
/// 4. **100% Fair RNG:**
///    The Bot never rolls or influences dice values; [BozoController] rolls all
///    dice for both human players and Bot using the exact same [Random] instance.
class BozoBot {
  BozoBot({Random? random}) : _random = random ?? Random();

  final Random _random;

  /// Occasionally calls "Embaixo" during a shake (~15%) for authentic Cuiabá
  /// table flavor. Since `7 - U(1..6)` has the exact same uniform distribution,
  /// this gives zero unfair advantage.
  bool shouldCallEmbaixo({required int rollNumber}) {
    return _random.nextDouble() < (rollNumber == 1 ? 0.16 : 0.12);
  }

  /// Evaluates current dice, Bot's open cells, and opponent scorecards to decide
  /// whether to stop and score now or choose the optimal subset of dice to keep.
  BotDecision decide({
    required PlayerState bot,
    required List<DieState> dice,
    required int rollNumber,
    List<PlayerState> opponents = const [],
  }) {
    final faces = dice.map((d) => d.activeFace).toList();
    final open = bot.openCategories;
    assert(open.isNotEmpty);

    final tableCtx = _TableContext.from(bot: bot, opponents: opponents);

    // 1. General de boca wins immediately!
    if (BozoRules.isGeneralDeBoca(faces, rollNumber: rollNumber)) {
      return BotDecision(
        shouldStopAndScore: true,
        categoryToScore: open.contains(BozoCategory.general)
            ? BozoCategory.general
            : open.first,
      );
    }

    // 2. General made on any roll and General is open -> take 40 pts immediately!
    if (BozoRules.isGeneral(faces) && open.contains(BozoCategory.general)) {
      return const BotDecision(
        shouldStopAndScore: true,
        categoryToScore: BozoCategory.general,
      );
    }

    // 3. Roll 1 ("de boca" bonus opportunities)
    if (rollNumber == 1) {
      // Quadrada de boca (35 pts): take unless desperate for General late-game
      if (BozoRules.isQuadrada(faces) && open.contains(BozoCategory.quadrada)) {
        final desperateForGeneral = open.contains(BozoCategory.general) &&
            tableCtx.remainingTurns <= 3 &&
            tableCtx.scoreDiff <= -30;
        if (!desperateForGeneral) {
          return const BotDecision(
            shouldStopAndScore: true,
            categoryToScore: BozoCategory.quadrada,
          );
        }
      }
      // Seguida de boca (25 pts): always take!
      if (BozoRules.isSeguida(faces) && open.contains(BozoCategory.seguida)) {
        return const BotDecision(
          shouldStopAndScore: true,
          categoryToScore: BozoCategory.seguida,
        );
      }
      // Fu de boca (15 pts): strong in short scoring (normal Fu is only 10)
      if (BozoRules.isFu(faces) && open.contains(BozoCategory.fu)) {
        return const BotDecision(
          shouldStopAndScore: true,
          categoryToScore: BozoCategory.fu,
        );
      }
    }

    // 4. Final roll (3rd): must score or strategically sacrifice/cut
    if (rollNumber >= BozoRules.maxRollsPerTurn) {
      return BotDecision(
        shouldStopAndScore: true,
        categoryToScore: _chooseBestScoreOrSacrifice(
          bot,
          faces,
          rollNumber,
          tableCtx,
        ),
      );
    }

    // 5. Roll 2 (or Roll 1 without de boca special): check if hand is already optimal
    if (BozoRules.isQuadrada(faces) && open.contains(BozoCategory.quadrada)) {
      // Pro move: if General is STILL open, locking the 4 matching dice and
      // rolling the 5th die is a risk-free shot at General (40) because
      // Quadrada (30) is already guaranteed!
      if (!open.contains(BozoCategory.general)) {
        return const BotDecision(
          shouldStopAndScore: true,
          categoryToScore: BozoCategory.quadrada,
        );
      }
    }

    if (BozoRules.isSeguida(faces) && open.contains(BozoCategory.seguida)) {
      return const BotDecision(
        shouldStopAndScore: true,
        categoryToScore: BozoCategory.seguida,
      );
    }

    if (BozoRules.isFu(faces) && open.contains(BozoCategory.fu)) {
      // In Cuiabá short scoring, normal Fu is only 10 pts. If our triple is
      // 6s or 5s and Sena/Quina or Quadrada is open, prefer chasing 18–30 pts!
      final counts = BozoRules.countFaces(faces);
      final tripleFace = counts.entries.firstWhere((e) => e.value == 3).key;
      final highTripleCanChase = tripleFace >= 5 &&
          (open.contains(_numericCategoryForFace(tripleFace)) ||
              open.contains(BozoCategory.quadrada));
      if (!highTripleCanChase) {
        return const BotDecision(
          shouldStopAndScore: true,
          categoryToScore: BozoCategory.fu,
        );
      }
    }

    // Choose optimal dice to keep for the next roll
    final keepIds = _chooseDiceToKeep(bot, dice, rollNumber, tableCtx);
    if (keepIds.length == 5) {
      return BotDecision(
        shouldStopAndScore: true,
        categoryToScore: _chooseBestScoreOrSacrifice(
          bot,
          faces,
          rollNumber,
          tableCtx,
        ),
      );
    }

    return BotDecision(
      shouldStopAndScore: false,
      dieIdsToKeep: keepIds,
    );
  }

  /// Evaluates every open cell using **Net Value = Points - Opportunity Cost**
  /// reflecting authentic Cuiabá strategy (1st-column escape, protecting 2nd
  /// column for 3+ dice, and opponent-aware General cutting).
  BozoCategory _chooseBestScoreOrSacrifice(
    PlayerState bot,
    List<int> faces,
    int rollNumber,
    _TableContext ctx,
  ) {
    final open = bot.openCategories;
    BozoCategory? bestCat;
    double bestNetValue = -99999.0;

    for (final cat in open) {
      final pts = BozoRules.calculateScore(cat, faces, rollNumber: rollNumber);
      final oppCost = _opportunityCost(cat, ctx);

      double netValue = pts - oppCost;

      // Small tie-breaker preference for completing strong 3+ die 2nd-column
      // hits or valuable specials cleanly.
      if (pts > 0) {
        if (cat.isNumeric && cat.faceValue! >= 4) {
          final count = pts ~/ cat.faceValue!;
          if (count >= 4) {
            netValue += 3.5;
          } else if (count == 3) {
            netValue += 2.0;
          }
        } else if (cat == BozoCategory.general) {
          netValue += 8.0;
        } else if (cat == BozoCategory.quadrada) {
          netValue += 4.0;
        } else if (cat == BozoCategory.seguida) {
          netValue += 2.5;
        }
      }

      if (netValue > bestNetValue) {
        bestNetValue = netValue;
        bestCat = cat;
      }
    }

    return bestCat ?? open.first;
  }

  /// Expected future value sacrificed by closing [cat] now.
  ///
  /// Key Cuiabá dynamics baked into these numbers:
  /// - 1st column (Às=2.5, Duque=5.0, Terno=8.0) is the natural escape/sacrifice
  ///   column: marking 1 Às (-1.5) or scratching Às (-2.5) or marking 2 Duque
  ///   (-3.0) easily beats burning Quadra=8 (-4.0), Quina=10 (-5.5), or Sena=12 (-7.0).
  /// - General's opportunity cost depends on the opponent's scorecard:
  ///   * Opponent already scratched General -> 4.5 (very willing to cut General
  ///     instead of burning Quina 10 or Sena 12!)
  ///   * Neither has General yet -> 5.2 (still willing to cut General instead
  ///     of burning Quina 10 or Sena 12 once Às/Duque escapes are spent)
  ///   * Opponent already scored General (40) -> 13.0 (protects General!)
  double _opportunityCost(BozoCategory cat, _TableContext ctx) {
    // Late-game compression: with <= 3 turns left, fewer chances remain to
    // re-hit a 2nd-column cell, so burning 2 dice becomes less painful.
    final double midColLateFactor = ctx.remainingTurns <= 2
        ? 0.72
        : ctx.remainingTurns == 3
            ? 0.85
            : 1.0;

    switch (cat) {
      // --- 1st Column (escape / sacrifice column) ---
      case BozoCategory.as_:
        return 2.5;
      case BozoCategory.duque:
        return 5.0;
      case BozoCategory.terno:
        return 8.0;

      // --- 2nd Column (protect for 3+ dice!) ---
      case BozoCategory.quadra:
        return 12.0 * midColLateFactor;
      case BozoCategory.quina:
        return 15.5 * midColLateFactor;
      case BozoCategory.sena:
        return 19.0 * midColLateFactor;

      // --- 3rd Column (Cuiabá short-scoring specials) ---
      case BozoCategory.fu:
        return 8.5;
      case BozoCategory.seguida:
        return 13.5 * midColLateFactor;
      case BozoCategory.quadrada:
        return 15.0 * midColLateFactor;
      case BozoCategory.general:
        if (ctx.opponentScoredGeneral) {
          // Opponent has 40 pts in General — keep ours alive to stay competitive!
          return 13.0;
        }
        if (ctx.remainingTurns <= 4 && ctx.scoreDiff <= -25) {
          // Far behind late in the game — keep General as comeback path
          return 11.5;
        }
        if (ctx.opponentScratchedGeneral) {
          // Opponent already cut General — cutting ours is very cheap!
          return 4.5;
        }
        // Standard Cuiabá play: low probability makes cutting General better
        // than settling for 2-die Quina (10) or 2-die Sena (12).
        return 5.2;
    }
  }

  Set<int> _chooseDiceToKeep(
    PlayerState bot,
    List<DieState> dice,
    int rollNumber,
    _TableContext ctx,
  ) {
    final open = bot.openCategories;
    final faces = dice.map((d) => d.activeFace).toList();
    final counts = BozoRules.countFaces(faces);

    // 1. 4 of a kind -> ALWAYS keep all 4!
    //    (Free shot at General 40 or 5×face, while keeping Quadrada 30 locked!)
    for (final entry in counts.entries) {
      if (entry.value == 4) {
        return dice
            .where((d) => d.activeFace == entry.key)
            .map((d) => d.id)
            .toSet();
      }
    }

    // 2. 3 of a kind -> strong foundation for 2nd column (18-30) or Quadrada (30)
    final triples = counts.entries.where((e) => e.value == 3).toList();
    if (triples.isNotEmpty) {
      final face = triples.first.key;
      final cat = _numericCategoryForFace(face);
      final worthChasing = face >= 4 ||
          open.contains(BozoCategory.quadrada) ||
          open.contains(BozoCategory.general) ||
          open.contains(BozoCategory.fu) ||
          open.contains(cat);
      if (worthChasing) {
        return dice.where((d) => d.activeFace == face).map((d) => d.id).toSet();
      }
    }

    // 3. 4 out of 5 toward Seguida (when Seguida is open)
    //    Prefer open-ended {2, 3, 4, 5} (needs 1 OR 6 -> 33% per roll!)
    if (open.contains(BozoCategory.seguida)) {
      final uniqueFaces = faces.toSet();
      final openEnded = const {2, 3, 4, 5};
      if (uniqueFaces.containsAll(openEnded)) {
        return _firstIdsForFaces(dice, openEnded);
      }
      for (final targetStraight in const [
        {2, 3, 4, 5, 6},
        {1, 2, 3, 4, 5},
      ]) {
        final overlap = uniqueFaces.intersection(targetStraight);
        if (overlap.length == 4) {
          return _firstIdsForFaces(dice, overlap);
        }
      }
    }

    // 4. Two pairs
    final pairs = counts.entries.where((e) => e.value == 2).toList()
      ..sort((a, b) => b.key.compareTo(a.key));
    if (pairs.length == 2) {
      final highPairFace = pairs[0].key;
      final highPairCat = _numericCategoryForFace(highPairFace);

      // On Roll 1, if high pair is 6s or 5s and its 2nd-column slot (or Quadrada)
      // is open, chase 3-4 of that high number (18-30 pts) instead of settling
      // for 10-pt short-scoring Fu!
      final chaseHighPairInsteadOfFu = rollNumber == 1 &&
          highPairFace >= 5 &&
          (open.contains(highPairCat) || open.contains(BozoCategory.quadrada));

      if (open.contains(BozoCategory.fu) && !chaseHighPairInsteadOfFu) {
        final pairFaces = {pairs[0].key, pairs[1].key};
        return dice
            .where((d) => pairFaces.contains(d.activeFace))
            .map((d) => d.id)
            .toSet();
      }

      // Otherwise keep the best open pair (preferring 2nd column)
      final chosenFace = _bestPairFace(pairs, open);
      if (chosenFace != null) {
        return dice
            .where((d) => d.activeFace == chosenFace)
            .map((d) => d.id)
            .toSet();
      }
    }

    // 5. Single pair
    if (pairs.length == 1) {
      final pairFace = pairs.first.key;
      final pairCat = _numericCategoryForFace(pairFace);

      // Strong 2nd-column pair (4, 5, 6) -> keep if its slot or Quadrada/Fu is open
      if (pairFace >= 4 &&
          (open.contains(pairCat) ||
              open.contains(BozoCategory.quadrada) ||
              open.contains(BozoCategory.fu))) {
        return dice
            .where((d) => d.activeFace == pairFace)
            .map((d) => d.id)
            .toSet();
      }

      // Low 1st-column pair (1, 2, 3):
      // Cuiabá tactic: on Roll 1, DO NOT waste the turn locking a weak pair of
      // 1s or 2s when 2nd-column or Seguida/Quadrada slots are still open!
      final highTargetsStillOpen = ctx.midColOpenCount > 0 ||
          open.contains(BozoCategory.seguida) ||
          open.contains(BozoCategory.quadrada);

      if (rollNumber == 1 && pairFace <= 2 && highTargetsStillOpen) {
        // Better to keep a lone open 6/5 or reroll all 5 fresh!
        final highSingle = _bestHighSingleDie(dice, open);
        return highSingle == null ? {} : {highSingle};
      }

      if (open.contains(pairCat) ||
          open.contains(BozoCategory.quadrada) ||
          open.contains(BozoCategory.fu)) {
        return dice
            .where((d) => d.activeFace == pairFace)
            .map((d) => d.id)
            .toSet();
      }
    }

    // 6. On Roll 1, 3 consecutive middle dice (2-3-4 or 3-4-5) when Seguida is open
    if (rollNumber == 1 && open.contains(BozoCategory.seguida)) {
      final uniqueFaces = faces.toSet();
      for (final run in const [
        {3, 4, 5},
        {2, 3, 4},
      ]) {
        if (uniqueFaces.containsAll(run)) {
          return _firstIdsForFaces(dice, run);
        }
      }
    }

    // 7. Keep a single open 6 or 5 (2nd column) if available; otherwise reroll all 5!
    final highSingle = _bestHighSingleDie(dice, open);
    return highSingle == null ? {} : {highSingle};
  }

  Set<int> _firstIdsForFaces(List<DieState> dice, Set<int> targetFaces) {
    final seen = <int>{};
    final ids = <int>{};
    for (final d in dice) {
      if (targetFaces.contains(d.activeFace) && !seen.contains(d.activeFace)) {
        seen.add(d.activeFace);
        ids.add(d.id);
      }
    }
    return ids;
  }

  int? _bestPairFace(List<MapEntry<int, int>> sortedPairsDesc, List<BozoCategory> open) {
    for (final p in sortedPairsDesc) {
      if (p.key >= 4 && open.contains(_numericCategoryForFace(p.key))) {
        return p.key;
      }
    }
    for (final p in sortedPairsDesc) {
      if (open.contains(_numericCategoryForFace(p.key))) {
        return p.key;
      }
    }
    return sortedPairsDesc.isEmpty ? null : sortedPairsDesc.first.key;
  }

  int? _bestHighSingleDie(List<DieState> dice, List<BozoCategory> open) {
    for (final f in const [6, 5]) {
      if (open.contains(_numericCategoryForFace(f))) {
        for (final d in dice) {
          if (d.activeFace == f) return d.id;
        }
      }
    }
    return null;
  }

  BozoCategory _numericCategoryForFace(int face) {
    switch (face) {
      case 1:
        return BozoCategory.as_;
      case 2:
        return BozoCategory.duque;
      case 3:
        return BozoCategory.terno;
      case 4:
        return BozoCategory.quadra;
      case 5:
        return BozoCategory.quina;
      default:
        return BozoCategory.sena;
    }
  }
}

class _TableContext {
  const _TableContext({
    required this.remainingTurns,
    required this.midColOpenCount,
    required this.scoreDiff,
    required this.opponentScoredGeneral,
    required this.opponentScratchedGeneral,
  });

  factory _TableContext.from({
    required PlayerState bot,
    required List<PlayerState> opponents,
  }) {
    final open = bot.openCategories;
    final midColOpenCount = open
        .where((c) =>
            c == BozoCategory.quadra ||
            c == BozoCategory.quina ||
            c == BozoCategory.sena)
        .length;

    bool oppScoredGen = false;
    bool oppAllScratchedGen = opponents.isNotEmpty;
    int bestOppScore = 0;

    for (final opp in opponents) {
      if (opp.totalScore > bestOppScore) {
        bestOppScore = opp.totalScore;
      }
      final gen = opp.scores[BozoCategory.general];
      if (gen != null && !gen.scratched && gen.points > 0) {
        oppScoredGen = true;
      }
      if (gen == null || !gen.scratched) {
        oppAllScratchedGen = false;
      }
    }

    return _TableContext(
      remainingTurns: open.length,
      midColOpenCount: midColOpenCount,
      scoreDiff: bot.totalScore - bestOppScore,
      opponentScoredGeneral: oppScoredGen,
      opponentScratchedGeneral: oppAllScratchedGen,
    );
  }

  final int remainingTurns;
  final int midColOpenCount;
  final int scoreDiff;
  final bool opponentScoredGeneral;
  final bool opponentScratchedGeneral;
}
