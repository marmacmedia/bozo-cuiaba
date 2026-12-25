import 'dart:math';

import 'package:bozo_cuiaba/engine/bozo_bot.dart';
import 'package:bozo_cuiaba/engine/bozo_controller.dart';
import 'package:bozo_cuiaba/engine/bozo_rules.dart';
import 'package:bozo_cuiaba/models/bozo_models.dart';
import 'package:bozo_cuiaba/services/sound_service.dart';
import 'package:bozo_cuiaba/services/voice_embaixo_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FixedRandom implements Random {
  _FixedRandom(this.values);
  final List<int> values;
  int _idx = 0;

  @override
  int nextInt(int max) {
    final v = values[_idx % values.length];
    _idx++;
    return v % max;
  }

  @override
  double nextDouble() => 0.5;

  @override
  bool nextBool() => false;
}

void main() {
  group('Scorecard layout matches Cuiabá sketch', () {
    test('Exact column and row placement for all 10 categories', () {
      expect((BozoCategory.as_.column, BozoCategory.as_.row), (0, 0));
      expect((BozoCategory.duque.column, BozoCategory.duque.row), (0, 1));
      expect((BozoCategory.terno.column, BozoCategory.terno.row), (0, 2));

      expect((BozoCategory.quadra.column, BozoCategory.quadra.row), (1, 0));
      expect((BozoCategory.quina.column, BozoCategory.quina.row), (1, 1));
      expect((BozoCategory.sena.column, BozoCategory.sena.row), (1, 2));

      expect((BozoCategory.fu.column, BozoCategory.fu.row), (2, 0));
      expect((BozoCategory.seguida.column, BozoCategory.seguida.row), (2, 1));
      expect((BozoCategory.quadrada.column, BozoCategory.quadrada.row), (2, 2));
      expect((BozoCategory.general.column, BozoCategory.general.row), (2, 3));
    });
  });

  group('Cuiabá short-scoring rules (pontuação curta)', () {
    test('Numeric categories sum matching dice', () {
      expect(BozoRules.calculateScore(BozoCategory.as_, [1, 1, 1, 4, 6], rollNumber: 2), 3);
      expect(BozoRules.calculateScore(BozoCategory.duque, [2, 2, 3, 5, 6], rollNumber: 2), 4);
      expect(BozoRules.calculateScore(BozoCategory.terno, [3, 3, 3, 3, 1], rollNumber: 3), 12);
      expect(BozoRules.calculateScore(BozoCategory.quadra, [4, 4, 2, 5, 6], rollNumber: 1), 8);
      expect(BozoRules.calculateScore(BozoCategory.quina, [5, 5, 5, 2, 1], rollNumber: 1), 15);
      expect(BozoRules.calculateScore(BozoCategory.sena, [6, 6, 6, 6, 6], rollNumber: 2), 30);
    });

    test('Fu scores 10 normal and 15 de boca', () {
      expect(BozoRules.calculateScore(BozoCategory.fu, [2, 2, 5, 5, 5], rollNumber: 2), 10);
      expect(BozoRules.calculateScore(BozoCategory.fu, [2, 2, 5, 5, 5], rollNumber: 1), 15);
      expect(BozoRules.calculateScore(BozoCategory.fu, [5, 5, 5, 5, 5], rollNumber: 1), 0);
    });

    test('Seguida scores 20 normal and 25 de boca for 1-5 and 2-6', () {
      expect(BozoRules.calculateScore(BozoCategory.seguida, [5, 2, 1, 4, 3], rollNumber: 3), 20);
      expect(BozoRules.calculateScore(BozoCategory.seguida, [6, 2, 5, 4, 3], rollNumber: 1), 25);
      expect(BozoRules.calculateScore(BozoCategory.seguida, [1, 2, 3, 4, 6], rollNumber: 1), 0);
    });

    test('Quadrada scores 30 normal and 35 de boca', () {
      expect(BozoRules.calculateScore(BozoCategory.quadrada, [4, 4, 4, 4, 1], rollNumber: 2), 30);
      expect(BozoRules.calculateScore(BozoCategory.quadrada, [4, 4, 4, 4, 1], rollNumber: 1), 35);
    });

    test('General scores 40 normal and detects General de boca on roll 1', () {
      expect(BozoRules.calculateScore(BozoCategory.general, [6, 6, 6, 6, 6], rollNumber: 2), 40);
      expect(BozoRules.isGeneralDeBoca([6, 6, 6, 6, 6], rollNumber: 1), isTrue);
      expect(BozoRules.isGeneralDeBoca([6, 6, 6, 6, 6], rollNumber: 2), isFalse);
    });

    test('Embaixo opposite face calculation', () {
      expect(BozoRules.oppositeFace(1), 6);
      expect(BozoRules.oppositeFace(2), 5);
      expect(BozoRules.oppositeFace(3), 4);
      expect(BozoRules.oppositeFace(4), 3);
      expect(BozoRules.oppositeFace(5), 2);
      expect(BozoRules.oppositeFace(6), 1);
    });

    test('Portuguese voice matching with strict vs relaxed mode', () {
      expect(BozoRules.matchesEmbaixoPhrase('EMBAIXO!', strict: true), isTrue);
      expect(BozoRules.matchesEmbaixoPhrase('vai em baixo', strict: true), isTrue);
      expect(BozoRules.matchesEmbaixoPhrase('por baixo agora', strict: true), isTrue);
      expect(BozoRules.matchesEmbaixoPhrase('fala baixo', strict: false), isTrue);
      expect(BozoRules.matchesEmbaixoPhrase('fala baixo', strict: true), isFalse);
      expect(BozoRules.matchesEmbaixoPhrase('joga os dados', strict: false), isFalse);
    });
  });

  group('BozoController Embaixo & false-positive undo flow', () {
    test('Voice Embaixo flips cup dice to opposite faces and undo restores top faces', () {
      // FixedRandom returns 0 -> face 1 for all 5 dice (opposite = 6!)
      final ctrl = BozoController(
        players: [
          PlayerState(id: 'p1', name: 'Maria', initial: 'M'),
          PlayerState(id: 'p2', name: 'André', initial: 'A'),
        ],
        mode: GameMode.playerVsPlayer,
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([0, 0, 0, 0, 0]),
      );
      addTearDown(ctrl.dispose);

      ctrl.startShaking();
      expect(ctrl.phase, TurnPhase.shaking);

      // Voice accidentally detects "embaixo"
      ctrl.simulateVoiceTranscript('embaixo');
      expect(ctrl.embaixoActive, isTrue);
      expect(ctrl.embaixoTriggeredByVoice, isTrue);

      ctrl.stopShakingAndSlam(allowQuickTapExtension: false);
      expect(ctrl.phase, TurnPhase.cupDown);

      ctrl.liftCup();
      expect(ctrl.phase, TurnPhase.revealed);
      // Because topFace is 1 and Embaixo is active, activeFaces are all 6!
      expect(ctrl.activeFaces, [6, 6, 6, 6, 6]);
      expect(ctrl.canUndoEmbaixo, isTrue);

      // Player taps "Não pedi" (false positive recovery after reveal)
      ctrl.undoEmbaixo(wasFalsePositive: true);
      expect(ctrl.embaixoActive, isFalse);
      expect(ctrl.falseEmbaixoDismissCount, 1);
      // Dice cleanly revert to top faces (1s)!
      expect(ctrl.activeFaces, [1, 1, 1, 1, 1]);
    });

    test('Embaixo roll 1 with three 3s flips to three 4s and scores 12 in Quadra after 3 rolls',
        () async {
      // Roll 1 raw topFaces (0-indexed nextInt + 1): [3, 3, 3, 1, 6]
      // Under Embaixo, those flip to activeFaces:    [4, 4, 4, 6, 1]
      // Roll 2 (2 dice): [2, 5] -> no 4s
      // Roll 3 (2 dice): [1, 6] -> no 4s
      final ctrl = BozoController(
        players: [
          PlayerState(id: 'p1', name: 'Maria', initial: 'M'),
          PlayerState(id: 'p2', name: 'André', initial: 'A'),
        ],
        mode: GameMode.playerVsPlayer,
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([2, 2, 2, 0, 5, 1, 4, 0, 5]),
      );
      addTearDown(ctrl.dispose);

      // Roll 1 with Embaixo
      ctrl.startShaking();
      ctrl.triggerEmbaixo(fromVoice: false);
      ctrl.stopShakingAndSlam(allowQuickTapExtension: false);
      ctrl.liftCup();

      // Immediately after liftCup, UI shows pre-flip top faces briefly
      expect(ctrl.showingPreFlipEmbaixo, isTrue);
      expect(ctrl.dice.map((d) => d.topFace).toList(), [3, 3, 3, 1, 6]);

      // Wait for the visible 180° flip to complete
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(ctrl.showingPreFlipEmbaixo, isFalse);
      expect(ctrl.activeFaces, [4, 4, 4, 6, 1]);
      expect(ctrl.currentScorePreviews[BozoCategory.quadra], 12);

      // Keep the three flipped Quadras (ids 0, 1, 2)
      ctrl.toggleKeepDie(0);
      ctrl.toggleKeepDie(1);
      ctrl.toggleKeepDie(2);

      // Roll 2 (normal, no 4s)
      ctrl.startShaking();
      ctrl.stopShakingAndSlam(allowQuickTapExtension: false);
      ctrl.liftCup();
      expect(ctrl.activeFaces, [4, 4, 4, 2, 5]);

      // Roll 3 (normal, no 4s)
      ctrl.startShaking();
      ctrl.stopShakingAndSlam(allowQuickTapExtension: false);
      ctrl.liftCup();
      expect(ctrl.activeFaces, [4, 4, 4, 1, 6]);
      expect(ctrl.currentScorePreviews[BozoCategory.quadra], 12);

      // Score Quadra -> earns 12 points (not 0!)
      ctrl.scoreCategory(BozoCategory.quadra);
      expect(ctrl.players[0].scores[BozoCategory.quadra]?.points, 12);
      expect(ctrl.players[0].scores[BozoCategory.quadra]?.scratched, isFalse);
    });

    test('undoEmbaixo reverts even dice kept on the same Embaixo roll', () async {
      final ctrl = BozoController(
        players: [
          PlayerState(id: 'p1', name: 'Maria', initial: 'M'),
          PlayerState(id: 'p2', name: 'André', initial: 'A'),
        ],
        mode: GameMode.playerVsPlayer,
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([2, 2, 2, 0, 5]), // topFaces: [3, 3, 3, 1, 6]
      );
      addTearDown(ctrl.dispose);

      ctrl.startShaking();
      ctrl.simulateVoiceTranscript('embaixo');
      ctrl.stopShakingAndSlam(allowQuickTapExtension: false);
      ctrl.liftCup();
      await Future<void>.delayed(const Duration(milliseconds: 700));

      expect(ctrl.activeFaces, [4, 4, 4, 6, 1]);
      ctrl.toggleKeepDie(0);
      ctrl.toggleKeepDie(1);

      // Undo Embaixo -> kept dice from this roll also revert to topFace (3s)
      ctrl.undoEmbaixo(wasFalsePositive: true);
      expect(ctrl.activeFaces, [3, 3, 3, 1, 6]);
    });

    test('General de boca wins match immediately', () {
      final ctrl = BozoController(
        players: [
          PlayerState(id: 'p1', name: 'Maria', initial: 'M'),
          PlayerState(id: 'p2', name: 'André', initial: 'A'),
        ],
        mode: GameMode.playerVsPlayer,
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([5, 5, 5, 5, 5]), // all 6s!
      );
      addTearDown(ctrl.dispose);

      ctrl.startShaking();
      ctrl.stopShakingAndSlam(allowQuickTapExtension: false);
      ctrl.liftCup();

      expect(ctrl.isCurrentRollGeneralDeBoca, isTrue);
      ctrl.claimGeneralDeBocaVictory();

      expect(ctrl.phase, TurnPhase.gameOver);
      expect(ctrl.wonByGeneralDeBoca, isTrue);
      expect(ctrl.winner?.initial, 'M');
    });

    test('autoSlamCup=true automatically slams and lifts cup, starts 2s cooldown, and resets cooldown when keeping a die',
        () async {
      final ctrl = BozoController(
        players: [
          PlayerState(id: 'p1', name: 'Maria', initial: 'M'),
          PlayerState(id: 'bot', name: 'Xômano', initial: 'X', isBot: true),
        ],
        mode: GameMode.playerVsBot,
        settings: const BozoSettings(autoSlamCup: true),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([0, 1, 2, 3, 4]),
      );
      addTearDown(ctrl.dispose);

      expect(ctrl.isShakeGestureCoolingDown, isFalse);
      ctrl.startShaking(
        allowAutoSlam: true,
        autoSlamDelay: const Duration(milliseconds: 80),
        autoLiftDelay: const Duration(milliseconds: 80),
      );
      expect(ctrl.phase, TurnPhase.shaking);

      // After shake delay + lift delay, cup automatically reveals dice!
      await Future<void>.delayed(const Duration(milliseconds: 240));
      expect(ctrl.phase, TurnPhase.revealed);
      expect(ctrl.isShakeGestureCoolingDown, isTrue);
      expect(ctrl.shakeCooldownSecondsRemaining, inInclusiveRange(1, 2));

      // Guarding any die immediately clears the 2s shake cooldown!
      ctrl.toggleKeepDie(0);
      expect(ctrl.isShakeGestureCoolingDown, isFalse);
      expect(ctrl.shakeCooldownSecondsRemaining, 0);
    });

    test('PlayerState.shortDisplayName keeps up to 7 chars and appends ellipsis above 7', () {
      expect(
        PlayerState(id: '1', name: 'Xômano', initial: 'X').shortDisplayName,
        'Xômano',
      );
      expect(
        PlayerState(id: '2', name: 'Marcelo', initial: 'M').shortDisplayName,
        'Marcelo',
      );
      expect(
        PlayerState(id: '3', name: 'Alexandre', initial: 'A').shortDisplayName,
        'Alexand…',
      );
      expect(
        PlayerState(id: '4', name: 'Carlos Eduardo', initial: 'C')
            .shortDisplayName,
        'Carlos…',
      );
      expect(
        PlayerState(id: '5', name: '   ', initial: 'm').shortDisplayName,
        'M',
      );
    });

    test('autoSlamCup=false keeps shaking until manual slam and stays in cupDown until manual lift', () async {
      final ctrl = BozoController(
        players: [
          PlayerState(id: 'p1', name: 'Maria', initial: 'M'),
          PlayerState(id: 'bot', name: 'Xômano', initial: 'X', isBot: true),
        ],
        mode: GameMode.playerVsBot,
        settings: const BozoSettings(autoSlamCup: false),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([0, 1, 2, 3, 4]),
      );
      addTearDown(ctrl.dispose);

      ctrl.startShaking(
        allowAutoSlam: true,
        autoSlamDelay: const Duration(milliseconds: 60),
        autoLiftDelay: const Duration(milliseconds: 60),
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(ctrl.phase, TurnPhase.shaking);

      ctrl.stopShakingAndSlam(
        allowQuickTapExtension: false,
        autoLiftDelay: const Duration(milliseconds: 60),
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));
      // Stays in cupDown waiting for manual lift!
      expect(ctrl.phase, TurnPhase.cupDown);
      expect(ctrl.isShakeGestureCoolingDown, isTrue);
    });
  });

  group('BozoBot strategic AI', () {
    test('Bot takes General de boca immediately on roll 1', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Bot', initial: 'B', isBot: true);
      final dice = List.generate(5, (i) => DieState(id: i, topFace: 4));

      final decision = botAi.decide(bot: bot, dice: dice, rollNumber: 1);
      expect(decision.shouldStopAndScore, isTrue);
      expect(decision.categoryToScore, BozoCategory.general);
    });

    test('Bot keeps 4-of-a-kind on roll 1 to chase General when Quadrada closed', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Bot', initial: 'B', isBot: true)
        ..scores[BozoCategory.quadrada] = const ScoreEntry(points: 30);
      final dice = const [
        DieState(id: 0, topFace: 6),
        DieState(id: 1, topFace: 6),
        DieState(id: 2, topFace: 6),
        DieState(id: 3, topFace: 6),
        DieState(id: 4, topFace: 2),
      ];

      final decision = botAi.decide(bot: bot, dice: dice, rollNumber: 1);
      expect(decision.shouldStopAndScore, isFalse);
      expect(decision.dieIdsToKeep, {0, 1, 2, 3});
    });

    test('Bot takes free shot at General on roll 2 when holding 4-of-a-kind and General is open', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Bot', initial: 'B', isBot: true);
      final dice = const [
        DieState(id: 0, topFace: 5),
        DieState(id: 1, topFace: 5),
        DieState(id: 2, topFace: 5),
        DieState(id: 3, topFace: 5),
        DieState(id: 4, topFace: 2),
      ];

      final decision = botAi.decide(bot: bot, dice: dice, rollNumber: 2);
      expect(decision.shouldStopAndScore, isFalse);
      expect(decision.dieIdsToKeep, {0, 1, 2, 3});
    });

    test('Cuiabá tactic: Bot marks 1 in Às instead of burning 2 Quadras (8 pts)', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Bot', initial: 'B', isBot: true);
      final opp = PlayerState(id: 'p1', name: 'Maria', initial: 'M');
      final dice = const [
        DieState(id: 0, topFace: 1),
        DieState(id: 1, topFace: 4),
        DieState(id: 2, topFace: 4),
        DieState(id: 3, topFace: 5),
        DieState(id: 4, topFace: 6),
      ];

      final decision = botAi.decide(
        bot: bot,
        opponents: [opp],
        dice: dice,
        rollNumber: 3,
      );
      expect(decision.shouldStopAndScore, isTrue);
      expect(decision.categoryToScore, BozoCategory.as_);
    });

    test('Cuiabá tactic: Bot cuts General instead of burning 10 in Quina or 12 in Sena when 1st col is closed', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Bot', initial: 'B', isBot: true)
        ..scores[BozoCategory.as_] = const ScoreEntry(points: 2)
        ..scores[BozoCategory.duque] = const ScoreEntry(points: 4)
        ..scores[BozoCategory.terno] = const ScoreEntry(points: 6);
      final oppScratchedGeneral = PlayerState(id: 'p1', name: 'Maria', initial: 'M')
        ..scores[BozoCategory.general] = const ScoreEntry(points: 0, scratched: true);

      // Only 2 Quinas (10) and 2 Senas (12), no special
      final dice = const [
        DieState(id: 0, topFace: 5),
        DieState(id: 1, topFace: 5),
        DieState(id: 2, topFace: 6),
        DieState(id: 3, topFace: 6),
        DieState(id: 4, topFace: 3),
      ];

      final decision = botAi.decide(
        bot: bot,
        opponents: [oppScratchedGeneral],
        dice: dice,
        rollNumber: 3,
      );
      expect(decision.shouldStopAndScore, isTrue);
      expect(decision.categoryToScore, BozoCategory.general);
    });

    test('Cuiabá tactic: Bot protects General (does NOT cut it) when opponent already scored General (40)', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Bot', initial: 'B', isBot: true)
        ..scores[BozoCategory.as_] = const ScoreEntry(points: 2)
        ..scores[BozoCategory.duque] = const ScoreEntry(points: 4)
        ..scores[BozoCategory.terno] = const ScoreEntry(points: 6);
      final oppHasGeneral = PlayerState(id: 'p1', name: 'Maria', initial: 'M')
        ..scores[BozoCategory.general] = const ScoreEntry(points: 40);

      final dice = const [
        DieState(id: 0, topFace: 5),
        DieState(id: 1, topFace: 5),
        DieState(id: 2, topFace: 6),
        DieState(id: 3, topFace: 6),
        DieState(id: 4, topFace: 3),
      ];

      final decision = botAi.decide(
        bot: bot,
        opponents: [oppHasGeneral],
        dice: dice,
        rollNumber: 3,
      );
      expect(decision.shouldStopAndScore, isTrue);
      expect(decision.categoryToScore, isNot(BozoCategory.general));
      expect(decision.categoryToScore, BozoCategory.quina);
    });

    test('Cuiabá tactic: Bot ignores weak pair of 1s when Quadrada & General are already closed', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Xômano', initial: 'X', isBot: true)
        ..scores[BozoCategory.quadrada] = const ScoreEntry(points: 30)
        ..scores[BozoCategory.general] = const ScoreEntry(points: 0, scratched: true)
        ..scores[BozoCategory.fu] = const ScoreEntry(points: 10);
      final dice = const [
        DieState(id: 0, topFace: 1),
        DieState(id: 1, topFace: 1),
        DieState(id: 2, topFace: 3),
        DieState(id: 3, topFace: 4),
        DieState(id: 4, topFace: 6),
      ];

      final decision = botAi.decide(bot: bot, dice: dice, rollNumber: 1);
      expect(decision.shouldStopAndScore, isFalse);
      // Should NOT lock the weak pair of 1s!
      expect(decision.dieIdsToKeep.contains(0), isFalse);
      expect(decision.dieIdsToKeep.contains(1), isFalse);
    });

    test('Regression: Bot prioritizes open 2nd-column pairs (Sena/Quina/Quadra) over gutshot Seguida on Roll 1', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Xômano', initial: 'X', isBot: true);

      // Pair of open Senas + gutshot 2-3-4-6
      final diceSena = const [
        DieState(id: 0, topFace: 6),
        DieState(id: 1, topFace: 6),
        DieState(id: 2, topFace: 4),
        DieState(id: 3, topFace: 3),
        DieState(id: 4, topFace: 2),
      ];
      final dSena = botAi.decide(bot: bot, dice: diceSena, rollNumber: 1);
      expect(dSena.shouldStopAndScore, isFalse);
      expect(dSena.dieIdsToKeep, {0, 1});

      // Pair of open Quinas + gutshot 1-3-4-5
      final diceQuina = const [
        DieState(id: 0, topFace: 5),
        DieState(id: 1, topFace: 5),
        DieState(id: 2, topFace: 4),
        DieState(id: 3, topFace: 3),
        DieState(id: 4, topFace: 1),
      ];
      final dQuina = botAi.decide(bot: bot, dice: diceQuina, rollNumber: 1);
      expect(dQuina.shouldStopAndScore, isFalse);
      expect(dQuina.dieIdsToKeep, {0, 1});

      // Pair of open Quadras + gutshot 2-3-4-6
      final diceQuadra = const [
        DieState(id: 0, topFace: 4),
        DieState(id: 1, topFace: 4),
        DieState(id: 2, topFace: 6),
        DieState(id: 3, topFace: 3),
        DieState(id: 4, topFace: 2),
      ];
      final dQuadra = botAi.decide(bot: bot, dice: diceQuadra, rollNumber: 1);
      expect(dQuadra.shouldStopAndScore, isFalse);
      expect(dQuadra.dieIdsToKeep, {0, 1});
    });

    test('Regression: Roll 2 with [1,2,3,5,6] (kept 1,2,3,5 + rolled 6) does NOT swap 1 for 6 when Às is open', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Xômano', initial: 'X', isBot: true);
      final dice = const [
        DieState(id: 0, topFace: 1, kept: true),
        DieState(id: 1, topFace: 2, kept: true),
        DieState(id: 2, topFace: 3, kept: true),
        DieState(id: 3, topFace: 5, kept: true),
        DieState(id: 4, topFace: 6, kept: false),
      ];

      final decision = botAi.decide(bot: bot, dice: dice, rollNumber: 2);
      expect(decision.shouldStopAndScore, isFalse);
      // Must preserve {1, 2, 3, 5} so a miss still scores 1 in Às instead of scratching!
      expect(decision.dieIdsToKeep, {0, 1, 2, 3});
    });

    test('Regression: Bot needing ONLY Seguida with [6, 6, 3, 4, 2] keeps distinct {6,3,4,2}, NOT pair of 6s', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Xômano', initial: 'X', isBot: true);
      // Fill every category EXCEPT Seguida
      for (final cat in BozoCategory.values) {
        if (cat != BozoCategory.seguida) {
          bot.scores[cat] = const ScoreEntry(points: 10);
        }
      }
      final dice = const [
        DieState(id: 0, topFace: 6),
        DieState(id: 1, topFace: 6),
        DieState(id: 2, topFace: 3),
        DieState(id: 3, topFace: 4),
        DieState(id: 4, topFace: 2),
      ];

      final decision = botAi.decide(bot: bot, dice: dice, rollNumber: 1);
      expect(decision.shouldStopAndScore, isFalse);
      // Must keep 4 distinct straight dice (one 6, plus 3, 4, 2) and reroll the duplicate 6!
      final keptFaces = dice
          .where((d) => decision.dieIdsToKeep.contains(d.id))
          .map((d) => d.activeFace)
          .toList();
      expect(keptFaces.length, 4);
      expect(keptFaces.toSet(), {2, 3, 4, 6});
    });

    test('Regression: Bot needing ONLY Seguida with [6, 6, 3, 4, 1] keeps optimal interior {3,4}, NEVER pair of 6s', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Xômano', initial: 'X', isBot: true);
      for (final cat in BozoCategory.values) {
        if (cat != BozoCategory.seguida) {
          bot.scores[cat] = const ScoreEntry(points: 10);
        }
      }
      final dice = const [
        DieState(id: 0, topFace: 6),
        DieState(id: 1, topFace: 6),
        DieState(id: 2, topFace: 3),
        DieState(id: 3, topFace: 4),
        DieState(id: 4, topFace: 1),
      ];

      final decision = botAi.decide(bot: bot, dice: dice, rollNumber: 1);
      expect(decision.shouldStopAndScore, isFalse);
      final keptFaces = dice
          .where((d) => decision.dieIdsToKeep.contains(d.id))
          .map((d) => d.activeFace)
          .toList();
      // Keeping interior {3, 4} maximizes exact 2-roll Seguida probability (keeps both 1-5 and 2-6 alive!)
      expect(keptFaces.toSet(), {3, 4});
      expect(keptFaces.length, 2); // strictly distinct, never two 6s!
    });

    test('Regression: Bot never keeps triple 6s when Sena, Quadrada, General, and Fu are all closed', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Xômano', initial: 'X', isBot: true)
        ..scores[BozoCategory.sena] = const ScoreEntry(points: 24)
        ..scores[BozoCategory.quadrada] = const ScoreEntry(points: 30)
        ..scores[BozoCategory.general] = const ScoreEntry(points: 0, scratched: true)
        ..scores[BozoCategory.fu] = const ScoreEntry(points: 10);
      // Remaining open: Às, Duque, Terno, Quadra, Quina, Seguida
      final dice = const [
        DieState(id: 0, topFace: 6),
        DieState(id: 1, topFace: 6),
        DieState(id: 2, topFace: 6),
        DieState(id: 3, topFace: 3),
        DieState(id: 4, topFace: 4),
      ];

      final decision = botAi.decide(bot: bot, dice: dice, rollNumber: 1);
      expect(decision.shouldStopAndScore, isFalse);
      final keptFaces = dice
          .where((d) => decision.dieIdsToKeep.contains(d.id))
          .map((d) => d.activeFace)
          .toList();
      // Must NOT keep any closed 6s; keeps interior {3, 4} for open Seguida/Terno/Quadra!
      expect(keptFaces.contains(6), isFalse);
      expect(keptFaces.toSet(), {3, 4});
    });

    test('Projected-score General rule: Bot cuts General instead of marking 5 in Quina when still holding Sena/Quadrada potential', () {
      final botAi = BozoBot(random: Random(7));
      // Bot has 60 pts with Quina, Sena, Quadrada, General open (4 turns left)
      // Opponent has 85 pts (raw diff = -25!) with Seguida, Sena, General open
      final bot = PlayerState(id: 'b', name: 'Bot', initial: 'B', isBot: true)
        ..scores[BozoCategory.as_] = const ScoreEntry(points: 1)
        ..scores[BozoCategory.duque] = const ScoreEntry(points: 6)
        ..scores[BozoCategory.terno] = const ScoreEntry(points: 9)
        ..scores[BozoCategory.quadra] = const ScoreEntry(points: 8)
        ..scores[BozoCategory.fu] = const ScoreEntry(points: 10)
        ..scores[BozoCategory.seguida] = const ScoreEntry(points: 20); // total 54
      final opp = PlayerState(id: 'p1', name: 'Dilmara', initial: 'D')
        ..scores[BozoCategory.as_] = const ScoreEntry(points: 2)
        ..scores[BozoCategory.duque] = const ScoreEntry(points: 8)
        ..scores[BozoCategory.terno] = const ScoreEntry(points: 12)
        ..scores[BozoCategory.quadra] = const ScoreEntry(points: 8)
        ..scores[BozoCategory.quina] = const ScoreEntry(points: 15)
        ..scores[BozoCategory.fu] = const ScoreEntry(points: 10)
        ..scores[BozoCategory.quadrada] = const ScoreEntry(points: 30); // total 85

      // Roll 3 gives only 1 Quina (5) and 1 Sena (6)
      final dice = const [
        DieState(id: 0, topFace: 5),
        DieState(id: 1, topFace: 6),
        DieState(id: 2, topFace: 2),
        DieState(id: 3, topFace: 2),
        DieState(id: 4, topFace: 3),
      ];

      final decision = botAi.decide(
        bot: bot,
        opponents: [opp],
        dice: dice,
        rollNumber: 3,
      );
      expect(decision.shouldStopAndScore, isTrue);
      // Must cut General instead of burning 5 in Quina or 6 in Sena!
      expect(decision.categoryToScore, BozoCategory.general);
    });

    test('First 4 rounds: with 4 Senas on Roll 1, Bot keeps the 4 Senas instead of burning Quadrada de boca', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Bot', initial: 'B', isBot: true);
      final dice = const [
        DieState(id: 0, topFace: 6),
        DieState(id: 1, topFace: 6),
        DieState(id: 2, topFace: 6),
        DieState(id: 3, topFace: 6),
        DieState(id: 4, topFace: 2),
      ];

      final decision = botAi.decide(bot: bot, dice: dice, rollNumber: 1);
      expect(decision.shouldStopAndScore, isFalse);
      expect(decision.dieIdsToKeep, {0, 1, 2, 3});
    });

    test('First 4 rounds: after Roll 3 with 4 Senas, Bot scores 24 in Sena instead of Quadrada (30)', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Bot', initial: 'B', isBot: true)
        ..scores[BozoCategory.fu] = const ScoreEntry(points: 10)
        ..scores[BozoCategory.as_] = const ScoreEntry(points: 2); // Round 3 (turnsPlayed = 2 < 4)
      final dice = const [
        DieState(id: 0, topFace: 6),
        DieState(id: 1, topFace: 6),
        DieState(id: 2, topFace: 6),
        DieState(id: 3, topFace: 6),
        DieState(id: 4, topFace: 2),
      ];

      final decision = botAi.decide(bot: bot, dice: dice, rollNumber: 3);
      expect(decision.shouldStopAndScore, isTrue);
      expect(decision.categoryToScore, BozoCategory.sena);
    });

    test('First 4 rounds: after Roll 3 with 4 low dice (four 2s), Bot still scores Quadrada (30)', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Bot', initial: 'B', isBot: true);
      final dice = const [
        DieState(id: 0, topFace: 2),
        DieState(id: 1, topFace: 2),
        DieState(id: 2, topFace: 2),
        DieState(id: 3, topFace: 2),
        DieState(id: 4, topFace: 5),
      ];

      final decision = botAi.decide(bot: bot, dice: dice, rollNumber: 3);
      expect(decision.shouldStopAndScore, isTrue);
      expect(decision.categoryToScore, BozoCategory.quadrada);
    });

    test('Round 5+: after Roll 3 with 4 Senas, Bot takes Quadrada (30)', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Bot', initial: 'B', isBot: true)
        ..scores[BozoCategory.as_] = const ScoreEntry(points: 2)
        ..scores[BozoCategory.duque] = const ScoreEntry(points: 4)
        ..scores[BozoCategory.terno] = const ScoreEntry(points: 9)
        ..scores[BozoCategory.fu] = const ScoreEntry(points: 10); // turnsPlayed = 4 (Round 5)
      final dice = const [
        DieState(id: 0, topFace: 6),
        DieState(id: 1, topFace: 6),
        DieState(id: 2, topFace: 6),
        DieState(id: 3, topFace: 6),
        DieState(id: 4, topFace: 2),
      ];

      final decision = botAi.decide(bot: bot, dice: dice, rollNumber: 3);
      expect(decision.shouldStopAndScore, isTrue);
      expect(decision.categoryToScore, BozoCategory.quadrada);
    });
  });

  group('Doubles mode (2 human teams, provisional scoring)', () {
    List<PlayerState> twoTeams() => [
          PlayerState(
            id: 'team_1',
            name: 'Dupla 1',
            initial: 'D1',
            memberNames: const ['Marcelo', 'André'],
          ),
          PlayerState(
            id: 'team_2',
            name: 'Dupla 2',
            initial: 'D2',
            memberNames: const ['João', 'Pedro'],
          ),
        ];

    void rollAndLift(BozoController ctrl) {
      ctrl.startShaking();
      ctrl.stopShakingAndSlam(allowQuickTapExtension: false);
      ctrl.liftCup();
    }

    test('Rejects bot participation in doubles mode', () {
      expect(
        () => BozoController(
          players: [
            PlayerState(
              id: 't1',
              name: 'Dupla 1',
              initial: 'D1',
              memberNames: const ['A', 'B'],
            ),
            PlayerState(
              id: 't2',
              name: 'Xômano',
              initial: 'X',
              isBot: true,
              memberNames: const ['Xômano', 'Bot'],
            ),
          ],
          mode: GameMode.doubles,
          sound: SilentSoundBackend(),
          voice: NoopVoiceEmbaixoBackend(),
        ),
        throwsAssertionError,
      );
    });

    test('2nd partner choosing a DIFFERENT cell commits 2nd score and discards provisional', () {
      // Roll 1 (P1 Marcelo): [6, 6, 6, 1, 2] -> 18 in Sena (provisional)
      // Roll 1 (P2 André):   [1, 2, 3, 4, 5] -> 25 in Seguida de boca
      final ctrl = BozoController(
        players: twoTeams(),
        mode: GameMode.doubles,
        settings: const BozoSettings(autoSlamCup: false),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([5, 5, 5, 0, 1, 0, 1, 2, 3, 4]),
      );
      addTearDown(ctrl.dispose);

      expect(ctrl.activeRollerName, 'Marcelo');
      expect(ctrl.currentTeamMemberIndex, 0);

      rollAndLift(ctrl);
      ctrl.scoreCategory(BozoCategory.sena); // Provisional 18 in Sena

      // Still Dupla 1, now André (member 1), Sena NOT permanently filled yet!
      expect(ctrl.currentPlayerIndex, 0);
      expect(ctrl.currentTeamMemberIndex, 1);
      expect(ctrl.activeRollerName, 'André');
      expect(ctrl.currentPlayer.isFilled(BozoCategory.sena), isFalse);
      expect(ctrl.provisionalScore?.category, BozoCategory.sena);
      expect(ctrl.provisionalScore?.entry.points, 18);

      // André rolls Seguida de boca (25) and selects Seguida -> discards provisional Sena!
      rollAndLift(ctrl);
      ctrl.scoreCategory(BozoCategory.seguida);

      expect(ctrl.players[0].isFilled(BozoCategory.sena), isFalse);
      expect(ctrl.players[0].scores[BozoCategory.seguida]?.points, 25);
      expect(ctrl.players[0].scores[BozoCategory.seguida]?.deBoca, isTrue);
      expect(ctrl.provisionalScore, isNull);
      expect(ctrl.currentPlayerIndex, 1); // Now Dupla 2!
      expect(ctrl.currentTeamMemberIndex, 0);
      expect(ctrl.activeRollerName, 'João');
    });

    test('2nd partner selecting the SAME cell keeps higher score (provisional wins when higher)', () {
      // P1 Marcelo: [6, 6, 6, 6, 1] -> 24 in Sena (provisional)
      // P2 André:   [6, 1, 2, 3, 4] -> 6 in Sena
      final ctrl = BozoController(
        players: twoTeams(),
        mode: GameMode.doubles,
        settings: const BozoSettings(autoSlamCup: false),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([5, 5, 5, 5, 0, 5, 0, 1, 2, 3]),
      );
      addTearDown(ctrl.dispose);

      rollAndLift(ctrl);
      ctrl.scoreCategory(BozoCategory.sena); // Provisional 24

      rollAndLift(ctrl);
      ctrl.scoreCategory(BozoCategory.sena); // Selects same cell -> 24 > 6!

      expect(ctrl.players[0].scores[BozoCategory.sena]?.points, 24);
      expect(ctrl.provisionalScore, isNull);
      expect(ctrl.currentPlayerIndex, 1);
    });

    test('2nd partner selecting the SAME cell keeps higher score (2nd player beats provisional)', () {
      // P1 Marcelo: [1, 2, 3, 4, 6] -> provisional scratch (0) in Seguida
      // P2 André:   [2, 3, 4, 5, 6] -> 25 de boca in Seguida
      final ctrl = BozoController(
        players: twoTeams(),
        mode: GameMode.doubles,
        settings: const BozoSettings(autoSlamCup: false),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([0, 1, 2, 3, 5, 1, 2, 3, 4, 5]),
      );
      addTearDown(ctrl.dispose);

      rollAndLift(ctrl);
      ctrl.scoreCategory(BozoCategory.seguida); // Provisional scratch (X)
      expect(ctrl.provisionalScore?.entry.scratched, isTrue);

      rollAndLift(ctrl);
      ctrl.scoreCategory(BozoCategory.seguida); // Beats scratch with 25 de boca!

      expect(ctrl.players[0].scores[BozoCategory.seguida]?.points, 25);
      expect(ctrl.players[0].scores[BozoCategory.seguida]?.scratched, isFalse);
      expect(ctrl.players[0].scores[BozoCategory.seguida]?.deBoca, isTrue);
      expect(ctrl.currentPlayerIndex, 1);
    });

    test('acceptProvisionalScore allows 2nd partner to confirm provisional before rolling', () {
      // P1 Marcelo: [4, 4, 4, 4, 2] -> 35 Quadrada de boca
      final ctrl = BozoController(
        players: twoTeams(),
        mode: GameMode.doubles,
        settings: const BozoSettings(autoSlamCup: false),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([3, 3, 3, 3, 1]),
      );
      addTearDown(ctrl.dispose);

      rollAndLift(ctrl);
      ctrl.scoreCategory(BozoCategory.quadrada); // Provisional 35

      expect(ctrl.phase, TurnPhase.readyToShake);
      ctrl.acceptProvisionalScore();

      expect(ctrl.players[0].scores[BozoCategory.quadrada]?.points, 35);
      expect(ctrl.provisionalScore, isNull);
      expect(ctrl.currentPlayerIndex, 1);
    });
  });

  group('Optional house rules: strict 4-face Quadrada & full-cup de boca', () {
    void rollAndLift(BozoController ctrl) {
      ctrl.startShaking();
      ctrl.stopShakingAndSlam(allowQuickTapExtension: false);
      ctrl.liftCup();
    }

    test('strictQuadradaExactlyFour rejects 5-of-a-kind as Quadrada and allows re-rolling 1 die', () {
      expect(
        BozoRules.isQuadrada([6, 6, 6, 6, 6], strictExactlyFour: false),
        isTrue,
      );
      expect(
        BozoRules.isQuadrada([6, 6, 6, 6, 6], strictExactlyFour: true),
        isFalse,
      );
      expect(
        BozoRules.isQuadrada([6, 6, 6, 6, 5], strictExactlyFour: true),
        isTrue,
      );

      // General already scratched; Roll 1 gives five 6s, player keeps 4 and re-rolls 1 -> gets 2 -> 30 pts!
      final p1 = PlayerState(id: 'p1', name: 'Marcelo', initial: 'M')
        ..scores[BozoCategory.general] =
            const ScoreEntry(points: 0, scratched: true);
      final p2 = PlayerState(id: 'p2', name: 'André', initial: 'A');

      final ctrl = BozoController(
        players: [p1, p2],
        mode: GameMode.playerVsPlayer,
        settings: const BozoSettings(
          autoSlamCup: false,
          strictQuadradaExactlyFour: true,
        ),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([5, 5, 5, 5, 5, 1]), // R1: five 6s; R2 (1 die): face 2
      );
      addTearDown(ctrl.dispose);

      rollAndLift(ctrl);
      // General is already scratched -> NO General de boca auto-win!
      expect(ctrl.isCurrentRollGeneralDeBoca, isFalse);
      // 5 identical faces do NOT qualify for Quadrada under strict rule
      expect(ctrl.currentScorePreviews[BozoCategory.quadrada], 0);

      // Keep 4 dice (ids 0..3), leave die 4 in cup, roll again
      for (var id = 0; id < 4; id++) {
        ctrl.toggleKeepDie(id);
      }
      rollAndLift(ctrl);
      expect(ctrl.activeFaces, [6, 6, 6, 6, 2]);
      expect(ctrl.currentScorePreviews[BozoCategory.quadrada], 30);
    });

    test('deBocaOnAnyFullCupRoll grants de boca on Roll 2/3 when all 5 dice are in cup, not when keeping dice', () {
      // Roll 1: [1, 1, 2, 4, 6] (miss)
      // Roll 2 (all 5 in cup): [1, 2, 3, 4, 5] -> 25 Seguida de boca!
      final ctrl = BozoController(
        players: [
          PlayerState(id: 'p1', name: 'Marcelo', initial: 'M'),
          PlayerState(id: 'p2', name: 'André', initial: 'A'),
        ],
        mode: GameMode.playerVsPlayer,
        settings: const BozoSettings(
          autoSlamCup: false,
          deBocaOnAnyFullCupRoll: true,
        ),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([0, 0, 1, 3, 5, 0, 1, 2, 3, 4]),
      );
      addTearDown(ctrl.dispose);

      rollAndLift(ctrl);
      expect(ctrl.rollNumber, 1);
      expect(ctrl.isCurrentRollDeBocaEligible, isTrue);

      // Keep 0 dice -> shake all 5 dice on Roll 2!
      rollAndLift(ctrl);
      expect(ctrl.rollNumber, 2);
      expect(ctrl.isCurrentRollDeBocaEligible, isTrue);
      expect(ctrl.currentScorePreviews[BozoCategory.seguida], 25);

      ctrl.scoreCategory(BozoCategory.seguida);
      expect(ctrl.players[0].scores[BozoCategory.seguida]?.points, 25);
      expect(ctrl.players[0].scores[BozoCategory.seguida]?.deBoca, isTrue);
    });

    test('deBocaOnAnyFullCupRoll does NOT grant de boca on Roll 2 if any die was kept', () {
      // Roll 1: [1, 2, 3, 4, 6]; keep 1..4; Roll 2 (1 die): 5 -> Seguida = 20 (NOT 25!)
      final ctrl = BozoController(
        players: [
          PlayerState(id: 'p1', name: 'Marcelo', initial: 'M'),
          PlayerState(id: 'p2', name: 'André', initial: 'A'),
        ],
        mode: GameMode.playerVsPlayer,
        settings: const BozoSettings(
          autoSlamCup: false,
          deBocaOnAnyFullCupRoll: true,
        ),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([0, 1, 2, 3, 5, 4]),
      );
      addTearDown(ctrl.dispose);

      rollAndLift(ctrl);
      for (var id = 0; id < 4; id++) {
        ctrl.toggleKeepDie(id);
      }
      rollAndLift(ctrl);
      expect(ctrl.rollNumber, 2);
      expect(ctrl.isCurrentRollDeBocaEligible, isFalse);
      expect(ctrl.currentScorePreviews[BozoCategory.seguida], 20);
    });

    test('General de boca on Roll 3 (full cup) wins ONLY if General is open; ignored if General closed/scratched', () {
      // Case A: General OPEN -> Roll 3 with all 5 in cup lands five 3s -> instant win!
      final openCtrl = BozoController(
        players: [
          PlayerState(id: 'p1', name: 'Marcelo', initial: 'M'),
          PlayerState(id: 'p2', name: 'André', initial: 'A'),
        ],
        mode: GameMode.playerVsPlayer,
        settings: const BozoSettings(
          autoSlamCup: false,
          deBocaOnAnyFullCupRoll: true,
        ),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([
          0, 1, 2, 4, 5, // R1
          0, 1, 2, 4, 5, // R2 (all 5 in cup)
          2, 2, 2, 2, 2, // R3 (all 5 in cup -> General de boca!)
        ]),
      );
      addTearDown(openCtrl.dispose);

      rollAndLift(openCtrl);
      rollAndLift(openCtrl);
      rollAndLift(openCtrl);
      expect(openCtrl.rollNumber, 3);
      expect(openCtrl.isCurrentRollGeneralDeBoca, isTrue);

      // Case B: General already SCORED (40) -> five 3s on Roll 1 is NOT instant win!
      final scoredGenP1 = PlayerState(id: 'p1', name: 'Marcelo', initial: 'M')
        ..scores[BozoCategory.general] = const ScoreEntry(points: 40);
      final closedCtrl = BozoController(
        players: [
          scoredGenP1,
          PlayerState(id: 'p2', name: 'André', initial: 'A'),
        ],
        mode: GameMode.playerVsPlayer,
        settings: const BozoSettings(
          autoSlamCup: false,
          deBocaOnAnyFullCupRoll: true,
        ),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([2, 2, 2, 2, 2]),
      );
      addTearDown(closedCtrl.dispose);

      rollAndLift(closedCtrl);
      expect(closedCtrl.isCurrentRollGeneralDeBoca, isFalse);
    });

    test('Bot with strictQuadradaExactlyFour returns 1 die from five-of-a-kind to make Quadrada', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Xômano', initial: 'X', isBot: true)
        ..scores[BozoCategory.general] =
            const ScoreEntry(points: 0, scratched: true)
        ..scores[BozoCategory.duque] = const ScoreEntry(points: 4);
      final dice = const [
        DieState(id: 0, topFace: 2),
        DieState(id: 1, topFace: 2),
        DieState(id: 2, topFace: 2),
        DieState(id: 3, topFace: 2),
        DieState(id: 4, topFace: 2),
      ];

      final decision = botAi.decide(
        bot: bot,
        dice: dice,
        rollNumber: 1,
        strictQuadradaExactlyFour: true,
      );
      expect(decision.shouldStopAndScore, isFalse);
      expect(decision.dieIdsToKeep.length, 4);
    });

    test('Bot NEVER uses full-cup de boca chase during first 7 rounds (turnsPlayed < 7)', () {
      final botAi = BozoBot(random: Random(7));
      // Round 7 (turnsPlayed = 6): General, Seguida, Quadrada, Sena still open; trailing badly
      final bot = PlayerState(id: 'b', name: 'Xômano', initial: 'X', isBot: true)
        ..scores[BozoCategory.as_] = const ScoreEntry(points: 0, scratched: true)
        ..scores[BozoCategory.duque] = const ScoreEntry(points: 0, scratched: true)
        ..scores[BozoCategory.terno] = const ScoreEntry(points: 0, scratched: true)
        ..scores[BozoCategory.quadra] = const ScoreEntry(points: 0, scratched: true)
        ..scores[BozoCategory.quina] = const ScoreEntry(points: 0, scratched: true)
        ..scores[BozoCategory.fu] = const ScoreEntry(points: 0, scratched: true);
      final opp = PlayerState(id: 'h', name: 'Marcelo', initial: 'M')
        ..scores[BozoCategory.as_] = const ScoreEntry(points: 4)
        ..scores[BozoCategory.duque] = const ScoreEntry(points: 8)
        ..scores[BozoCategory.terno] = const ScoreEntry(points: 12)
        ..scores[BozoCategory.quadra] = const ScoreEntry(points: 16)
        ..scores[BozoCategory.quina] = const ScoreEntry(points: 20)
        ..scores[BozoCategory.sena] = const ScoreEntry(points: 24)
        ..scores[BozoCategory.fu] = const ScoreEntry(points: 15, deBoca: true)
        ..scores[BozoCategory.seguida] = const ScoreEntry(points: 25, deBoca: true)
        ..scores[BozoCategory.quadrada] = const ScoreEntry(points: 35, deBoca: true)
        ..scores[BozoCategory.general] = const ScoreEntry(points: 40);

      final dice = const [
        DieState(id: 0, topFace: 1),
        DieState(id: 1, topFace: 2),
        DieState(id: 2, topFace: 3),
        DieState(id: 3, topFace: 4),
        DieState(id: 4, topFace: 6),
      ];

      final decision = botAi.decide(
        bot: bot,
        dice: dice,
        rollNumber: 1,
        opponents: [opp],
        deBocaOnAnyFullCupRoll: true,
      );
      expect(decision.shouldStopAndScore, isFalse);
      // Must keep at least 1 die (NEVER empty keep / 5-in-cup de boca chase in rounds 1..7)
      expect(decision.dieIdsToKeep, isNotEmpty);
    });

    test('Bot uses full-cup de boca comeback on Round 10 ONLY when normal score loses and de boca wins', () {
      final botAi = BozoBot(random: Random(7));

      // Helper to build a 9-turn scorecard with only Seguida open
      PlayerState makeBotWithOnlySeguida(int currentTotal) {
        final p = PlayerState(id: 'b', name: 'Xômano', initial: 'X', isBot: true);
        // Distribute currentTotal into filled categories (leaving Seguida open)
        p.scores[BozoCategory.sena] = ScoreEntry(points: currentTotal);
        for (final c in BozoCategory.values) {
          if (c == BozoCategory.seguida || c == BozoCategory.sena) continue;
          p.scores[c] = const ScoreEntry(points: 0, scratched: true);
        }
        return p;
      }

      PlayerState makeFinishedOpp(int total) {
        final p = PlayerState(id: 'h', name: 'Marcelo', initial: 'M');
        p.scores[BozoCategory.sena] = ScoreEntry(points: total);
        for (final c in BozoCategory.values) {
          if (c == BozoCategory.sena) continue;
          p.scores[c] = const ScoreEntry(points: 0, scratched: true);
        }
        return p;
      }

      final dice = const [
        DieState(id: 0, topFace: 1),
        DieState(id: 1, topFace: 2),
        DieState(id: 2, topFace: 3),
        DieState(id: 3, topFace: 4),
        DieState(id: 4, topFace: 6),
      ];

      // Case 1: Bot=88, Opp=110 -> normal Seguida (20 -> 108) LOSES, de boca (25 -> 113) WINS!
      final desperateDecision = botAi.decide(
        bot: makeBotWithOnlySeguida(88),
        dice: dice,
        rollNumber: 1,
        opponents: [makeFinishedOpp(110)],
        deBocaOnAnyFullCupRoll: true,
      );
      expect(desperateDecision.shouldStopAndScore, isFalse);
      expect(desperateDecision.dieIdsToKeep, isEmpty); // Throws all 5 back in cup!

      // Case 2: Bot=92, Opp=110 -> normal Seguida (20 -> 112) ALREADY WINS -> do NOT gamble!
      final normalWinDecision = botAi.decide(
        bot: makeBotWithOnlySeguida(92),
        dice: dice,
        rollNumber: 1,
        opponents: [makeFinishedOpp(110)],
        deBocaOnAnyFullCupRoll: true,
      );
      expect(normalWinDecision.shouldStopAndScore, isFalse);
      expect(normalWinDecision.dieIdsToKeep, {0, 1, 2, 3}); // Keeps 1-2-3-4!
    });

    test('Bot chases General de boca on Round 10 when General is open and only instant win saves match', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Xômano', initial: 'X', isBot: true);
      bot.scores[BozoCategory.sena] = const ScoreEntry(points: 60);
      for (final c in BozoCategory.values) {
        if (c == BozoCategory.general || c == BozoCategory.sena) continue;
        bot.scores[c] = const ScoreEntry(points: 0, scratched: true);
      }
      final opp = PlayerState(id: 'h', name: 'Marcelo', initial: 'M');
      opp.scores[BozoCategory.sena] = const ScoreEntry(points: 120);
      for (final c in BozoCategory.values) {
        if (c == BozoCategory.sena) continue;
        opp.scores[c] = const ScoreEntry(points: 0, scratched: true);
      }

      // Even with four 6s, normal General (60+40=100) still loses to 120 -> must throw all 5 for General de boca!
      final dice = const [
        DieState(id: 0, topFace: 6),
        DieState(id: 1, topFace: 6),
        DieState(id: 2, topFace: 6),
        DieState(id: 3, topFace: 6),
        DieState(id: 4, topFace: 2),
      ];

      final decision = botAi.decide(
        bot: bot,
        dice: dice,
        rollNumber: 1,
        opponents: [opp],
        deBocaOnAnyFullCupRoll: true,
      );
      expect(decision.shouldStopAndScore, isFalse);
      expect(decision.dieIdsToKeep, isEmpty);
    });
  });

  group('Doubles display names (A/B & winner names) and 3-Generals automatic victory', () {
    void rollAndLift(BozoController ctrl) {
      ctrl.startShaking();
      ctrl.stopShakingAndSlam(allowQuickTapExtension: false);
      ctrl.liftCup();
    }

    test('Doubles team without custom name formats as A/B and announces both player names on victory', () {
      final unnamedTeam = PlayerState(
        id: 't1',
        name: '',
        initial: 'M',
        memberNames: const ['Marcelo', 'André'],
      );
      expect(unnamedTeam.shortDisplayName, 'M/A');
      expect(unnamedTeam.winnerDisplayName, 'Marcelo e André');

      final namedTeam = PlayerState(
        id: 't2',
        name: 'Cuiabá',
        initial: 'C',
        memberNames: const ['João', 'Pedro'],
      );
      expect(namedTeam.shortDisplayName, 'Cuiabá');
      expect(namedTeam.winnerDisplayName, 'João e Pedro');
      expect(PlayerState.formatTeamInitials('ana', 'bruno'), 'A/B');
    });

    test('BozoRules.hasThreeGeneralsVictory requires General (40) + at least 2 numeric Generals (1..6)', () {
      // 1) General (40) + Sena (30) + Duque (10) -> TRUE!
      final valid = PlayerState(id: 'p1', name: 'Marcelo', initial: 'M')
        ..scores[BozoCategory.general] = const ScoreEntry(points: 40)
        ..scores[BozoCategory.sena] = const ScoreEntry(points: 30)
        ..scores[BozoCategory.duque] = const ScoreEntry(points: 10);
      expect(BozoRules.hasThreeGeneralsVictory(valid), isTrue);

      // 2) General (40) + Sena (30) + Quadra (16 = only 4 fours) -> FALSE!
      final onlyTwo = PlayerState(id: 'p2', name: 'Marcelo', initial: 'M')
        ..scores[BozoCategory.general] = const ScoreEntry(points: 40)
        ..scores[BozoCategory.sena] = const ScoreEntry(points: 30)
        ..scores[BozoCategory.quadra] = const ScoreEntry(points: 16);
      expect(BozoRules.hasThreeGeneralsVictory(onlyTwo), isFalse);

      // 3) 3 numeric Generals WITHOUT General cell scored (scratched) -> FALSE!
      final noGeneralCell = PlayerState(id: 'p3', name: 'Marcelo', initial: 'M')
        ..scores[BozoCategory.general] =
            const ScoreEntry(points: 0, scratched: true)
        ..scores[BozoCategory.as_] = const ScoreEntry(points: 5)
        ..scores[BozoCategory.duque] = const ScoreEntry(points: 10)
        ..scores[BozoCategory.terno] = const ScoreEntry(points: 15);
      expect(BozoRules.hasThreeGeneralsVictory(noGeneralCell), isFalse);

      // 4) General (40) + Sena (30) + Quadrada (30) -> FALSE (Quadrada is not 1..6)!
      final withQuadrada = PlayerState(id: 'p4', name: 'Marcelo', initial: 'M')
        ..scores[BozoCategory.general] = const ScoreEntry(points: 40)
        ..scores[BozoCategory.sena] = const ScoreEntry(points: 30)
        ..scores[BozoCategory.quadrada] = const ScoreEntry(points: 30);
      expect(BozoRules.hasThreeGeneralsVictory(withQuadrada), isFalse);
    });

    test('Individual match wins immediately on 3rd General when winByThreeGenerals=true (not when false)', () {
      PlayerState makeNearWinner() =>
          PlayerState(id: 'p1', name: 'Marcelo', initial: 'M')
            ..scores[BozoCategory.general] = const ScoreEntry(points: 40)
            ..scores[BozoCategory.sena] = const ScoreEntry(points: 30);

      // Enabled: rolling five 2s and scoring Duque (10) wins immediately!
      final enabledCtrl = BozoController(
        players: [
          makeNearWinner(),
          PlayerState(id: 'p2', name: 'André', initial: 'A'),
        ],
        mode: GameMode.playerVsPlayer,
        settings: const BozoSettings(
          autoSlamCup: false,
          winByThreeGenerals: true,
        ),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([1, 1, 1, 1, 1]), // Five 2s
      );
      addTearDown(enabledCtrl.dispose);

      rollAndLift(enabledCtrl);
      enabledCtrl.scoreCategory(BozoCategory.duque);

      expect(enabledCtrl.phase, TurnPhase.gameOver);
      expect(enabledCtrl.wonByThreeGenerals, isTrue);
      expect(enabledCtrl.winner?.name, 'Marcelo');
      expect(enabledCtrl.statusMessage, contains('Vitória de Marcelo'));

      // Disabled: scoring Duque (10) does NOT end match early
      final disabledCtrl = BozoController(
        players: [
          makeNearWinner(),
          PlayerState(id: 'p2', name: 'André', initial: 'A'),
        ],
        mode: GameMode.playerVsPlayer,
        settings: const BozoSettings(
          autoSlamCup: false,
          winByThreeGenerals: false,
        ),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([1, 1, 1, 1, 1]),
      );
      addTearDown(disabledCtrl.dispose);

      rollAndLift(disabledCtrl);
      disabledCtrl.scoreCategory(BozoCategory.duque);

      expect(disabledCtrl.phase, TurnPhase.readyToShake);
      expect(disabledCtrl.wonByThreeGenerals, isFalse);
      expect(disabledCtrl.currentPlayerIndex, 1);
    });

    test('Doubles match wins immediately on 1st partner 3rd General and announces both partner names', () {
      final team1 = PlayerState(
        id: 't1',
        name: 'M/A',
        initial: 'M',
        memberNames: const ['Marcelo', 'André'],
      )
        ..scores[BozoCategory.general] = const ScoreEntry(points: 40)
        ..scores[BozoCategory.quina] = const ScoreEntry(points: 25);

      final team2 = PlayerState(
        id: 't2',
        name: 'J/P',
        initial: 'J',
        memberNames: const ['João', 'Pedro'],
      );

      final ctrl = BozoController(
        players: [team1, team2],
        mode: GameMode.doubles,
        settings: const BozoSettings(
          autoSlamCup: false,
          winByThreeGenerals: true,
        ),
        sound: SilentSoundBackend(),
        voice: NoopVoiceEmbaixoBackend(),
        random: _FixedRandom([2, 2, 2, 2, 2]), // Five 3s -> Terno (15) = 3rd General!
      );
      addTearDown(ctrl.dispose);

      rollAndLift(ctrl);
      ctrl.scoreCategory(BozoCategory.terno);

      expect(ctrl.phase, TurnPhase.gameOver);
      expect(ctrl.wonByThreeGenerals, isTrue);
      expect(ctrl.winner?.winnerDisplayName, 'Marcelo e André');
      expect(ctrl.statusMessage, contains('Vitória de Marcelo e André'));
    });

    test('BozoBot immediately claims winning 3rd General over Quadrada and chases 4-of-a-kind for 3rd General', () {
      final botAi = BozoBot(random: Random(7));
      final bot = PlayerState(id: 'b', name: 'Xômano', initial: 'X', isBot: true)
        ..scores[BozoCategory.general] = const ScoreEntry(points: 40)
        ..scores[BozoCategory.sena] = const ScoreEntry(points: 30);

      // 1) Holding five 2s with Duque & Quadrada open -> picks Duque (10 = instant win) over Quadrada (30)!
      final fiveTwos = const [
        DieState(id: 0, topFace: 2),
        DieState(id: 1, topFace: 2),
        DieState(id: 2, topFace: 2),
        DieState(id: 3, topFace: 2),
        DieState(id: 4, topFace: 2),
      ];
      final winNow = botAi.decide(
        bot: bot,
        dice: fiveTwos,
        rollNumber: 2,
        winByThreeGenerals: true,
      );
      expect(winNow.shouldStopAndScore, isTrue);
      expect(winNow.categoryToScore, BozoCategory.duque);

      // 2) Holding four 2s on Roll 1 -> keeps four 2s to chase 3rd General instead of stopping for 35 Quadrada de boca!
      final fourTwos = const [
        DieState(id: 0, topFace: 2),
        DieState(id: 1, topFace: 2),
        DieState(id: 2, topFace: 2),
        DieState(id: 3, topFace: 2),
        DieState(id: 4, topFace: 5),
      ];
      final chaseThird = botAi.decide(
        bot: bot,
        dice: fourTwos,
        rollNumber: 1,
        winByThreeGenerals: true,
      );
      expect(chaseThird.shouldStopAndScore, isFalse);
      expect(chaseThird.dieIdsToKeep, {0, 1, 2, 3});
    });
  });
}
