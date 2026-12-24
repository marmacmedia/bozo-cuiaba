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
}
