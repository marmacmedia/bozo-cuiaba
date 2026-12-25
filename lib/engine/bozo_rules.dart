import '../models/bozo_models.dart';

/// Pure scoring & validation rules for Bozó as played in Cuiabá with
/// "pontuação curta" (short scoring):
/// - Às..Sena: sum of matching dice (1..5 up to 6..30)
/// - Fu (3 of a kind + 2 of a kind): 10 pts (15 de boca)
/// - Seguida (1-2-3-4-5 or 2-3-4-5-6): 20 pts (25 de boca)
/// - Quadrada (4+ of a kind): 30 pts (35 de boca)
/// - General (5 of a kind): 40 pts; General de boca (1st roll) wins immediately!
class BozoRules {
  static const int maxRollsPerTurn = 3;

  static const int fuPoints = 10;
  static const int fuDeBocaPoints = 15;

  static const int seguidaPoints = 20;
  static const int seguidaDeBocaPoints = 25;

  static const int quadradaPoints = 30;
  static const int quadradaDeBocaPoints = 35;

  static const int generalPoints = 40;

  /// Opposite face on a standard six-sided die (used for "Embaixo").
  static int oppositeFace(int face) {
    assert(face >= 1 && face <= 6);
    return 7 - face;
  }

  /// Counts occurrences of each die value (1..6).
  static Map<int, int> countFaces(List<int> faces) {
    final counts = <int, int>{};
    for (final face in faces) {
      counts[face] = (counts[face] ?? 0) + 1;
    }
    return counts;
  }

  /// True if the 5 faces form a Full House (3 of one number + 2 of another).
  static bool isFu(List<int> faces) {
    if (faces.length != 5) return false;
    final counts = countFaces(faces).values.toList()..sort();
    return counts.length == 2 && counts[0] == 2 && counts[1] == 3;
  }

  /// True if the 5 faces form a Straight (1-2-3-4-5 or 2-3-4-5-6).
  static bool isSeguida(List<int> faces) {
    if (faces.length != 5) return false;
    final sorted = List<int>.from(faces)..sort();
    final low = sorted[0] == 1 &&
        sorted[1] == 2 &&
        sorted[2] == 3 &&
        sorted[3] == 4 &&
        sorted[4] == 5;
    final high = sorted[0] == 2 &&
        sorted[1] == 3 &&
        sorted[2] == 4 &&
        sorted[3] == 5 &&
        sorted[4] == 6;
    return low || high;
  }

  /// True if the roll qualifies as Quadrada.
  /// By default (`strictExactlyFour == false`), 4 or 5 identical faces qualify.
  /// When `strictExactlyFour == true`, ONLY exactly 4 identical faces qualify
  /// (5 identical faces do NOT count as Quadrada).
  static bool isQuadrada(List<int> faces, {bool strictExactlyFour = false}) {
    if (faces.length != 5) return false;
    final counts = countFaces(faces).values;
    return strictExactlyFour
        ? counts.any((c) => c == 4)
        : counts.any((c) => c >= 4);
  }

  /// True if all 5 dice show the exact same face (General).
  static bool isGeneral(List<int> faces) {
    if (faces.length != 5) return false;
    return countFaces(faces).values.any((c) => c == 5);
  }

  /// True if a roll qualifies as "de boca":
  /// - Classic rule (`deBocaOnAnyFullCupRoll == false`): 1st roll only.
  /// - Extended rule (`deBocaOnAnyFullCupRoll == true`): any roll (1st, 2nd, or 3rd)
  ///   where all 5 dice were shaken inside the cup (`allFiveFromCup == true`).
  static bool isDeBocaRoll({
    required int rollNumber,
    bool allFiveFromCup = false,
    bool deBocaOnAnyFullCupRoll = false,
  }) {
    if (rollNumber < 1) return false;
    if (deBocaOnAnyFullCupRoll) {
      return allFiveFromCup;
    }
    return rollNumber == 1;
  }

  /// True if the roll is a "General de boca" eligible for instant victory!
  /// IMPORTANT: Only counts for automatic victory when [generalOpen] is true
  /// (i.e. General has neither been scored nor scratched yet).
  static bool isGeneralDeBoca(
    List<int> faces, {
    required int rollNumber,
    bool? isDeBoca,
    bool generalOpen = true,
  }) {
    if (!generalOpen) return false;
    final bool deBoca = isDeBoca ?? (rollNumber == 1);
    return deBoca && isGeneral(faces);
  }

  /// True if [entry] represents a General (5 identical dice) recorded in
  /// [category]: 40 pts in [BozoCategory.general] or `5 * faceValue` in Às..Sena.
  static bool isGeneralScoreInCategory(
    BozoCategory category,
    ScoreEntry? entry,
  ) {
    if (entry == null || entry.scratched) return false;
    if (category == BozoCategory.general) {
      return entry.points == generalPoints;
    }
    if (category.isNumeric) {
      return entry.points == category.faceValue! * 5;
    }
    return false;
  }

  /// Counts how many numeric cells (Às..Sena) of [player] have a 5-of-a-kind General.
  static int countNumericGenerals(PlayerState player) {
    int count = 0;
    for (final cat in BozoCategory.values) {
      if (cat.isNumeric && isGeneralScoreInCategory(cat, player.scores[cat])) {
        count++;
      }
    }
    return count;
  }

  /// True when [player] has achieved automatic victory via 3 Generals in the
  /// same match: 1 General in [BozoCategory.general] AND at least 2 Generals
  /// in numeric cells (Às..Sena).
  static bool hasThreeGeneralsVictory(PlayerState player) {
    if (!isGeneralScoreInCategory(
      BozoCategory.general,
      player.scores[BozoCategory.general],
    )) {
      return false;
    }
    return countNumericGenerals(player) >= 2;
  }

  /// Computes the points earned for [category] given [faces] and [rollNumber].
  /// Returns 0 if the dice do not satisfy [category].
  static int calculateScore(
    BozoCategory category,
    List<int> faces, {
    required int rollNumber,
    bool? isDeBoca,
    bool strictQuadradaExactlyFour = false,
  }) {
    if (faces.length != 5) return 0;
    final bool deBoca = isDeBoca ?? (rollNumber == 1);

    switch (category) {
      case BozoCategory.as_:
      case BozoCategory.duque:
      case BozoCategory.terno:
      case BozoCategory.quadra:
      case BozoCategory.quina:
      case BozoCategory.sena:
        final target = category.faceValue!;
        return faces.where((f) => f == target).length * target;

      case BozoCategory.fu:
        if (!isFu(faces)) return 0;
        return deBoca ? fuDeBocaPoints : fuPoints;

      case BozoCategory.seguida:
        if (!isSeguida(faces)) return 0;
        return deBoca ? seguidaDeBocaPoints : seguidaPoints;

      case BozoCategory.quadrada:
        if (!isQuadrada(faces, strictExactlyFour: strictQuadradaExactlyFour)) {
          return 0;
        }
        return deBoca ? quadradaDeBocaPoints : quadradaPoints;

      case BozoCategory.general:
        if (!isGeneral(faces)) return 0;
        return generalPoints;
    }
  }

  /// Returns a map of potential scores for every open category of [player].
  static Map<BozoCategory, int> previewOpenScores(
    PlayerState player,
    List<int> faces, {
    required int rollNumber,
    bool? isDeBoca,
    bool strictQuadradaExactlyFour = false,
  }) {
    final result = <BozoCategory, int>{};
    for (final cat in player.openCategories) {
      result[cat] = calculateScore(
        cat,
        faces,
        rollNumber: rollNumber,
        isDeBoca: isDeBoca,
        strictQuadradaExactlyFour: strictQuadradaExactlyFour,
      );
    }
    return result;
  }

  /// Detects if a spoken Portuguese phrase contains a valid "Embaixo" call.
  /// When [strict] is true, ignores ambiguous single-word "baixo" detections.
  static bool matchesEmbaixoPhrase(String transcript, {bool strict = false}) {
    final normalized = transcript
        .toLowerCase()
        .replaceAll(RegExp(r'[áàâã]'), 'a')
        .replaceAll(RegExp(r'[éèê]'), 'e')
        .replaceAll(RegExp(r'[íìî]'), 'i')
        .replaceAll(RegExp(r'[óòôõ]'), 'o')
        .replaceAll(RegExp(r'[úùû]'), 'u')
        .replaceAll(RegExp(r'[^a-z\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (normalized.isEmpty) return false;

    const exactPatterns = [
      'embaixo',
      'em baixo',
      'por baixo',
      'la embaixo',
      'de baixo',
      'debaixo',
      'embaixo ai',
      'embaixa',
      'enbaixo',
    ];

    for (final p in exactPatterns) {
      if (normalized.contains(p)) return true;
    }

    if (!strict) {
      final words = normalized.split(' ');
      if (words.contains('baixo') || words.contains('baixa')) {
        return true;
      }
    }

    return false;
  }
}
