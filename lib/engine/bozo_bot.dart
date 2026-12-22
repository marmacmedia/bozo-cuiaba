import 'dart:math';

import '../models/bozo_models.dart';
import 'bozo_rules.dart';

/// Decision returned by the Bozó Bot after inspecting the table.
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

/// Strategic AI opponent tailored for Cuiabá short-scoring Bozó.
class BozoBot {
  BozoBot({Random? random}) : _random = random ?? Random();

  final Random _random;

  /// Occasionally calls "Embaixo" authentically during a shake (about 18% of rolls)
  /// to give the human player the true Cuiabá table vibe.
  bool shouldCallEmbaixo({required int rollNumber}) {
    return _random.nextDouble() < (rollNumber == 1 ? 0.20 : 0.14);
  }

  /// Evaluates current dice and open categories to decide whether to score now
  /// or select optimal dice to keep for the next roll.
  BotDecision decide({
    required PlayerState bot,
    required List<DieState> dice,
    required int rollNumber,
  }) {
    final faces = dice.map((d) => d.activeFace).toList();
    final open = bot.openCategories;
    assert(open.isNotEmpty);

    // 1. General de boca wins immediately!
    if (BozoRules.isGeneralDeBoca(faces, rollNumber: rollNumber)) {
      return BotDecision(
        shouldStopAndScore: true,
        categoryToScore: open.contains(BozoCategory.general)
            ? BozoCategory.general
            : open.first,
      );
    }

    // 2. If General is made on any roll and General is open, take it!
    if (BozoRules.isGeneral(faces) && open.contains(BozoCategory.general)) {
      return const BotDecision(
        shouldStopAndScore: true,
        categoryToScore: BozoCategory.general,
      );
    }

    // 3. On roll 1, strong "de boca" specials are almost always worth taking right away
    if (rollNumber == 1) {
      if (BozoRules.isQuadrada(faces) && open.contains(BozoCategory.quadrada)) {
        return const BotDecision(
          shouldStopAndScore: true,
          categoryToScore: BozoCategory.quadrada,
        );
      }
      if (BozoRules.isSeguida(faces) && open.contains(BozoCategory.seguida)) {
        return const BotDecision(
          shouldStopAndScore: true,
          categoryToScore: BozoCategory.seguida,
        );
      }
      if (BozoRules.isFu(faces) && open.contains(BozoCategory.fu)) {
        return const BotDecision(
          shouldStopAndScore: true,
          categoryToScore: BozoCategory.fu,
        );
      }
    }

    // 4. On final roll (3rd), must pick the best category (or least painful sacrifice)
    if (rollNumber >= BozoRules.maxRollsPerTurn) {
      return BotDecision(
        shouldStopAndScore: true,
        categoryToScore: _chooseBestScoreOrSacrifice(bot, faces, rollNumber),
      );
    }

    // 5. Mid-turn (roll 1 or 2): check if we already have an excellent finished hand
    if (BozoRules.isQuadrada(faces) &&
        open.contains(BozoCategory.quadrada) &&
        !open.contains(BozoCategory.general)) {
      return const BotDecision(
        shouldStopAndScore: true,
        categoryToScore: BozoCategory.quadrada,
      );
    }
    if (BozoRules.isSeguida(faces) && open.contains(BozoCategory.seguida)) {
      return const BotDecision(
        shouldStopAndScore: true,
        categoryToScore: BozoCategory.seguida,
      );
    }
    if (BozoRules.isFu(faces) && open.contains(BozoCategory.fu)) {
      // If we have 3 sixes/fives + pair, still solid to take Fu when open
      return const BotDecision(
        shouldStopAndScore: true,
        categoryToScore: BozoCategory.fu,
      );
    }

    // Otherwise choose the best subset of dice to keep for the next roll
    final keepIds = _chooseDiceToKeep(bot, dice);
    // If bot wants to keep all 5 dice, just score immediately
    if (keepIds.length == 5) {
      return BotDecision(
        shouldStopAndScore: true,
        categoryToScore: _chooseBestScoreOrSacrifice(bot, faces, rollNumber),
      );
    }

    return BotDecision(
      shouldStopAndScore: false,
      dieIdsToKeep: keepIds,
    );
  }

  BozoCategory _chooseBestScoreOrSacrifice(
    PlayerState bot,
    List<int> faces,
    int rollNumber,
  ) {
    final open = bot.openCategories;
    BozoCategory? bestCat;
    double bestUtility = -9999;

    for (final cat in open) {
      final pts = BozoRules.calculateScore(cat, faces, rollNumber: rollNumber);
      double utility;
      if (pts > 0) {
        // Prefer high points, slight bonus for completing hard specials
        utility = pts.toDouble();
        if (cat == BozoCategory.general) utility += 12;
        if (cat == BozoCategory.quadrada) utility += 6;
        if (cat == BozoCategory.seguida) utility += 5;
        if (cat == BozoCategory.fu) utility += 3;
        // Slight penalty for wasting high numeric slot on just 1 die
        if (cat.isNumeric && (pts ~/ cat.faceValue!) == 1 && cat.faceValue! >= 5) {
          utility -= 4.5;
        }
      } else {
        // Sacrifice cost (negative utility): prefer sacrificing Às, Duque, General, Quadrada in that order
        utility = -_sacrificePenalty(cat);
      }

      if (utility > bestUtility) {
        bestUtility = utility;
        bestCat = cat;
      }
    }

    return bestCat ?? open.first;
  }

  double _sacrificePenalty(BozoCategory cat) {
    switch (cat) {
      case BozoCategory.as_:
        return 10; // Cheapest to scratch (max 5 pts)
      case BozoCategory.duque:
        return 14;
      case BozoCategory.fu:
        return 17; // Only 10 pts in short scoring
      case BozoCategory.terno:
        return 20;
      case BozoCategory.general:
        return 22; // Hardest to hit anyway
      case BozoCategory.quadra:
        return 25;
      case BozoCategory.seguida:
        return 27;
      case BozoCategory.quina:
        return 30;
      case BozoCategory.quadrada:
        return 32;
      case BozoCategory.sena:
        return 35; // Most reliable high-point numeric
    }
  }

  Set<int> _chooseDiceToKeep(PlayerState bot, List<DieState> dice) {
    final open = bot.openCategories;
    final faces = dice.map((d) => d.activeFace).toList();
    final counts = BozoRules.countFaces(faces);

    // Priority A: 4 of a kind -> keep all 4 to chase General (or improve Quadrada/numeric)
    for (final entry in counts.entries) {
      if (entry.value == 4) {
        return dice
            .where((d) => d.activeFace == entry.key)
            .map((d) => d.id)
            .toSet();
      }
    }

    // Priority B: 4 out of 5 toward a Seguida (when Seguida is open)
    if (open.contains(BozoCategory.seguida)) {
      final uniqueFaces = faces.toSet();
      for (final targetStraight in const [
        {1, 2, 3, 4, 5},
        {2, 3, 4, 5, 6},
      ]) {
        final overlap = uniqueFaces.intersection(targetStraight);
        if (overlap.length == 4) {
          final seen = <int>{};
          final ids = <int>{};
          for (final d in dice) {
            if (overlap.contains(d.activeFace) && !seen.contains(d.activeFace)) {
              seen.add(d.activeFace);
              ids.add(d.id);
            }
          }
          return ids;
        }
      }
    }

    // Priority C: 3 of a kind -> keep those 3 (chasing Quadrada, General, Fu, or numeric)
    final triples = counts.entries.where((e) => e.value == 3).toList();
    if (triples.isNotEmpty) {
      final face = triples.first.key;
      return dice.where((d) => d.activeFace == face).map((d) => d.id).toSet();
    }

    // Priority D: Two pairs -> if Fu is open, keep both pairs (4 dice) to roll 1 die for Fu
    final pairs = counts.entries.where((e) => e.value == 2).toList()
      ..sort((a, b) => b.key.compareTo(a.key));
    if (pairs.length == 2 && open.contains(BozoCategory.fu)) {
      final pairFaces = {pairs[0].key, pairs[1].key};
      return dice
          .where((d) => pairFaces.contains(d.activeFace))
          .map((d) => d.id)
          .toSet();
    }

    // Priority E: Best single pair (prefer open numeric slot or highest face)
    if (pairs.isNotEmpty) {
      int bestFace = pairs.first.key;
      for (final p in pairs) {
        final cat = _numericCategoryForFace(p.key);
        if (open.contains(cat)) {
          bestFace = p.key;
          break;
        }
      }
      return dice
          .where((d) => d.activeFace == bestFace)
          .map((d) => d.id)
          .toSet();
    }

    // Priority F: Keep highest open numeric die (5 or 6), otherwise reroll all
    for (final f in [6, 5, 4]) {
      if (counts.containsKey(f) && open.contains(_numericCategoryForFace(f))) {
        return {dice.firstWhere((d) => d.activeFace == f).id};
      }
    }

    return {};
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
