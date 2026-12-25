import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../engine/bozo_bot.dart';
import '../engine/bozo_rules.dart';
import '../models/bozo_models.dart';
import '../services/sound_service.dart';
import '../services/voice_embaixo_service.dart';

/// Complete Cuiabá Bozó game state machine managing turns, realistic cup
/// shaking/slam/reveal phases, "Embaixo!" voice & manual calls, false-positive
/// voice recovery, Bot turns, and General de boca instant victories.
class BozoController extends ChangeNotifier {
  BozoController({
    required List<PlayerState> players,
    required this.mode,
    BozoSettings settings = const BozoSettings(),
    BozoSoundBackend? sound,
    VoiceEmbaixoBackend? voice,
    Random? random,
  })  : assert(
          mode != GameMode.doubles || players.every((p) => !p.isBot),
          'Doubles mode does not allow bot players.',
        ),
        _players = List<PlayerState>.from(players),
        _settings = settings,
        _sound = sound ?? BozoSoundService(enabled: settings.soundEnabled),
        _voice = voice ?? VoiceEmbaixoService(),
        _random = random ?? Random(),
        _bot = BozoBot(random: random) {
    _resetDiceForNewTurn();
    _maybeStartBotTurn();
  }

  final GameMode mode;
  final List<PlayerState> _players;
  final BozoSoundBackend _sound;
  final VoiceEmbaixoBackend _voice;
  final Random _random;
  final BozoBot _bot;

  BozoSettings _settings;
  int _currentPlayerIndex = 0;
  int _currentTeamMemberIndex = 0; // 0 = 1st partner, 1 = 2nd partner (doubles)
  ProvisionalScore? _provisionalScore;
  int _rollNumber = 0; // 0 = before first roll, 1..3 = roll count
  bool _currentRollWasAllFiveFromCup = false;
  TurnPhase _phase = TurnPhase.readyToShake;
  List<DieState> _dice = [];

  // Embaixo state for the CURRENT roll only
  bool _embaixoActive = false;
  bool _embaixoTriggeredByVoice = false;
  String? _embaixoHeardTranscript;
  bool _showingPreFlipEmbaixo = false;
  bool _voiceListening = false;
  String? _liveVoiceTranscript;
  int _falseEmbaixoDismissCount = 0;

  static const Duration shakeGestureCooldown = Duration(seconds: 2);
  static const Duration defaultAutoSlamDelay = Duration(milliseconds: 1600);
  static const Duration defaultAutoLiftDelay = Duration(milliseconds: 650);

  // Match conclusion state
  PlayerState? _winner;
  bool _wonByGeneralDeBoca = false;
  bool _wonByThreeGenerals = false;
  bool _isTie = false;
  String _statusMessage = 'Segure para sacudir o copo';
  DateTime? _shakeStartedAt;
  DateTime? _shakeGestureCooldownUntil;
  Timer? _autoStopShakeTimer;
  Timer? _autoLiftTimer;
  Timer? _shakeAudioGuardTimer;
  Timer? _cooldownTicker;
  Timer? _embaixoFlipTimer;
  Timer? _botTimer;
  bool _disposed = false;

  // Public getters
  List<PlayerState> get players => List.unmodifiable(_players);
  PlayerState get currentPlayer => _players[_currentPlayerIndex];
  int get currentPlayerIndex => _currentPlayerIndex;
  bool get isDoubles => mode == GameMode.doubles;
  int get currentTeamMemberIndex => _currentTeamMemberIndex;
  bool get isSecondDoublesPlayer => isDoubles && _currentTeamMemberIndex == 1;
  ProvisionalScore? get provisionalScore => _provisionalScore;

  /// Name of the individual currently rolling the dice (in doubles, the active
  /// partner of the current team; in singles, the player's own name).
  String get activeRollerName {
    if (isDoubles &&
        currentPlayer.memberNames.length > _currentTeamMemberIndex) {
      return currentPlayer.memberNames[_currentTeamMemberIndex];
    }
    return currentPlayer.name;
  }

  int get rollNumber => _rollNumber;
  TurnPhase get phase => _phase;
  List<DieState> get dice => List.unmodifiable(_dice);
  BozoSettings get settings => _settings;

  bool get embaixoActive => _embaixoActive;
  bool get embaixoTriggeredByVoice => _embaixoTriggeredByVoice;
  String? get embaixoHeardTranscript => _embaixoHeardTranscript;
  bool get showingPreFlipEmbaixo => _showingPreFlipEmbaixo;
  bool get voiceListening => _voiceListening;
  String? get liveVoiceTranscript => _liveVoiceTranscript;
  int get falseEmbaixoDismissCount => _falseEmbaixoDismissCount;

  /// True during the 2-second post-slam guard that blocks accidental phone
  /// accelerometer shakes (manual button taps still work immediately).
  bool get isShakeGestureCoolingDown => shakeCooldownSecondsRemaining > 0;

  /// Whole seconds remaining (0..2) on the accidental-shake sensor guard.
  int get shakeCooldownSecondsRemaining {
    final until = _shakeGestureCooldownUntil;
    if (until == null) return 0;
    final remainingMs = until.difference(DateTime.now()).inMilliseconds;
    if (remainingMs <= 0) return 0;
    return (remainingMs / 1000).ceil();
  }

  PlayerState? get winner => _winner;
  bool get wonByGeneralDeBoca => _wonByGeneralDeBoca;
  bool get wonByThreeGenerals => _wonByThreeGenerals;
  bool get isTie => _isTie;
  String get statusMessage => _statusMessage;

  bool get isHumanTurn => !currentPlayer.isBot && _phase != TurnPhase.gameOver;

  bool get canShakeMore =>
      !_showingPreFlipEmbaixo &&
      _rollNumber < BozoRules.maxRollsPerTurn &&
      (_phase == TurnPhase.readyToShake || _phase == TurnPhase.revealed) &&
      unkeptDiceCount > 0;

  int get unkeptDiceCount => _dice.where((d) => !d.kept).length;

  /// Active faces of all 5 dice (applying Embaixo face inversion where active).
  List<int> get activeFaces => _dice.map((d) => d.activeFace).toList();

  /// True if the latest throw qualifies as "de boca" under current rule settings:
  /// always on 1st roll, OR on any roll (1st/2nd/3rd) when all 5 dice were
  /// shaken inside the cup and [BozoSettings.deBocaOnAnyFullCupRoll] is enabled.
  bool get isCurrentRollDeBocaEligible => BozoRules.isDeBocaRoll(
        rollNumber: _rollNumber,
        allFiveFromCup: _currentRollWasAllFiveFromCup,
        deBocaOnAnyFullCupRoll: _settings.deBocaOnAnyFullCupRoll,
      );

  /// True if the currently revealed roll is a General de boca eligible for
  /// instant victory (requires General cell to still be open — not scored or scratched).
  bool get isCurrentRollGeneralDeBoca =>
      _phase == TurnPhase.revealed &&
      !_showingPreFlipEmbaixo &&
      BozoRules.isGeneralDeBoca(
        activeFaces,
        rollNumber: _rollNumber,
        isDeBoca: isCurrentRollDeBocaEligible,
        generalOpen: !currentPlayer.isFilled(BozoCategory.general),
      );

  /// Potential scores for the current player/team's open cells when dice are revealed.
  Map<BozoCategory, int> get currentScorePreviews {
    if (_phase != TurnPhase.revealed || _showingPreFlipEmbaixo) return const {};
    return BozoRules.previewOpenScores(
      currentPlayer,
      activeFaces,
      rollNumber: _rollNumber,
      isDeBoca: isCurrentRollDeBocaEligible,
      strictQuadradaExactlyFour: _settings.strictQuadradaExactlyFour,
    );
  }

  /// True when the player can undo an "Embaixo" call (either before lifting cup
  /// or right after lifting, before scoring/rerolling).
  bool get canUndoEmbaixo =>
      _embaixoActive &&
      isHumanTurn &&
      (_phase == TurnPhase.shaking ||
          _phase == TurnPhase.cupDown ||
          _phase == TurnPhase.revealed);

  void updateSettings(BozoSettings newSettings) {
    _settings = newSettings;
    _sound.setEnabled(newSettings.soundEnabled);
    if (newSettings.embaixoInputMode == EmbaixoInputMode.manualOnly) {
      _stopVoiceListening();
    }
    notifyListeners();
  }

  void _resetDiceForNewTurn({String? customStatus}) {
    _autoLiftTimer?.cancel();
    _embaixoFlipTimer?.cancel();
    _rollNumber = 0;
    _currentRollWasAllFiveFromCup = false;
    _phase = TurnPhase.readyToShake;
    _embaixoActive = false;
    _embaixoTriggeredByVoice = false;
    _embaixoHeardTranscript = null;
    _showingPreFlipEmbaixo = false;
    _liveVoiceTranscript = null;
    _dice = List.generate(
      5,
      (i) => DieState(
        id: i,
        topFace: i + 1,
        kept: false,
        rolledWithEmbaixo: false,
      ),
    );
    _statusMessage = customStatus ??
        (currentPlayer.isBot
            ? '${currentPlayer.name} está preparando o copo...'
            : isDoubles
                ? 'Vez de $activeRollerName (${currentPlayer.name} • ${_currentTeamMemberIndex + 1}º): sacuda o copo!'
                : 'Vez de ${currentPlayer.name}: sacuda o copo!');
  }

  /// Begins shaking the cup. Plays looping dice-in-cup audio and starts
  /// listening for "Embaixo!" if voice mode is enabled.
  /// When [allowAutoSlam] is true and [BozoSettings.autoSlamCup] is enabled,
  /// automatically slams and lifts the cup after [autoSlamDelay].
  void startShaking({
    bool allowAutoSlam = false,
    Duration autoSlamDelay = defaultAutoSlamDelay,
    Duration autoLiftDelay = defaultAutoLiftDelay,
  }) {
    if (!isHumanTurn) return;
    if (!canShakeMore) return;
    _beginShakeInternal(
      scheduleAutoSlam: allowAutoSlam && _settings.autoSlamCup,
      autoSlamDelay: autoSlamDelay,
      autoLiftDelay: autoLiftDelay,
    );
  }

  void _beginShakeInternal({
    bool scheduleAutoSlam = false,
    Duration autoSlamDelay = defaultAutoSlamDelay,
    Duration autoLiftDelay = defaultAutoLiftDelay,
  }) {
    _autoStopShakeTimer?.cancel();
    _autoLiftTimer?.cancel();
    _shakeAudioGuardTimer?.cancel();
    _embaixoFlipTimer?.cancel();
    _phase = TurnPhase.shaking;
    _shakeStartedAt = DateTime.now();

    // Bake any previously kept Embaixo dice into their locked activeFace so
    // future rolls (and future undoEmbaixo calls) never alter them.
    _dice = _dice
        .map((d) => d.kept
            ? d.copyWith(topFace: d.activeFace, rolledWithEmbaixo: false)
            : d)
        .toList();

    // Reset Embaixo for this new throw (only applies to dice currently inside cup)
    _embaixoActive = false;
    _embaixoTriggeredByVoice = false;
    _embaixoHeardTranscript = null;
    _showingPreFlipEmbaixo = false;
    _liveVoiceTranscript = null;

    _statusMessage = _settings.embaixoInputMode == EmbaixoInputMode.voiceAndButton
        ? (scheduleAutoSlam
            ? 'Sacudindo... grite "Embaixo!" (vira automaticamente)'
            : 'Sacudindo... grite "Embaixo!" ou toque em Virar Copo')
        : (scheduleAutoSlam
            ? 'Sacudindo... toque em "Embaixo" (vira automaticamente)'
            : 'Sacudindo... toque em "Embaixo" ou em Virar Copo');

    final useVoice = !currentPlayer.isBot &&
        _settings.embaixoInputMode == EmbaixoInputMode.voiceAndButton;
    if (useVoice) {
      _startVoiceListening();
    }

    _sound.startCupShakeLoop();

    // Android's SpeechRecognizer start beep can briefly duck/pause playback on
    // some devices; verify playback 350ms later so dice_shaking.mp3 never cuts out.
    if (useVoice) {
      _shakeAudioGuardTimer = Timer(const Duration(milliseconds: 350), () {
        if (_disposed || _phase != TurnPhase.shaking) return;
        _sound.ensureCupShakePlaying();
      });
    }

    if (scheduleAutoSlam) {
      _autoStopShakeTimer = Timer(autoSlamDelay, () {
        if (_disposed || _phase != TurnPhase.shaking) return;
        stopShakingAndSlam(
          allowQuickTapExtension: false,
          autoLiftDelay: autoLiftDelay,
        );
      });
    }

    notifyListeners();
  }

  /// Ends shaking and slams the cup upside-down onto the table.
  /// When [BozoSettings.autoSlamCup] is enabled on a human turn, automatically
  /// lifts the cup after [autoLiftDelay] to reveal the dice on the table.
  void stopShakingAndSlam({
    bool allowQuickTapExtension = true,
    Duration autoLiftDelay = defaultAutoLiftDelay,
  }) {
    if (_phase != TurnPhase.shaking) return;

    final elapsedMs = _shakeStartedAt == null
        ? 999
        : DateTime.now().difference(_shakeStartedAt!).inMilliseconds;

    if (allowQuickTapExtension && elapsedMs < 380) {
      _autoStopShakeTimer?.cancel();
      _autoStopShakeTimer = Timer(
        Duration(milliseconds: 850 - elapsedMs),
        () => stopShakingAndSlam(
          allowQuickTapExtension: false,
          autoLiftDelay: autoLiftDelay,
        ),
      );
      return;
    }

    _autoStopShakeTimer?.cancel();
    _autoLiftTimer?.cancel();
    _shakeAudioGuardTimer?.cancel();
    _sound.stopCupShakeLoop();
    _sound.playCupSlam();

    _rollNumber += 1;
    _currentRollWasAllFiveFromCup = _dice.every((die) => !die.kept);

    // Roll all unkept dice inside the cup (still hidden under the cup!)
    _dice = _dice.map((die) {
      if (die.kept) {
        return die;
      }
      return die.copyWith(
        topFace: _random.nextInt(6) + 1,
        rolledWithEmbaixo: _embaixoActive,
        tiltRadians: (_random.nextDouble() - 0.5) * 0.28,
        scatterY: (_random.nextDouble() - 0.5) * 14.0,
      );
    }).toList();

    _phase = TurnPhase.cupDown;
    if (!currentPlayer.isBot) {
      _startShakeGestureCooldown();
      if (_settings.autoSlamCup) {
        _statusMessage = _embaixoActive
            ? 'EMBAIXO pedido! Virando o copo...'
            : 'Virando o copo...';
        _autoLiftTimer = Timer(autoLiftDelay, () {
          if (_disposed || _phase != TurnPhase.cupDown) return;
          liftCup();
        });
        notifyListeners();
        return;
      }
    }

    _statusMessage = _embaixoActive
        ? 'EMBAIXO pedido! Arraste ou puxe o copo p/ cima para levantar'
        : 'Copo na mesa! Arraste ou levante o celular p/ cima para revelar';
    notifyListeners();
  }

  void _startShakeGestureCooldown() {
    _cooldownTicker?.cancel();
    _shakeGestureCooldownUntil = DateTime.now().add(shakeGestureCooldown);
    _cooldownTicker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      if (!isShakeGestureCoolingDown) {
        _shakeGestureCooldownUntil = null;
        timer.cancel();
      }
      notifyListeners();
    });
  }

  void _clearShakeGestureCooldown() {
    _cooldownTicker?.cancel();
    _cooldownTicker = null;
    _shakeGestureCooldownUntil = null;
  }

  /// Calls "Embaixo!" manually or via voice recognition while shaking or
  /// while the cup is still upside-down on the table.
  void triggerEmbaixo({
    required bool fromVoice,
    String? heardTranscript,
  }) {
    if (_phase != TurnPhase.shaking && _phase != TurnPhase.cupDown) return;
    if (_embaixoActive) return;

    _embaixoActive = true;
    _embaixoTriggeredByVoice = fromVoice;
    _embaixoHeardTranscript = heardTranscript;

    // If cup is already down, mark unkept dice as Embaixo before reveal
    if (_phase == TurnPhase.cupDown) {
      _dice = _dice
          .map((d) => d.kept ? d : d.copyWith(rolledWithEmbaixo: true))
          .toList();
    }

    _sound.playEmbaixoChime();
    _statusMessage = fromVoice
        ? '🎤 "Embaixo!" detectado — toque em "Não pedi" se foi engano'
        : 'Pedido EMBAIXO ativado — valerá a face de baixo!';
    notifyListeners();
  }

  /// Handles false-positive voice recognition (or accidental tap) of "Embaixo!".
  /// Works while shaking, while cup is down, AND after lifting before scoring!
  void undoEmbaixo({bool wasFalsePositive = true}) {
    if (!_embaixoActive) return;
    if (_phase != TurnPhase.shaking &&
        _phase != TurnPhase.cupDown &&
        _phase != TurnPhase.revealed) {
      return;
    }

    _embaixoFlipTimer?.cancel();
    _showingPreFlipEmbaixo = false;

    if (wasFalsePositive && _embaixoTriggeredByVoice) {
      _falseEmbaixoDismissCount += 1;
    }

    _embaixoActive = false;
    _embaixoTriggeredByVoice = false;
    _embaixoHeardTranscript = null;

    // Revert ALL dice rolled under Embaixo on this roll (even if already tapped
    // as kept on this roll), without touching dice kept from previous rolls.
    _dice = _dice
        .map((d) =>
            d.rolledWithEmbaixo ? d.copyWith(rolledWithEmbaixo: false) : d)
        .toList();

    if (_phase == TurnPhase.revealed) {
      _sound.playDiceReveal();
      _statusMessage =
          'Embaixo cancelado! Dados desvirados para as faces normais de cima.';
    } else if (_phase == TurnPhase.cupDown) {
      _statusMessage =
          'Embaixo cancelado! Toque no copo para levantar normalmente.';
    } else {
      _statusMessage = 'Embaixo cancelado — continuando jogada normal.';
    }
    notifyListeners();
  }

  /// Lifts the upside-down cup to reveal the rolled dice on the table.
  void liftCup() {
    if (_phase != TurnPhase.cupDown) return;
    _autoLiftTimer?.cancel();
    _stopVoiceListening();
    _embaixoFlipTimer?.cancel();
    _sound.playDiceReveal();

    // Ensure unkept dice reflect final _embaixoActive state
    _dice = _dice
        .map((d) => d.kept ? d : d.copyWith(rolledWithEmbaixo: _embaixoActive))
        .toList();

    _phase = TurnPhase.revealed;
    if (!currentPlayer.isBot) {
      _startShakeGestureCooldown();
    }

    if (_embaixoActive) {
      // Briefly show the landed top faces first, then visibly flip 180° to
      // the bottom faces so the player sees each die turning over!
      _showingPreFlipEmbaixo = true;
      _statusMessage = 'EMBAIXO! Virando os dados para a face de baixo...';
      notifyListeners();

      _embaixoFlipTimer = Timer(const Duration(milliseconds: 650), () {
        if (_disposed || _phase != TurnPhase.revealed || !_embaixoActive) {
          return;
        }
        _showingPreFlipEmbaixo = false;
        _sound.playDiceReveal();
        _updateRevealedStatusMessage();
        notifyListeners();
      });
      return;
    }

    _showingPreFlipEmbaixo = false;
    _updateRevealedStatusMessage();
    notifyListeners();
  }

  void _updateRevealedStatusMessage() {
    if (isCurrentRollGeneralDeBoca) {
      if (currentPlayer.isBot) {
        _sound.playDefeat();
      } else {
        _sound.playVictory();
      }
      _statusMessage =
          'GENERAL DE BOCA!! $activeRollerName fez 5 iguais de boca!';
    } else if (_rollNumber >= BozoRules.maxRollsPerTurn) {
      if (isSecondDoublesPlayer && _provisionalScore != null) {
        _statusMessage = _embaixoActive
            ? 'Dados virados (Embaixo)! 3ª jogada — toque na casa laranja p/ manter ou em outra p/ trocar.'
            : '3ª jogada de $activeRollerName! Toque na casa laranja p/ manter ou em outra p/ trocar.';
      } else if (isDoubles && _currentTeamMemberIndex == 0) {
        _statusMessage = _embaixoActive
            ? 'Dados virados (Embaixo)! 3ª jogada — escolha a pontuação provisória da dupla.'
            : '3ª jogada de $activeRollerName! Escolha a casa provisória na tabela.';
      } else {
        _statusMessage = _embaixoActive
            ? 'Dados já virados (Embaixo)! 3ª jogada — marque na tabela.'
            : '3ª jogada! Escolha uma casa na tabela para marcar.';
      }
    } else {
      final deBocaTag =
          _settings.deBocaOnAnyFullCupRoll && isCurrentRollDeBocaEligible
              ? ' (vale de boca!)'
              : '';
      _statusMessage = _embaixoActive
          ? 'Dados já virados (Embaixo)! Os valores na tela já são os válidos.$deBocaTag'
          : 'Jogada $_rollNumber/3$deBocaTag: separe dados para guardar ou marque na tabela.';
    }
  }

  /// Toggles whether a revealed die is kept on the table or returned to the cup
  /// for the next throw. Keeping a die immediately clears the 2s shake cooldown
  /// so the player can shake again right away!
  void toggleKeepDie(int dieId) {
    if (!isHumanTurn) return;
    if (_phase != TurnPhase.revealed || _showingPreFlipEmbaixo) return;
    if (_rollNumber >= BozoRules.maxRollsPerTurn) return;

    bool keptADie = false;
    _dice = _dice.map((d) {
      if (d.id != dieId) return d;
      final nextKept = !d.kept;
      if (nextKept) keptADie = true;
      // Preserve topFace & rolledWithEmbaixo until the next shake starts so
      // undoEmbaixo can still cleanly revert kept dice from this roll.
      return d.copyWith(kept: nextKept);
    }).toList();

    if (keptADie) {
      _clearShakeGestureCooldown();
    }
    notifyListeners();
  }

  /// Claims instant victory on a confirmed General de boca (only when General is open)!
  void claimGeneralDeBocaVictory() {
    if (!isCurrentRollGeneralDeBoca) return;
    final player = currentPlayer;
    final updatedScores = Map<BozoCategory, ScoreEntry>.from(player.scores);
    if (!updatedScores.containsKey(BozoCategory.general)) {
      updatedScores[BozoCategory.general] = const ScoreEntry(
        points: BozoRules.generalPoints,
        deBoca: true,
      );
    }
    _players[_currentPlayerIndex] = player.copyWith(scores: updatedScores);
    _provisionalScore = null;
    _currentTeamMemberIndex = 0;
    _winner = _players[_currentPlayerIndex];
    _wonByGeneralDeBoca = true;
    _wonByThreeGenerals = false;
    _isTie = false;
    _phase = TurnPhase.gameOver;
    _statusMessage =
        '🏆 GENERAL DE BOCA! Vitória de ${_winner!.winnerDisplayName}!';
    if (_winner!.isBot) {
      _sound.playDefeat();
    } else {
      _sound.playVictory();
    }
    notifyListeners();
  }

  /// Records the current dice result into [category] for the active player/team.
  ///
  /// In doubles mode:
  /// - 1st partner submits a provisional score (even a scratch) and passes the cup
  ///   to the 2nd partner of the same team — unless the score immediately wins
  ///   via 3 Generals (when enabled), in which case the team wins immediately.
  /// - 2nd partner finalizes the round: selecting a DIFFERENT cell commits the 2nd
  ///   partner's score/scratch (discarding the provisional); selecting the SAME
  ///   cell as the provisional commits whichever partner got the higher score there.
  void scoreCategory(BozoCategory category) {
    if (_phase != TurnPhase.revealed || _showingPreFlipEmbaixo) return;
    final player = currentPlayer;
    if (player.isFilled(category)) return;

    // General de boca instant victory check (only when General is still open)!
    if (isCurrentRollGeneralDeBoca && category == BozoCategory.general) {
      claimGeneralDeBocaVictory();
      return;
    }

    final bool rollIsDeBoca = isCurrentRollDeBocaEligible;
    final points = BozoRules.calculateScore(
      category,
      activeFaces,
      rollNumber: _rollNumber,
      isDeBoca: rollIsDeBoca,
      strictQuadradaExactlyFour: _settings.strictQuadradaExactlyFour,
    );
    final bool scratched = points == 0;
    final bool deBoca = rollIsDeBoca && !scratched && category.isSpecial;

    final currentEntry = ScoreEntry(
      points: points,
      scratched: scratched,
      deBoca: deBoca,
    );

    // Doubles mode: 1st partner stores provisional entry & passes to 2nd partner
    // (unless this entry immediately completes 3 Generals for instant victory!)
    if (isDoubles && _currentTeamMemberIndex == 0) {
      if (_settings.winByThreeGenerals) {
        final previewScores = Map<BozoCategory, ScoreEntry>.from(player.scores)
          ..[category] = currentEntry;
        final previewTeam = player.copyWith(scores: previewScores);
        if (BozoRules.hasThreeGeneralsVictory(previewTeam)) {
          _commitFinalScore(category, currentEntry);
          return;
        }
      }

      final firstRoller = activeRollerName;
      _provisionalScore = ProvisionalScore(
        category: category,
        entry: currentEntry,
        playerName: firstRoller,
      );
      _currentTeamMemberIndex = 1;
      if (scratched) {
        _sound.playPenCross();
      } else {
        _sound.playPenWrite();
      }
      final secondRoller = activeRollerName;
      final provSummary = scratched
          ? 'risco (X)'
          : '$points pts${deBoca ? ' de boca' : ''}';
      _resetDiceForNewTurn(
        customStatus:
            '$firstRoller mandou $provSummary em ${category.label} (provisório). Vez de $secondRoller!',
      );
      notifyListeners();
      return;
    }

    // Doubles 2nd partner OR singles: commit final score
    ScoreEntry finalEntry = currentEntry;
    if (isDoubles &&
        _provisionalScore != null &&
        _provisionalScore!.category == category) {
      final provEntry = _provisionalScore!.entry;
      if (provEntry.points > currentEntry.points) {
        finalEntry = provEntry;
      } else if (provEntry.points == currentEntry.points &&
          provEntry.deBoca &&
          !currentEntry.deBoca) {
        finalEntry = provEntry;
      }
    }

    _commitFinalScore(category, finalEntry);
  }

  /// Convenience action in doubles mode allowing the 2nd partner to confirm
  /// the 1st partner's provisional cell directly (either before rolling or
  /// after revealing — if revealed and the 2nd partner beat it in that same
  /// cell, the higher score is kept).
  void acceptProvisionalScore() {
    if (!isSecondDoublesPlayer || _provisionalScore == null) return;
    if (_phase == TurnPhase.revealed && !_showingPreFlipEmbaixo) {
      scoreCategory(_provisionalScore!.category);
      return;
    }
    if (_phase == TurnPhase.readyToShake) {
      final prov = _provisionalScore!;
      _commitFinalScore(prov.category, prov.entry);
    }
  }

  void _commitFinalScore(BozoCategory category, ScoreEntry finalEntry) {
    final player = currentPlayer;
    final updatedScores = Map<BozoCategory, ScoreEntry>.from(player.scores)
      ..[category] = finalEntry;

    _players[_currentPlayerIndex] = player.copyWith(scores: updatedScores);
    _provisionalScore = null;
    _currentTeamMemberIndex = 0;

    if (finalEntry.scratched) {
      _sound.playPenCross();
    } else {
      _sound.playPenWrite();
    }

    // Optional rule: automatic victory upon completing 3 Generals in the match
    // (1 in General cell + 2 in numeric cells 1..6)!
    if (_settings.winByThreeGenerals &&
        BozoRules.hasThreeGeneralsVictory(_players[_currentPlayerIndex])) {
      _concludeMatchByThreeGenerals(_players[_currentPlayerIndex]);
      return;
    }

    // Check if all players/teams finished all 10 categories
    if (_players.every((p) => p.isComplete)) {
      _concludeMatchByPoints();
      return;
    }

    // Advance to next player/team
    _currentPlayerIndex = (_currentPlayerIndex + 1) % _players.length;
    _resetDiceForNewTurn();
    notifyListeners();
    _maybeStartBotTurn();
  }

  void _concludeMatchByThreeGenerals(PlayerState winner) {
    _stopVoiceListening();
    _phase = TurnPhase.gameOver;
    _winner = winner;
    _wonByGeneralDeBoca = false;
    _wonByThreeGenerals = true;
    _isTie = false;
    _statusMessage =
        '🏆 3 GENERAIS! Vitória de ${winner.winnerDisplayName}!';
    if (winner.isBot) {
      _sound.playDefeat();
    } else {
      _sound.playVictory();
    }
    notifyListeners();
  }

  void _concludeMatchByPoints() {
    _stopVoiceListening();
    _phase = TurnPhase.gameOver;
    _wonByGeneralDeBoca = false;
    _wonByThreeGenerals = false;

    final sorted = List<PlayerState>.from(_players)
      ..sort((a, b) => b.totalScore.compareTo(a.totalScore));

    if (sorted.length >= 2 && sorted[0].totalScore == sorted[1].totalScore) {
      _isTie = true;
      _winner = null;
      _statusMessage = 'Empate com ${sorted[0].totalScore} pontos!';
      _sound.playVictory();
    } else {
      _isTie = false;
      _winner = sorted.first;
      _statusMessage =
          '🏆 Vitória de ${_winner!.winnerDisplayName} com ${_winner!.totalScore} pontos!';
      if (_winner!.isBot) {
        _sound.playDefeat();
      } else {
        _sound.playVictory();
      }
    }
    notifyListeners();
  }

  /// Starts a fresh match keeping the same players, mode, and settings.
  void restartMatch() {
    _botTimer?.cancel();
    _autoStopShakeTimer?.cancel();
    _autoLiftTimer?.cancel();
    _shakeAudioGuardTimer?.cancel();
    _embaixoFlipTimer?.cancel();
    _clearShakeGestureCooldown();
    _sound.stopCupShakeLoop();
    _stopVoiceListening();

    for (var i = 0; i < _players.length; i++) {
      _players[i] = _players[i].copyWith(scores: {});
    }
    _currentPlayerIndex = 0;
    _currentTeamMemberIndex = 0;
    _provisionalScore = null;
    _currentRollWasAllFiveFromCup = false;
    _winner = null;
    _wonByGeneralDeBoca = false;
    _wonByThreeGenerals = false;
    _isTie = false;
    _resetDiceForNewTurn();
    notifyListeners();
    _maybeStartBotTurn();
  }

  /// Testing/debug hook to simulate a spoken phrase during shaking/cupDown.
  void simulateVoiceTranscript(String phrase) {
    if (_phase != TurnPhase.shaking && _phase != TurnPhase.cupDown) return;
    _liveVoiceTranscript = phrase;
    if (BozoRules.matchesEmbaixoPhrase(
      phrase,
      strict: _settings.strictVoiceMatch,
    )) {
      triggerEmbaixo(fromVoice: true, heardTranscript: phrase);
    } else {
      notifyListeners();
    }
  }

  Future<void> _startVoiceListening() async {
    await _voice.startListening(
      strictMatch: _settings.strictVoiceMatch,
      onPartialWords: (partial) {
        if (_disposed) return;
        _liveVoiceTranscript = partial;
        notifyListeners();
      },
      onEmbaixoHeard: (heard) {
        if (_disposed) return;
        triggerEmbaixo(fromVoice: true, heardTranscript: heard);
      },
      onListeningChanged: (listening) {
        if (_disposed) return;
        _voiceListening = listening;
        notifyListeners();
      },
    );
  }

  Future<void> _stopVoiceListening() async {
    _voiceListening = false;
    await _voice.stopListening();
  }

  // --- Bot automation ---

  void _maybeStartBotTurn() {
    if (_disposed || _phase == TurnPhase.gameOver || !currentPlayer.isBot) {
      return;
    }
    _botTimer?.cancel();
    _botTimer = Timer(const Duration(milliseconds: 700), _runBotStep);
  }

  void _runBotStep() {
    if (_disposed || _phase == TurnPhase.gameOver || !currentPlayer.isBot) {
      return;
    }

    if (_phase == TurnPhase.readyToShake) {
      _beginShakeInternal();
      // Bot occasionally shouts "Embaixo!" while shaking
      final botCallsEmbaixo =
          _bot.shouldCallEmbaixo(rollNumber: _rollNumber + 1);
      if (botCallsEmbaixo) {
        _botTimer = Timer(const Duration(milliseconds: 520), () {
          if (_disposed || _phase != TurnPhase.shaking) return;
          triggerEmbaixo(fromVoice: false);
          _statusMessage = '${currentPlayer.name} gritou "EMBAIXO!"';
          notifyListeners();
          _botTimer = Timer(const Duration(milliseconds: 580), () {
            if (_disposed) return;
            stopShakingAndSlam(allowQuickTapExtension: false);
            _scheduleBotLiftCup();
          });
        });
      } else {
        _botTimer = Timer(const Duration(milliseconds: 1050), () {
          if (_disposed) return;
          stopShakingAndSlam(allowQuickTapExtension: false);
          _scheduleBotLiftCup();
        });
      }
      return;
    }
  }

  void _scheduleBotLiftCup() {
    _botTimer = Timer(const Duration(milliseconds: 650), () {
      if (_disposed || _phase != TurnPhase.cupDown) return;
      final hadEmbaixo = _embaixoActive;
      liftCup();

      final waitMs = hadEmbaixo ? 1650 : 950;
      _botTimer = Timer(Duration(milliseconds: waitMs), () {
        if (_disposed || _phase != TurnPhase.revealed || !currentPlayer.isBot) {
          return;
        }
        if (isCurrentRollGeneralDeBoca) {
          claimGeneralDeBocaVictory();
          return;
        }

        final opponents =
            _players.where((p) => p.id != currentPlayer.id).toList();
        final decision = _bot.decide(
          bot: currentPlayer,
          dice: _dice,
          rollNumber: _rollNumber,
          opponents: opponents,
          strictQuadradaExactlyFour: _settings.strictQuadradaExactlyFour,
          deBocaOnAnyFullCupRoll: _settings.deBocaOnAnyFullCupRoll,
          winByThreeGenerals: _settings.winByThreeGenerals,
          isCurrentRollDeBoca: isCurrentRollDeBocaEligible,
        );

        if (decision.shouldStopAndScore && decision.categoryToScore != null) {
          scoreCategory(decision.categoryToScore!);
        } else {
          // Lock chosen dice and roll again
          _dice = _dice.map((d) {
            final keep = decision.dieIdsToKeep.contains(d.id);
            return d.copyWith(
              topFace: keep ? d.activeFace : d.topFace,
              rolledWithEmbaixo: false,
              kept: keep,
            );
          }).toList();
          _phase = TurnPhase.readyToShake;
          _statusMessage = decision.dieIdsToKeep.isEmpty &&
                  _settings.deBocaOnAnyFullCupRoll
              ? '${currentPlayer.name} devolveu os 5 dados ao copo (tentando de boca!)...'
              : '${currentPlayer.name} guardou ${decision.dieIdsToKeep.length} dado(s)...';
          notifyListeners();
          _botTimer = Timer(const Duration(milliseconds: 700), _runBotStep);
        }
      });
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _botTimer?.cancel();
    _autoStopShakeTimer?.cancel();
    _autoLiftTimer?.cancel();
    _shakeAudioGuardTimer?.cancel();
    _cooldownTicker?.cancel();
    _embaixoFlipTimer?.cancel();
    _sound.dispose();
    _voice.dispose();
    super.dispose();
  }
}
