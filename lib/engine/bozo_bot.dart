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
/// 3. **Strict open-category discipline & exact single-target solver:**
///    - Never keeps pairs/triples/quads of a closed numeric category when no
///      duplicate-based special (`Fu`, `Quadrada`, `General`) is open.
///    - When chasing `Seguida` (especially as the last remaining slot), only
///      keeps **distinct** faces forming the best straight (preferring open-ended
///      `2-3-4-5`), never keeping duplicate dice that would kill the straight.
///    - On roll 2 with 4-of-a-kind and General open, locks the 4 dice and takes
///      a risk-free shot at General (worst case still Quadrada 30).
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
      // Quadrada de boca (35 pts):
      // - In the first 4 rounds, if the 4-of-a-kind is a 2nd-column face (4, 5, 6)
      //   whose numeric slot is still open, keep the 4 dice to take free shots at
      //   General/5-of-a-kind and mark the 2nd column (16/20/24+) instead of
      //   burning Quadrada early!
      // - Otherwise take Quadrada de boca unless desperate for General late-game.
      if (BozoRules.isQuadrada(faces) && open.contains(BozoCategory.quadrada)) {
        final preferEarlyMidCol =
            _isEarlyMidColQuadPriority(faces, open, tableCtx);
        final desperateForGeneral = open.contains(BozoCategory.general) &&
            tableCtx.needsGeneralToCatchUp;
        if (!preferEarlyMidCol && !desperateForGeneral) {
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
      // Keep the 4 matching dice and roll the 5th die for a free shot at General
      // or 5×face if General is open OR if we're in the first 4 rounds chasing
      // the 2nd column (Sena/Quina/Quadra) instead of Quadrada!
      final preferEarlyMidCol =
          _isEarlyMidColQuadPriority(faces, open, tableCtx);
      if (!open.contains(BozoCategory.general) && !preferEarlyMidCol) {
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

  /// True during the first 4 rounds when holding 4-of-a-kind of a 2nd-column
  /// face (4, 5, or 6) whose numeric slot is still open — Cuiabá players
  /// prefer locking 16/20/24 in the 2nd column early and saving Quadrada for
  /// lower dice or a natural triple later!
  bool _isEarlyMidColQuadPriority(
    List<int> faces,
    List<BozoCategory> open,
    _TableContext ctx,
  ) {
    if (ctx.turnsPlayed >= 4) return false;
    final counts = BozoRules.countFaces(faces);
    for (final entry in counts.entries) {
      if (entry.value >= 4 &&
          entry.key >= 4 &&
          open.contains(_numericCategoryForFace(entry.key))) {
        return true;
      }
    }
    return false;
  }

  /// Evaluates every open cell using **Net Value = Points - Opportunity Cost**
  /// reflecting authentic Cuiabá strategy (1st-column escape, protecting 2nd
  /// column for 3+ dice, early 2nd-column priority over Quadrada, and
  /// projected-score General cutting).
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

      if (pts > 0) {
        if (cat.isNumeric && cat.faceValue! >= 4) {
          final count = pts ~/ cat.faceValue!;
          if (count >= 4) {
            netValue += 3.5;
            // In the first 4 rounds, prioritize scoring 4+ of Quadra/Quina/Sena
            // (16/20/24+) in the 2nd column over Quadrada (30), saving Quadrada
            // for lower dice or a later triple.
            if (ctx.turnsPlayed < 4) {
              netValue += 14.5;
            }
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
  double _opportunityCost(BozoCategory cat, _TableContext ctx) {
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
          return 13.0;
        }
        // Only protect General for comeback when projected/reachable points
        // without General genuinely fall well short of the opponent!
        if (ctx.needsGeneralToCatchUp) {
          return 11.5;
        }
        if (ctx.opponentScratchedGeneral) {
          return 4.5;
        }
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

    // 0. Exact single-target solver when only 1 category remains open!
    if (open.length == 1) {
      return _chooseDiceForSingleTarget(open.first, dice);
    }

    final faces = dice.map((d) => d.activeFace).toList();
    final counts = BozoRules.countFaces(faces);

    bool canUseForFour(int face) =>
        open.contains(BozoCategory.general) ||
        open.contains(BozoCategory.quadrada) ||
        open.contains(_numericCategoryForFace(face));

    bool canUseForMultiples(int face) =>
        open.contains(_numericCategoryForFace(face)) ||
        open.contains(BozoCategory.quadrada) ||
        open.contains(BozoCategory.general) ||
        open.contains(BozoCategory.fu);

    // 1. 4 of a kind -> keep all 4 ONLY if General, Quadrada, or that numeric slot is open!
    for (final entry in counts.entries) {
      if (entry.value == 4 && canUseForFour(entry.key)) {
        return dice
            .where((d) => d.activeFace == entry.key)
            .map((d) => d.id)
            .toSet();
      }
    }

    // 2. 3 of a kind -> ONLY keep if its numeric slot or Quadrada/General/Fu is open!
    final triples = counts.entries
        .where((e) => e.value == 3 && canUseForMultiples(e.key))
        .toList();
    if (triples.isNotEmpty) {
      final face = triples.first.key;
      return dice.where((d) => d.activeFace == face).map((d) => d.id).toSet();
    }

    // 3. 4 out of 5 distinct faces toward Seguida (when Seguida is open)
    if (open.contains(BozoCategory.seguida)) {
      final straightKeep = _bestSeguidaSubset(dice);
      if (straightKeep.length == 4) {
        return straightKeep;
      }
    }

    // 4. Two pairs (strictly only using open categories!)
    final pairs = counts.entries.where((e) => e.value == 2).toList()
      ..sort((a, b) => b.key.compareTo(a.key));
    if (pairs.length == 2) {
      final highPairFace = pairs[0].key;
      final highPairCat = _numericCategoryForFace(highPairFace);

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

      final chosenFace = _bestOpenPairFace(pairs, open);
      if (chosenFace != null) {
        return dice
            .where((d) => d.activeFace == chosenFace)
            .map((d) => d.id)
            .toSet();
      }
    }

    // 5. Single pair (strictly only if that face's numeric slot or Quadrada/General/Fu is open!)
    if (pairs.length == 1) {
      final pairFace = pairs.first.key;
      final pairCat = _numericCategoryForFace(pairFace);

      if (canUseForMultiples(pairFace)) {
        // Strong 2nd-column pair (4, 5, 6)
        if (pairFace >= 4) {
          return dice
              .where((d) => d.activeFace == pairFace)
              .map((d) => d.id)
              .toSet();
        }

        // Low 1st-column pair (1, 2, 3): on Roll 1, don't waste the turn locking
        // a weak pair of 1s or 2s when high targets are still open!
        final highTargetsStillOpen = ctx.midColOpenCount > 0 ||
            open.contains(BozoCategory.seguida) ||
            open.contains(BozoCategory.quadrada);

        if (rollNumber == 1 && pairFace <= 2 && highTargetsStillOpen) {
          final highSingle = _bestOpenHighSingleDie(dice, open);
          if (highSingle != null) return {highSingle};
          if (open.contains(BozoCategory.seguida)) {
            final straight3 = _bestSeguidaSubset(dice);
            if (straight3.length >= 3) return straight3;
          }
          return {};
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
    }

    // 6. 3 distinct faces toward Seguida (when Seguida is open)
    if (open.contains(BozoCategory.seguida)) {
      final straightKeep = _bestSeguidaSubset(dice);
      if (straightKeep.length >= 3) {
        return straightKeep;
      }
    }

    // 7. Keep a single open high die (6, 5, or 4) ONLY if its numeric slot is open
    final highSingle = _bestOpenHighSingleDie(dice, open);
    if (highSingle != null) {
      return {highSingle};
    }

    // 8. If Seguida is open (even with only 2 distinct dice), keep distinct straight dice
    if (open.contains(BozoCategory.seguida)) {
      return _bestSeguidaSubset(dice);
    }

    // 9. Otherwise if any numeric slot is open, keep matching dice for the highest open numeric
    for (final cat in open.where((c) => c.isNumeric).toList()
      ..sort((a, b) => b.faceValue!.compareTo(a.faceValue!))) {
      final matches = dice
          .where((d) => d.activeFace == cat.faceValue)
          .map((d) => d.id)
          .toSet();
      if (matches.isNotEmpty) return matches;
    }

    return {};
  }

  /// Exact optimal keep policy when only a single [target] category remains open.
  Set<int> _chooseDiceForSingleTarget(BozoCategory target, List<DieState> dice) {
    final faces = dice.map((d) => d.activeFace).toList();
    final counts = BozoRules.countFaces(faces);

    if (target.isNumeric) {
      final wanted = target.faceValue!;
      return dice
          .where((d) => d.activeFace == wanted)
          .map((d) => d.id)
          .toSet();
    }

    switch (target) {
      case BozoCategory.seguida:
        // NEVER keep duplicate faces — strictly keep the largest distinct
        // straight subset (preferring open-ended interior {2,3,4,5})!
        return _bestSeguidaSubset(dice);

      case BozoCategory.general:
      case BozoCategory.quadrada:
        final bestEntry = counts.entries.reduce(
          (a, b) => (a.value > b.value || (a.value == b.value && a.key > b.key))
              ? a
              : b,
        );
        return dice
            .where((d) => d.activeFace == bestEntry.key)
            .map((d) => d.id)
            .toSet();

      case BozoCategory.fu:
        // 4 of a kind -> keep 3 of the quad + 1 different die (1/6 chance on 5th die)
        final quad = counts.entries.where((e) => e.value == 4).toList();
        if (quad.isNotEmpty) {
          final quadIds = dice
              .where((d) => d.activeFace == quad.first.key)
              .take(3)
              .map((d) => d.id)
              .toSet();
          final other = dice.firstWhere((d) => d.activeFace != quad.first.key);
          return {...quadIds, other.id};
        }
        // 3 of a kind -> keep the 3
        final triple = counts.entries.where((e) => e.value == 3).toList();
        if (triple.isNotEmpty) {
          return dice
              .where((d) => d.activeFace == triple.first.key)
              .map((d) => d.id)
              .toSet();
        }
        // 2 pairs -> keep all 4
        final pairs = counts.entries.where((e) => e.value == 2).toList();
        if (pairs.length == 2) {
          final pairFaces = {pairs[0].key, pairs[1].key};
          return dice
              .where((d) => pairFaces.contains(d.activeFace))
              .map((d) => d.id)
              .toSet();
        }
        // 1 pair -> keep the pair
        if (pairs.length == 1) {
          return dice
              .where((d) => d.activeFace == pairs.first.key)
              .map((d) => d.id)
              .toSet();
        }
        return {};

      default:
        return {};
    }
  }

  /// Selects the optimal subset of **distinct** die IDs working toward a
  /// Seguida (`1-2-3-4-5` or `2-3-4-5-6`). Prefers open-ended `{2, 3, 4, 5}`
  /// (which hits on BOTH 1 and 6), and strictly picks at most ONE die per face.
  Set<int> _bestSeguidaSubset(List<DieState> dice) {
    final uniqueFaces = dice.map((d) => d.activeFace).toSet();

    // Best 4-die draw: open-ended 2-3-4-5 (33.3% chance per roll!)
    const core = {2, 3, 4, 5};
    if (uniqueFaces.containsAll(core)) {
      return _firstIdsForFaces(dice, core);
    }

    const lowStraight = {1, 2, 3, 4, 5};
    const highStraight = {2, 3, 4, 5, 6};

    final lowOverlap = uniqueFaces.intersection(lowStraight);
    final highOverlap = uniqueFaces.intersection(highStraight);

    // Choose whichever straight has more distinct faces; on ties, prefer the one
    // with more interior {2,3,4,5} dice (keeps both ends open longer!).
    if (highOverlap.length > lowOverlap.length) {
      return _firstIdsForFaces(dice, highOverlap);
    }
    if (lowOverlap.length > highOverlap.length) {
      return _firstIdsForFaces(dice, lowOverlap);
    }

    final highInterior = highOverlap.intersection(core).length;
    final lowInterior = lowOverlap.intersection(core).length;
    return _firstIdsForFaces(
      dice,
      highInterior >= lowInterior ? highOverlap : lowOverlap,
    );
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

  /// Returns the best pair face ONLY if its numeric slot or a duplicate-based
  /// special (`Quadrada`, `General`, `Fu`) is still open. Otherwise returns null!
  int? _bestOpenPairFace(
    List<MapEntry<int, int>> sortedPairsDesc,
    List<BozoCategory> open,
  ) {
    // 1. Prefer open 2nd-column pair (6, 5, 4)
    for (final p in sortedPairsDesc) {
      if (p.key >= 4 && open.contains(_numericCategoryForFace(p.key))) {
        return p.key;
      }
    }
    // 2. Next prefer any open numeric pair
    for (final p in sortedPairsDesc) {
      if (open.contains(_numericCategoryForFace(p.key))) {
        return p.key;
      }
    }
    // 3. Only fall back to chasing Quadrada/General/Fu if one of them is actually open!
    final canChaseDuplicateSpecial = open.contains(BozoCategory.quadrada) ||
        open.contains(BozoCategory.general) ||
        open.contains(BozoCategory.fu);
    if (canChaseDuplicateSpecial && sortedPairsDesc.isNotEmpty) {
      return sortedPairsDesc.first.key;
    }
    return null;
  }

  int? _bestOpenHighSingleDie(List<DieState> dice, List<BozoCategory> open) {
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
    required this.turnsPlayed,
    required this.remainingTurns,
    required this.midColOpenCount,
    required this.opponentScoredGeneral,
    required this.opponentScratchedGeneral,
    required this.needsGeneralToCatchUp,
  });

  factory _TableContext.from({
    required PlayerState bot,
    required List<PlayerState> opponents,
  }) {
    final open = bot.openCategories;
    final turnsPlayed = bot.scores.length;
    final midColOpenCount = open
        .where((c) =>
            c == BozoCategory.quadra ||
            c == BozoCategory.quina ||
            c == BozoCategory.sena)
        .length;

    final double botProjectedWithoutGen =
        bot.totalScore + _realisticRemainingWithoutGeneral(bot);
    final int botMaxWithoutGen =
        bot.totalScore + _maxRemainingWithoutGeneral(bot);

    bool oppScoredGen = false;
    bool oppAllScratchedGen = opponents.isNotEmpty;
    int bestOppCurrentScore = 0;
    double bestOppProjectedWithoutGen = 0.0;

    for (final opp in opponents) {
      if (opp.totalScore > bestOppCurrentScore) {
        bestOppCurrentScore = opp.totalScore;
      }
      final oppProjected =
          opp.totalScore + _realisticRemainingWithoutGeneral(opp);
      if (oppProjected > bestOppProjectedWithoutGen) {
        bestOppProjectedWithoutGen = oppProjected;
      }
      final gen = opp.scores[BozoCategory.general];
      if (gen != null && !gen.scratched && gen.points > 0) {
        oppScoredGen = true;
      }
      if (gen == null || !gen.scratched) {
        oppAllScratchedGen = false;
      }
    }

    // Only treat General as essential when:
    // 1. Mathematically unreachable without General (max without Gen < opp current score), OR
    // 2. Late in the game (<= 3 turns left) and even with realistic remaining
    //    scores on both sides, Bot is projected to lose by >= 18 points!
    final bool mathematicallyNeedsGen =
        opponents.isNotEmpty && botMaxWithoutGen < bestOppCurrentScore;
    final bool projectedFarBehindLate = opponents.isNotEmpty &&
        open.length <= 3 &&
        (botProjectedWithoutGen + 18.0) < bestOppProjectedWithoutGen;

    return _TableContext(
      turnsPlayed: turnsPlayed,
      remainingTurns: open.length,
      midColOpenCount: midColOpenCount,
      opponentScoredGeneral: oppScoredGen,
      opponentScratchedGeneral: oppAllScratchedGen,
      needsGeneralToCatchUp: mathematicallyNeedsGen || projectedFarBehindLate,
    );
  }

  static double _realisticRemainingWithoutGeneral(PlayerState player) {
    double sum = 0;
    for (final cat in player.openCategories) {
      switch (cat) {
        case BozoCategory.as_:
          sum += 2.5;
        case BozoCategory.duque:
          sum += 5.0;
        case BozoCategory.terno:
          sum += 8.0;
        case BozoCategory.quadra:
          sum += 12.0;
        case BozoCategory.quina:
          sum += 15.0;
        case BozoCategory.sena:
          sum += 18.0;
        case BozoCategory.fu:
          sum += 9.0;
        case BozoCategory.seguida:
          sum += 16.0;
        case BozoCategory.quadrada:
          sum += 22.0;
        case BozoCategory.general:
          break;
      }
    }
    return sum;
  }

  static int _maxRemainingWithoutGeneral(PlayerState player) {
    int sum = 0;
    for (final cat in player.openCategories) {
      switch (cat) {
        case BozoCategory.as_:
          sum += 5;
        case BozoCategory.duque:
          sum += 10;
        case BozoCategory.terno:
          sum += 15;
        case BozoCategory.quadra:
          sum += 20;
        case BozoCategory.quina:
          sum += 25;
        case BozoCategory.sena:
          sum += 30;
        case BozoCategory.fu:
          sum += 15;
        case BozoCategory.seguida:
          sum += 25;
        case BozoCategory.quadrada:
          sum += 35;
        case BozoCategory.general:
          break;
      }
    }
    return sum;
  }

  final int turnsPlayed;
  final int remainingTurns;
  final int midColOpenCount;
  final bool opponentScoredGeneral;
  final bool opponentScratchedGeneral;
  final bool needsGeneralToCatchUp;
}
