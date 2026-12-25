/// All 10 scoring categories in Cuiabá Bozó, mapped to their exact grid coordinates
/// from the user's hand-drawn scorecard:
///
/// Col 0 (left):   Às (0,0), Duque (0,1), Terno (0,2)
/// Col 1 (middle): Quadra (1,0), Quina (1,1), Sena (1,2)
/// Col 2 (right):  Fu (2,0), Seguida (2,1), Quadrada (2,2), General (2,3)
enum BozoCategory {
  as_(
    label: 'Às',
    shortHint: '1',
    column: 0,
    row: 0,
    faceValue: 1,
  ),
  duque(
    label: 'Duque',
    shortHint: '2',
    column: 0,
    row: 1,
    faceValue: 2,
  ),
  terno(
    label: 'Terno',
    shortHint: '3',
    column: 0,
    row: 2,
    faceValue: 3,
  ),
  quadra(
    label: 'Quadra',
    shortHint: '4',
    column: 1,
    row: 0,
    faceValue: 4,
  ),
  quina(
    label: 'Quina',
    shortHint: '5',
    column: 1,
    row: 1,
    faceValue: 5,
  ),
  sena(
    label: 'Sena',
    shortHint: '6',
    column: 1,
    row: 2,
    faceValue: 6,
  ),
  fu(
    label: 'Fu',
    shortHint: 'Fu',
    column: 2,
    row: 0,
  ),
  seguida(
    label: 'Seguida',
    shortHint: 'Seg',
    column: 2,
    row: 1,
  ),
  quadrada(
    label: 'Quadrada',
    shortHint: 'Qd',
    column: 2,
    row: 2,
  ),
  general(
    label: 'General',
    shortHint: 'Gen',
    column: 2,
    row: 3,
  );

  const BozoCategory({
    required this.label,
    required this.shortHint,
    required this.column,
    required this.row,
    this.faceValue,
  });

  final String label;
  final String shortHint;
  final int column;
  final int row;
  final int? faceValue;

  bool get isNumeric => faceValue != null;
  bool get isSpecial => faceValue == null;
}

enum GameMode {
  playerVsPlayer,
  playerVsBot,
  doubles,
}

/// How the player triggers "Embaixo" while shaking the cup.
enum EmbaixoInputMode {
  /// Microphone listens for "embaixo" while shaking + manual button also available.
  voiceAndButton,

  /// Voice disabled — only manual button triggers "Embaixo" (ideal for very noisy places).
  manualOnly,
}

enum TurnPhase {
  /// Waiting for player to shake the cup (start of turn, or ready for roll 2 / 3).
  readyToShake,

  /// Cup is actively shaking (sound loop playing, voice listening for "Embaixo").
  shaking,

  /// Cup was slammed upside-down onto the table; dice are hidden until lifted.
  /// Player can still call "Embaixo" or undo a false voice trigger before lifting.
  cupDown,

  /// Cup lifted and dice are visible on the table. Player can keep/release dice,
  /// shake again (if roll < 3), undo false "Embaixo", or tap a cell to score.
  revealed,

  /// Match ended (all 10 cells completed for all players, or General de Boca!).
  gameOver,
}

/// Represents a single die on the table or inside the cup.
class DieState {
  const DieState({
    required this.id,
    required this.topFace,
    this.kept = false,
    this.rolledWithEmbaixo = false,
    this.tiltRadians = 0.0,
    this.scatterY = 0.0,
  });

  final int id;

  /// Raw rolled top face (1..6). Bottom face is always `7 - topFace`.
  final int topFace;

  /// Whether the player separated/kept this die on the table from a previous roll.
  final bool kept;

  /// Whether this die was read using its bottom face ("Embaixo") on the latest roll.
  final bool rolledWithEmbaixo;

  /// Slight organic resting angle on the table for realism.
  final double tiltRadians;

  /// Slight vertical scatter offset (px) so rolled dice sit organically rather
  /// than rigidly aligned on a straight horizontal line.
  final double scatterY;

  /// Active face value considering "Embaixo" (opposite face = 7 - topFace).
  int get activeFace => rolledWithEmbaixo ? (7 - topFace) : topFace;

  DieState copyWith({
    int? topFace,
    bool? kept,
    bool? rolledWithEmbaixo,
    double? tiltRadians,
    double? scatterY,
  }) {
    return DieState(
      id: id,
      topFace: topFace ?? this.topFace,
      kept: kept ?? this.kept,
      rolledWithEmbaixo: rolledWithEmbaixo ?? this.rolledWithEmbaixo,
      tiltRadians: tiltRadians ?? this.tiltRadians,
      scatterY: scatterY ?? this.scatterY,
    );
  }
}

/// Entry written in a single cell of a player's `#` scorecard.
class ScoreEntry {
  const ScoreEntry({
    required this.points,
    this.scratched = false,
    this.deBoca = false,
  });

  /// Scored points (0 when scratched).
  final int points;

  /// True when the player crossed out ("torou") the cell with an X.
  final bool scratched;

  /// True when scored "de boca" (all 5 dice thrown from cup).
  final bool deBoca;
}

/// Provisional score submitted by the 1st player of a doubles team during a round.
/// Displayed in a distinct color on the team's scorecard until the 2nd player
/// either keeps/beats it in the same cell or replaces it by choosing another cell.
class ProvisionalScore {
  const ProvisionalScore({
    required this.category,
    required this.entry,
    required this.playerName,
  });

  final BozoCategory category;
  final ScoreEntry entry;
  final String playerName;
}

/// Represents one scoring competitor (an individual player, Bot, or doubles team)
/// and their 10-cell scorecard.
class PlayerState {
  PlayerState({
    required this.id,
    required this.name,
    required this.initial,
    this.isBot = false,
    List<String> memberNames = const [],
    Map<BozoCategory, ScoreEntry>? scores,
  })  : memberNames = List<String>.unmodifiable(memberNames),
        scores = scores ?? {};

  final String id;
  final String name;
  final String initial;
  final bool isBot;

  /// Individual member names when playing in doubles mode (2 members per team).
  /// Empty for individual / Player vs Bot matches.
  final List<String> memberNames;

  final Map<BozoCategory, ScoreEntry> scores;

  bool get isTeam => memberNames.length >= 2;

  static const int maxShortDisplayNameLength = 7;

  static String _firstCharUpper(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '?';
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  /// Builds the `"A/B"` initials label for a doubles team when no custom team
  /// name was provided.
  static String formatTeamInitials(String firstMember, String secondMember) {
    return '${_firstCharUpper(firstMember)}/${_firstCharUpper(secondMember)}';
  }

  /// Winner announcement name:
  /// - Doubles team: `"NomeJogador1 e NomeJogador2"`
  /// - Individual player / Bot: `[name]`
  String get winnerDisplayName =>
      isTeam ? '${memberNames[0]} e ${memberNames[1]}' : name;

  /// Compact player/team name for match UI labels (scorecard headers and
  /// end-of-match summary): shows up to 7 characters as-is, or 7 characters
  /// followed by `…` when longer than 7 characters.
  /// If a doubles team has no custom name, falls back to `"A/B"`.
  String get shortDisplayName {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      if (isTeam) {
        return formatTeamInitials(memberNames[0], memberNames[1]);
      }
      return initial.toUpperCase();
    }
    final codePoints = trimmed.runes.toList();
    if (codePoints.length <= maxShortDisplayNameLength) return trimmed;
    final prefix =
        String.fromCharCodes(codePoints.take(maxShortDisplayNameLength))
            .trimRight();
    return '$prefix…';
  }

  int get totalScore =>
      scores.values.fold(0, (sum, entry) => sum + entry.points);

  bool isFilled(BozoCategory category) => scores.containsKey(category);

  bool get isComplete => scores.length == BozoCategory.values.length;

  List<BozoCategory> get openCategories =>
      BozoCategory.values.where((c) => !scores.containsKey(c)).toList();

  PlayerState copyWith({
    String? name,
    String? initial,
    bool? isBot,
    List<String>? memberNames,
    Map<BozoCategory, ScoreEntry>? scores,
  }) {
    return PlayerState(
      id: id,
      name: name ?? this.name,
      initial: initial ?? this.initial,
      isBot: isBot ?? this.isBot,
      memberNames: memberNames ?? this.memberNames,
      scores: scores ?? Map<BozoCategory, ScoreEntry>.from(this.scores),
    );
  }
}

/// User-configurable settings for sound, shake, hints, auto-slam, voice Embaixo,
/// and optional Cuiabá house rules.
class BozoSettings {
  const BozoSettings({
    this.soundEnabled = true,
    this.shakeSensorEnabled = true,
    this.showCellHints = true,
    this.autoSlamCup = true,
    this.embaixoInputMode = EmbaixoInputMode.voiceAndButton,
    this.strictVoiceMatch = false,
    this.strictQuadradaExactlyFour = false,
    this.deBocaOnAnyFullCupRoll = false,
    this.winByThreeGenerals = false,
  });

  final bool soundEnabled;
  final bool shakeSensorEnabled;
  final bool showCellHints;

  /// When true, tapping "Sacudir Copo" automatically slams the cup onto the
  /// table after a natural shake duration (still allowing early manual slam).
  final bool autoSlamCup;

  final EmbaixoInputMode embaixoInputMode;

  /// When true, voice only triggers on exact "embaixo" / "em baixo" (ignoring partial "baixo")
  /// to reduce false positives in noisy places.
  final bool strictVoiceMatch;

  /// Optional rule: accept Quadrada ONLY with exactly 4 identical faces (not 5).
  /// With 5 identical faces, the player did not make Quadrada and may return 1 die
  /// to the cup if rolls remain.
  final bool strictQuadradaExactlyFour;

  /// Optional rule: accept "de boca" scoring on ANY roll (1st, 2nd, or 3rd) for
  /// last-column categories whenever all 5 dice were shaken inside the cup.
  final bool deBocaOnAnyFullCupRoll;

  /// Optional rule: automatic match victory when a player or doubles team scores
  /// 3 Generals in the same match (1 in the General cell + 2 in numeric cells 1..6).
  final bool winByThreeGenerals;

  BozoSettings copyWith({
    bool? soundEnabled,
    bool? shakeSensorEnabled,
    bool? showCellHints,
    bool? autoSlamCup,
    EmbaixoInputMode? embaixoInputMode,
    bool? strictVoiceMatch,
    bool? strictQuadradaExactlyFour,
    bool? deBocaOnAnyFullCupRoll,
    bool? winByThreeGenerals,
  }) {
    return BozoSettings(
      soundEnabled: soundEnabled ?? this.soundEnabled,
      shakeSensorEnabled: shakeSensorEnabled ?? this.shakeSensorEnabled,
      showCellHints: showCellHints ?? this.showCellHints,
      autoSlamCup: autoSlamCup ?? this.autoSlamCup,
      embaixoInputMode: embaixoInputMode ?? this.embaixoInputMode,
      strictVoiceMatch: strictVoiceMatch ?? this.strictVoiceMatch,
      strictQuadradaExactlyFour:
          strictQuadradaExactlyFour ?? this.strictQuadradaExactlyFour,
      deBocaOnAnyFullCupRoll:
          deBocaOnAnyFullCupRoll ?? this.deBocaOnAnyFullCupRoll,
      winByThreeGenerals: winByThreeGenerals ?? this.winByThreeGenerals,
    );
  }
}
