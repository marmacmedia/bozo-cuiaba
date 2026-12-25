import 'dart:math';
import 'dart:typed_data';

import '../models/bozo_models.dart';
import 'bozo_dp_table.dart';
import 'bozo_rules.dart';

/// Decision returned by the Bozó Bot ("Xômano") after inspecting the table and opponents.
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

/// High-skill strategic AI opponent ("Xômano") powered by:
/// - **Exact 1,024-state Dynamic Programming** ([bozoExactDpTable]) over every
///   possible subset of remaining open categories in Cuiabá short-scoring Bozó;
/// - **Exact 2-roll Expectimax** over all 252 canonical 5-dice hands and 462
///   canonical keep-multisets (~0.5 ms per decision, 0 ms startup);
/// - **Authentic Cuiabá head-to-head adjustments**:
///   1. Protects 2nd-column slots (`Quadra`, `Quina`, `Sena`) for 3+ dice rather
///      than burning 2 dice when 1st-column escape slots are open.
///   2. Prioritizes open 2nd-column pairs (`4-4`, `5-5`, `6-6`) over gutshot
///      Seguida draws, eliminating wasteful repeated Seguida chases.
///   3. Evaluates exact 6-outcome fallback EV on Roll 2 Seguida draws (e.g.,
///      keeping `1-2-3-5` over `2-3-5-6` when `Às` is open so misses avoid
///      scratching `Às`).
///   4. In the first 4 rounds, prioritizes locking 4+ dice in the 2nd column
///      (`16`/`20`/`24`) over burning `Quadrada` (`30`).
///   5. Opponent-aware General cutting ("torar o General") using exact
///      projected remaining scores.
/// - **100% Fair RNG:** Xômano never rolls or biases dice; [BozoController]
///   rolls all dice for both human players and Xômano using the exact same
///   [Random] instance.
class BozoBot {
  BozoBot({Random? random}) : _random = random ?? Random();

  final Random _random;

  static final _DiceTransitionTable _table = _DiceTransitionTable.build();

  /// Occasionally calls "Embaixo" during a shake (~15%) for authentic Cuiabá
  /// table flavor. Since `7 - U(1..6)` has the exact same uniform distribution,
  /// this gives zero unfair advantage.
  bool shouldCallEmbaixo({required int rollNumber}) {
    return _random.nextDouble() < (rollNumber == 1 ? 0.16 : 0.12);
  }

  /// Evaluates current dice, Xômano's open cells, active house rules, and
  /// opponent scorecards to choose the mathematically optimal stop-or-keep decision.
  BotDecision decide({
    required PlayerState bot,
    required List<DieState> dice,
    required int rollNumber,
    List<PlayerState> opponents = const [],
    bool strictQuadradaExactlyFour = false,
    bool deBocaOnAnyFullCupRoll = false,
    bool winByThreeGenerals = false,
    bool? isCurrentRollDeBoca,
  }) {
    final faces = dice.map((d) => d.activeFace).toList();
    final open = bot.openCategories;
    assert(open.isNotEmpty);

    final bool currentIsDeBoca = isCurrentRollDeBoca ?? (rollNumber == 1);
    final bool generalOpen = open.contains(BozoCategory.general);

    final openMask = _openBitmask(open);
    final tableCtx = _TableContext.from(
      bot: bot,
      openMask: openMask,
      opponents: opponents,
      deBocaOnAnyFullCupRoll: deBocaOnAnyFullCupRoll,
      winByThreeGenerals: winByThreeGenerals,
    );

    // 1. General de boca wins the match immediately ONLY when General is open!
    if (generalOpen && currentIsDeBoca && BozoRules.isGeneral(faces)) {
      return const BotDecision(
        shouldStopAndScore: true,
        categoryToScore: BozoCategory.general,
      );
    }

    // 1b. Completing 3 Generals (1 in General + 2 in Às..Sena) wins immediately!
    if (winByThreeGenerals && BozoRules.isGeneral(faces)) {
      for (final cat in open) {
        final pts = BozoRules.calculateScore(
          cat,
          faces,
          rollNumber: rollNumber,
          isDeBoca: currentIsDeBoca,
          strictQuadradaExactlyFour: strictQuadradaExactlyFour,
        );
        if (tableCtx.completesThreeGenerals(cat, pts)) {
          return BotDecision(
            shouldStopAndScore: true,
            categoryToScore: cat,
          );
        }
      }
    }

    // 2. General made on any roll and General is open -> take 40 pts immediately
    //    (unless only General de boca instant win could save a lost match, in
    //     which case Roll 1/2 should throw all 5 back for General de boca!).
    if (generalOpen &&
        BozoRules.isGeneral(faces) &&
        !(tableCtx.onlyDeBocaCanWinNow &&
            rollNumber < BozoRules.maxRollsPerTurn &&
            tableCtx.botCurrentScore + BozoRules.generalPoints <=
                tableCtx.bestOppCurrentScore)) {
      return const BotDecision(
        shouldStopAndScore: true,
        categoryToScore: BozoCategory.general,
      );
    }

    // 3. Final roll (3rd): must score or strategically sacrifice/cut
    if (rollNumber >= BozoRules.maxRollsPerTurn) {
      return BotDecision(
        shouldStopAndScore: true,
        categoryToScore: _bestCategoryAndValue(
          open,
          openMask,
          faces,
          rollNumber: rollNumber,
          isDeBoca: currentIsDeBoca,
          strictQuadradaExactlyFour: strictQuadradaExactlyFour,
          ctx: tableCtx,
        ).category,
      );
    }

    // 4. Precompute exact terminal values V3[h] for all 252 canonical hands
    final v3Normal = Float64List(_table.handCount);
    final Float64List? v3DeBoca =
        tableCtx.canChaseDeBoca ? Float64List(_table.handCount) : null;

    for (var h = 0; h < _table.handCount; h++) {
      final hand = _table.hands[h];
      v3Normal[h] = _bestCategoryAndValue(
        open,
        openMask,
        hand,
        rollNumber: 3,
        isDeBoca: false,
        strictQuadradaExactlyFour: strictQuadradaExactlyFour,
        ctx: tableCtx,
      ).value;

      if (v3DeBoca != null) {
        v3DeBoca[h] = _bestCategoryAndValue(
          open,
          openMask,
          hand,
          rollNumber: 3,
          isDeBoca: true,
          strictQuadradaExactlyFour: strictQuadradaExactlyFour,
          ctx: tableCtx,
        ).value;
      }
    }

    // Immediate stop value (preserving "de boca" bonuses on current roll!)
    final stopChoice = _bestCategoryAndValue(
      open,
      openMask,
      faces,
      rollNumber: rollNumber,
      isDeBoca: currentIsDeBoca,
      strictQuadradaExactlyFour: strictQuadradaExactlyFour,
      ctx: tableCtx,
    );

    final sortedCurrent = List<int>.from(faces)..sort();
    final currentHandId = _table.handIndexForSorted(sortedCurrent);
    final candidateKeeps = _table.subKeepsOfHand[currentHandId];

    // Never use the 5-dice full-cup de boca rule during the first 7 rounds!
    final bool forbidFullCupReThrow =
        deBocaOnAnyFullCupRoll && tableCtx.turnsPlayed < 7;

    // Exact expected value of next roll stage
    final Float64List nextNormalValues;
    final Float64List? nextDeBocaValues;
    if (rollNumber == 2) {
      nextNormalValues = v3Normal;
      nextDeBocaValues = v3DeBoca;
    } else {
      // Roll 1 (2 rolls remaining) -> solve exact V2[h] across all 252 hands
      final keepEvRoll2 = Float64List(_table.keepCount);
      for (var k = 0; k < _table.keepCount; k++) {
        if (k == 0 && forbidFullCupReThrow) {
          keepEvRoll2[k] = -1e9;
          continue;
        }
        keepEvRoll2[k] = _expectedValueForKeep(k, v3Normal, v3DeBoca);
      }

      final v2Normal = Float64List(_table.handCount);
      final Float64List? v2DeBoca =
          v3DeBoca != null ? Float64List(_table.handCount) : null;

      for (var h = 0; h < _table.handCount; h++) {
        double bestReroll = -1e9;
        for (final k in _table.subKeepsOfHand[h]) {
          final ev = keepEvRoll2[k];
          if (ev > bestReroll) bestReroll = ev;
        }
        v2Normal[h] = v3Normal[h] > bestReroll ? v3Normal[h] : bestReroll;
        if (v2DeBoca != null) {
          final dbStop = v3DeBoca![h];
          v2DeBoca[h] = dbStop > bestReroll ? dbStop : bestReroll;
        }
      }
      nextNormalValues = v2Normal;
      nextDeBocaValues = v2DeBoca;
    }

    // Choose the keep-subset with highest exact expected final score
    int bestKeepId = -1;
    double bestRerollEv = -1e9;
    int bestPreservedKeptCount = -1;

    for (final k in candidateKeeps) {
      final keepLen = _table.keepMultisets[k].length;
      if (keepLen == 5) continue;
      if (keepLen == 0 && forbidFullCupReThrow) continue;

      final ev = _expectedValueForKeep(k, nextNormalValues, nextDeBocaValues);
      final preservedKept =
          _countPreservedKeptDice(dice, _table.keepMultisets[k]);

      // On virtual ties (within 0.02 pts), prefer keeping dice that were
      // already locked on the table so Xômano never swaps dice erratically.
      final bool isBetter = ev > bestRerollEv + 0.02 ||
          ((ev - bestRerollEv).abs() <= 0.02 &&
              (preservedKept > bestPreservedKeptCount ||
                  (preservedKept == bestPreservedKeptCount &&
                      ev > bestRerollEv)));

      if (isBetter) {
        bestRerollEv = ev;
        bestKeepId = k;
        bestPreservedKeptCount = preservedKept;
      }
    }

    if (bestKeepId == -1 || stopChoice.value >= bestRerollEv - 1e-6) {
      return BotDecision(
        shouldStopAndScore: true,
        categoryToScore: stopChoice.category,
      );
    }

    final keepIds =
        _mapKeepMultisetToDieIds(dice, _table.keepMultisets[bestKeepId]);
    return BotDecision(
      shouldStopAndScore: false,
      dieIdsToKeep: keepIds,
    );
  }

  static int _openBitmask(List<BozoCategory> open) {
    int mask = 0;
    for (final cat in open) {
      mask |= (1 << cat.index);
    }
    return mask;
  }

  double _expectedValueForKeep(
    int keepId,
    Float64List normalValues,
    Float64List? deBocaValues,
  ) {
    // keepId == 0 is the empty multiset [] (all 5 dice returned to cup -> de boca!)
    if (keepId == 0 && deBocaValues != null) {
      return _expectedValue(0, deBocaValues);
    }
    return _expectedValue(keepId, normalValues);
  }

  double _expectedValue(int keepId, Float64List handValues) {
    final handIds = _table.outcomeHandIds[keepId];
    final probs = _table.outcomeProbs[keepId];
    double sum = 0.0;
    for (var i = 0; i < handIds.length; i++) {
      sum += probs[i] * handValues[handIds[i]];
    }
    return sum;
  }

  int _countPreservedKeptDice(List<DieState> dice, List<int> targetFaces) {
    final remaining = <int, int>{};
    for (final f in targetFaces) {
      remaining[f] = (remaining[f] ?? 0) + 1;
    }
    int preserved = 0;
    for (final d in dice) {
      if (d.kept) {
        final left = remaining[d.activeFace] ?? 0;
        if (left > 0) {
          remaining[d.activeFace] = left - 1;
          preserved++;
        }
      }
    }
    return preserved;
  }

  /// Maps a canonical sorted face multiset (e.g. `[1, 2, 3, 5]`) to concrete
  /// die IDs on the table, preferring dice already marked `kept`.
  Set<int> _mapKeepMultisetToDieIds(
    List<DieState> dice,
    List<int> targetFaces,
  ) {
    final needed = <int, int>{};
    for (final f in targetFaces) {
      needed[f] = (needed[f] ?? 0) + 1;
    }
    final chosen = <int>{};

    // Pass 1: preserve already-kept dice matching needed faces first
    for (final d in dice) {
      if (!d.kept) continue;
      final left = needed[d.activeFace] ?? 0;
      if (left > 0) {
        needed[d.activeFace] = left - 1;
        chosen.add(d.id);
      }
    }
    // Pass 2: fill remaining needed faces from unkept dice
    for (final d in dice) {
      if (chosen.contains(d.id)) continue;
      final left = needed[d.activeFace] ?? 0;
      if (left > 0) {
        needed[d.activeFace] = left - 1;
        chosen.add(d.id);
      }
    }
    return chosen;
  }

  /// Evaluates every open category using exact expected total remaining points:
  /// `pts(cat) + bozoExactDpTable[openMask ^ (1 << cat)] + cuiabaAdjustment`.
  ({BozoCategory category, double value}) _bestCategoryAndValue(
    List<BozoCategory> open,
    int openMask,
    List<int> faces, {
    required int rollNumber,
    required bool isDeBoca,
    required bool strictQuadradaExactlyFour,
    required _TableContext ctx,
  }) {
    BozoCategory bestCat = open.first;
    double bestVal = -1e9;

    for (final cat in open) {
      final pts = BozoRules.calculateScore(
        cat,
        faces,
        rollNumber: rollNumber,
        isDeBoca: isDeBoca,
        strictQuadradaExactlyFour: strictQuadradaExactlyFour,
      );
      final remainingMask = openMask ^ (1 << cat.index);
      double val = pts + bozoExactDpTable[remainingMask];

      if (ctx.completesThreeGenerals(cat, pts)) {
        val = ctx.onlyDeBocaCanWinNow ? 1200.0 + pts : val + 250.0;
      } else if (ctx.onlyDeBocaCanWinNow) {
        // Desperate late-game comeback mode (rounds 8-10 when de boca is required to win)
        if (cat == BozoCategory.general &&
            isDeBoca &&
            BozoRules.isGeneral(faces)) {
          val = 1000.0; // Instant victory via General de boca!
        } else if (ctx.remainingTurns == 1) {
          final finalScore = ctx.botCurrentScore + pts;
          if (finalScore > ctx.bestOppCurrentScore) {
            val = 1000.0 + pts;
          } else if (finalScore == ctx.bestOppCurrentScore) {
            val = 200.0 + pts;
          } else {
            val = pts * 0.01;
          }
        } else if (isDeBoca && pts > 0 && cat.isSpecial) {
          val += 25.0;
        }
      } else {
        if (ctx.canChaseDeBoca &&
            cat == BozoCategory.general &&
            isDeBoca &&
            BozoRules.isGeneral(faces)) {
          val += 80.0;
        }

        // --- Authentic Cuiabá head-to-head tactical adjustments ---
        if (cat.isNumeric && cat.faceValue! >= 4) {
          final count = pts ~/ cat.faceValue!;
          if (count >= 4 && ctx.turnsPlayed < 4) {
            // Rounds 1-4: prioritize locking 4+ dice in 2nd column (16/20/24+)
            // over burning Quadrada (30), saving Quadrada for lower dice later.
            val += 2.8;
          } else if (count <= 2 && ctx.remainingTurns >= 4) {
            // Early/mid game: avoid burning a 2nd-column cell with only 1-2 dice
            // when 1st-column escape slots are still open.
            val -= 0.6;
          }
        } else if (cat == BozoCategory.general && pts == 0) {
          // Opponent-aware General cutting ("torar o General"):
          if (ctx.opponentScoredGeneral || ctx.needsGeneralToCatchUp) {
            // Opponent has General (40) or Xômano truly needs General to catch up
            val -= 4.5;
          } else if (ctx.opponentScratchedGeneral) {
            // Opponent already cut General -> cutting ours is cheap vs 10 Quina / 12 Sena
            val += 3.6;
          } else {
            // Neither has General -> slight Cuiabá preference to cut General over
            // burning 10 Quina or 12 Sena once 1st-column escapes are spent
            val += 2.8;
          }
        }
      }

      if (val > bestVal) {
        bestVal = val;
        bestCat = cat;
      }
    }

    return (category: bestCat, value: bestVal);
  }
}

/// Precomputed exact transition graph over all 252 canonical 5-dice hands and
/// all 462 canonical keep-multisets (size 0..5). Built once lazily in ~2 ms.
class _DiceTransitionTable {
  _DiceTransitionTable._({
    required this.hands,
    required this.handIndexByKey,
    required this.keepMultisets,
    required this.subKeepsOfHand,
    required this.outcomeHandIds,
    required this.outcomeProbs,
  });

  final List<List<int>> hands;
  final Map<int, int> handIndexByKey;
  final List<List<int>> keepMultisets;
  final List<List<int>> subKeepsOfHand;
  final List<Int32List> outcomeHandIds;
  final List<Float64List> outcomeProbs;

  int get handCount => hands.length;
  int get keepCount => keepMultisets.length;

  int handIndexForSorted(List<int> sorted5) => handIndexByKey[_pack(sorted5)]!;

  static int _pack(List<int> sorted) {
    int key = 0;
    for (final v in sorted) {
      key = key * 7 + v;
    }
    return key;
  }

  factory _DiceTransitionTable.build() {
    // 1. Enumerate all sorted multisets of size 0..5 with values 1..6
    final bySize = List.generate(6, (_) => <List<int>>[]);
    void gen(int size, int startFace, List<int> cur) {
      if (cur.length == size) {
        bySize[size].add(List<int>.unmodifiable(cur));
        return;
      }
      for (var f = startFace; f <= 6; f++) {
        cur.add(f);
        gen(size, f, cur);
        cur.removeLast();
      }
    }

    for (var s = 0; s <= 5; s++) {
      gen(s, 1, []);
    }

    final hands = bySize[5]; // 252 canonical 5-dice hands
    final handIndexByKey = <int, int>{};
    for (var i = 0; i < hands.length; i++) {
      handIndexByKey[_pack(hands[i])] = i;
    }

    final keepMultisets = <List<int>>[];
    final keepIndexByKey = <int, int>{};
    for (var s = 0; s <= 5; s++) {
      for (final m in bySize[s]) {
        keepIndexByKey[_pack(m)] = keepMultisets.length;
        keepMultisets.add(m);
      }
    } // 462 canonical keep-multisets

    // 2. Compute exact roll probability distribution for r = 0..5 rolled dice
    final rollDist = List.generate(6, (_) => <List<int>, double>{});
    for (var r = 0; r <= 5; r++) {
      final counts = <int, int>{};
      final reps = <int, List<int>>{};
      int total = 1;
      for (var i = 0; i < r; i++) {
        total *= 6;
      }
      void enumerateOrdered(int depth, List<int> cur) {
        if (depth == r) {
          final sorted = List<int>.from(cur)..sort();
          final k = _pack(sorted);
          counts[k] = (counts[k] ?? 0) + 1;
          reps.putIfAbsent(k, () => sorted);
          return;
        }
        for (var f = 1; f <= 6; f++) {
          cur.add(f);
          enumerateOrdered(depth + 1, cur);
          cur.removeLast();
        }
      }

      enumerateOrdered(0, []);
      for (final entry in counts.entries) {
        rollDist[r][reps[entry.key]!] = entry.value / total;
      }
    }

    // 3. Build exact outcome distributions for each of the 462 keep-multisets
    final outcomeHandIds = List<Int32List>.filled(
      keepMultisets.length,
      Int32List(0),
    );
    final outcomeProbs = List<Float64List>.filled(
      keepMultisets.length,
      Float64List(0),
    );

    for (var k = 0; k < keepMultisets.length; k++) {
      final kept = keepMultisets[k];
      final r = 5 - kept.length;
      final dist = rollDist[r];
      final merged = <int, double>{};
      for (final entry in dist.entries) {
        final combined = <int>[...kept, ...entry.key]..sort();
        final h = handIndexByKey[_pack(combined)]!;
        merged[h] = (merged[h] ?? 0.0) + entry.value;
      }
      final ids = Int32List(merged.length);
      final probs = Float64List(merged.length);
      var idx = 0;
      for (final entry in merged.entries) {
        ids[idx] = entry.key;
        probs[idx] = entry.value;
        idx++;
      }
      outcomeHandIds[k] = ids;
      outcomeProbs[k] = probs;
    }

    // 4. For each of the 252 hands, list all distinct sub-multiset keep indices
    final subKeepsOfHand = List.generate(hands.length, (h) {
      final hand = hands[h];
      final seen = <int>{};
      final result = <int>[];
      for (var mask = 0; mask < 32; mask++) {
        final sub = <int>[];
        for (var i = 0; i < 5; i++) {
          if ((mask & (1 << i)) != 0) sub.add(hand[i]);
        }
        final k = keepIndexByKey[_pack(sub)]!;
        if (seen.add(k)) {
          result.add(k);
        }
      }
      return result;
    });

    return _DiceTransitionTable._(
      hands: hands,
      handIndexByKey: handIndexByKey,
      keepMultisets: keepMultisets,
      subKeepsOfHand: subKeepsOfHand,
      outcomeHandIds: outcomeHandIds,
      outcomeProbs: outcomeProbs,
    );
  }
}

class _TableContext {
  const _TableContext({
    required this.turnsPlayed,
    required this.remainingTurns,
    required this.opponentScoredGeneral,
    required this.opponentScratchedGeneral,
    required this.needsGeneralToCatchUp,
    required this.canChaseDeBoca,
    required this.onlyDeBocaCanWinNow,
    required this.botCurrentScore,
    required this.bestOppCurrentScore,
    required this.winByThreeGenerals,
    required this.botHasGeneralCell,
    required this.botNumericGenerals,
  });

  factory _TableContext.from({
    required PlayerState bot,
    required int openMask,
    required List<PlayerState> opponents,
    required bool deBocaOnAnyFullCupRoll,
    required bool winByThreeGenerals,
  }) {
    final open = bot.openCategories;
    final turnsPlayed = bot.scores.length;
    final genBit = 1 << BozoCategory.general.index;
    final bool generalOpen = open.contains(BozoCategory.general);
    final bool hasOpenSpecial = open.any((c) => c.isSpecial);
    final bool botHasGeneralCell = BozoRules.isGeneralScoreInCategory(
      BozoCategory.general,
      bot.scores[BozoCategory.general],
    );
    final int botNumericGenerals = BozoRules.countNumericGenerals(bot);

    final double botProjected = bot.totalScore + bozoExactDpTable[openMask];
    final double botProjectedWithoutGen =
        bot.totalScore + bozoExactDpTable[openMask & ~genBit];
    final int botMaxWithoutGen = bot.totalScore +
        _maxRemaining(bot, includeGeneral: false, includeDeBocaBonus: true);
    final int botMaxNormal = bot.totalScore +
        _maxRemaining(bot, includeGeneral: true, includeDeBocaBonus: false);
    final int botMaxWithDeBoca = bot.totalScore +
        _maxRemaining(bot, includeGeneral: true, includeDeBocaBonus: true);

    bool oppScoredGen = false;
    bool oppAllScratchedGen = opponents.isNotEmpty;
    bool allOppComplete = opponents.isNotEmpty;
    int bestOppCurrentScore = 0;
    double bestOppProjected = 0.0;
    double bestOppProjectedWithoutGen = 0.0;

    for (final opp in opponents) {
      if (opp.totalScore > bestOppCurrentScore) {
        bestOppCurrentScore = opp.totalScore;
      }
      if (!opp.isComplete) {
        allOppComplete = false;
      }
      final oppMask = BozoBot._openBitmask(opp.openCategories);
      final oppProjAll = opp.totalScore + bozoExactDpTable[oppMask];
      if (oppProjAll > bestOppProjected) {
        bestOppProjected = oppProjAll;
      }
      final oppProjNoGen = opp.totalScore + bozoExactDpTable[oppMask & ~genBit];
      if (oppProjNoGen > bestOppProjectedWithoutGen) {
        bestOppProjectedWithoutGen = oppProjNoGen;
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
    // 2. Late in the game (<= 3 turns left) and even with exact expected remaining
    //    scores on both sides, Xômano is projected to lose by >= 18 points!
    final bool mathematicallyNeedsGen =
        opponents.isNotEmpty && botMaxWithoutGen < bestOppCurrentScore;
    final bool projectedFarBehindLate = opponents.isNotEmpty &&
        open.length <= 3 &&
        (botProjectedWithoutGen + 18.0) < bestOppProjectedWithoutGen;

    // Optional rule: "de boca" on any full-cup roll.
    // STRICTLY disabled in the first 7 rounds (turnsPlayed < 7).
    // In rounds 8..10, only activated when winning depends on a de boca score
    // (+5 bonus on Fu/Seguida/Quadrada or open General de boca instant victory).
    bool canChaseDeBoca = false;
    bool onlyDeBocaCanWinNow = false;

    if (deBocaOnAnyFullCupRoll &&
        turnsPlayed >= 7 &&
        hasOpenSpecial &&
        opponents.isNotEmpty) {
      final bool deBocaCanSave =
          botMaxWithDeBoca >= bestOppCurrentScore || generalOpen;
      final bool normalCannotBeatOppCurrent =
          botMaxNormal <= bestOppCurrentScore;

      if (normalCannotBeatOppCurrent && deBocaCanSave) {
        canChaseDeBoca = true;
        onlyDeBocaCanWinNow = true;
      } else if (!(open.length == 1 && allOppComplete)) {
        // Opponent still has turns left, or multiple rounds left (rounds 8-10):
        // chase de boca only when trailing clearly on projected final score.
        final double deficitThreshold = open.length == 1 ? 4.0 : 8.0;
        if ((botProjected + deficitThreshold) < bestOppProjected) {
          canChaseDeBoca = true;
        }
      }
    }

    return _TableContext(
      turnsPlayed: turnsPlayed,
      remainingTurns: open.length,
      opponentScoredGeneral: oppScoredGen,
      opponentScratchedGeneral: oppAllScratchedGen,
      needsGeneralToCatchUp: mathematicallyNeedsGen || projectedFarBehindLate,
      canChaseDeBoca: canChaseDeBoca,
      onlyDeBocaCanWinNow: onlyDeBocaCanWinNow,
      botCurrentScore: bot.totalScore,
      bestOppCurrentScore: bestOppCurrentScore,
      winByThreeGenerals: winByThreeGenerals,
      botHasGeneralCell: botHasGeneralCell,
      botNumericGenerals: botNumericGenerals,
    );
  }

  /// True if scoring [pts] in [cat] immediately wins the match via 3 Generals.
  bool completesThreeGenerals(BozoCategory cat, int pts) {
    if (!winByThreeGenerals || pts <= 0) return false;
    if (cat == BozoCategory.general) {
      return pts == BozoRules.generalPoints && botNumericGenerals >= 2;
    }
    if (cat.isNumeric) {
      return botHasGeneralCell &&
          botNumericGenerals >= 1 &&
          pts == cat.faceValue! * 5;
    }
    return false;
  }

  static int _maxRemaining(
    PlayerState player, {
    required bool includeGeneral,
    required bool includeDeBocaBonus,
  }) {
    int sum = 0;
    final bonus = includeDeBocaBonus ? 5 : 0;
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
          sum += BozoRules.fuPoints + bonus;
        case BozoCategory.seguida:
          sum += BozoRules.seguidaPoints + bonus;
        case BozoCategory.quadrada:
          sum += BozoRules.quadradaPoints + bonus;
        case BozoCategory.general:
          if (includeGeneral) sum += BozoRules.generalPoints;
      }
    }
    return sum;
  }

  final int turnsPlayed;
  final int remainingTurns;
  final bool opponentScoredGeneral;
  final bool opponentScratchedGeneral;
  final bool needsGeneralToCatchUp;
  final bool canChaseDeBoca;
  final bool onlyDeBocaCanWinNow;
  final int botCurrentScore;
  final int bestOppCurrentScore;
  final bool winByThreeGenerals;
  final bool botHasGeneralCell;
  final int botNumericGenerals;
}
