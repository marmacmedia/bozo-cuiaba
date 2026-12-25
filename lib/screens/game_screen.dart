import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../engine/bozo_controller.dart';
import '../models/bozo_models.dart';
import '../services/shake_service.dart';
import '../services/sound_service.dart';
import '../services/voice_embaixo_service.dart';
import '../theme/pen_theme.dart';
import '../widgets/bozo_cup_widget.dart';
import '../widgets/embaixo_banner.dart';
import '../widgets/paper_background.dart';
import '../widgets/pen_button.dart';
import '../widgets/pen_scorecard_grid.dart';
import '../widgets/realistic_dice_widget.dart';

/// Main Cuiabá Bozó tabletop screen:
/// - Top: hand-drawn blue-pen `#` scorecards with player initials
/// - Middle: realistic leather cup & photorealistic 3D ivory dice
/// - Bottom: simple blue-pen controls + Embaixo voice & false-positive recovery
class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.players,
    required this.mode,
    this.initialSettings = const BozoSettings(),
    this.soundBackend,
    this.voiceBackend,
    this.enableShakeSensor = true,
  });

  final List<PlayerState> players;
  final GameMode mode;
  final BozoSettings initialSettings;
  final BozoSoundBackend? soundBackend;
  final VoiceEmbaixoBackend? voiceBackend;
  final bool enableShakeSensor;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final BozoController _ctrl;
  final PhoneShakeDetector _shakeDetector = PhoneShakeDetector();

  @override
  void initState() {
    super.initState();
    _ctrl = BozoController(
      players: widget.players,
      mode: widget.mode,
      settings: widget.initialSettings,
      sound: widget.soundBackend,
      voice: widget.voiceBackend,
    );
    _syncShakeSensor();
  }

  void _syncShakeSensor() {
    if (!widget.enableShakeSensor || !_ctrl.settings.shakeSensorEnabled) {
      _shakeDetector.stop();
      return;
    }
    _shakeDetector.start(
      canShake: () =>
          _ctrl.isHumanTurn &&
          _ctrl.canShakeMore &&
          !_ctrl.isShakeGestureCoolingDown,
      onShakeStart: () {
        if (_ctrl.isHumanTurn &&
            _ctrl.canShakeMore &&
            !_ctrl.isShakeGestureCoolingDown) {
          HapticFeedback.lightImpact();
          _ctrl.startShaking();
        }
      },
      onShakeEnd: () {
        if (_ctrl.phase == TurnPhase.shaking && _ctrl.isHumanTurn) {
          HapticFeedback.mediumImpact();
          _ctrl.stopShakingAndSlam(allowQuickTapExtension: false);
        }
      },
      canLiftCup: () => _ctrl.isHumanTurn && _ctrl.phase == TurnPhase.cupDown,
      onLiftGesture: () {
        if (_ctrl.isHumanTurn && _ctrl.phase == TurnPhase.cupDown) {
          HapticFeedback.mediumImpact();
          _ctrl.liftCup();
        }
      },
    );
  }

  @override
  void dispose() {
    _shakeDetector.stop();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _handleCategoryTap(BozoCategory category) async {
    if (!_ctrl.isHumanTurn || _ctrl.phase != TurnPhase.revealed) return;
    if (_ctrl.currentPlayer.isFilled(category)) return;

    final preview = _ctrl.currentScorePreviews[category] ?? 0;
    final prov = _ctrl.provisionalScore;
    final bool isFirstDoubles =
        _ctrl.isDoubles && _ctrl.currentTeamMemberIndex == 0;
    final bool isProvisionalCell = prov != null && prov.category == category;
    final int effectivePoints = isProvisionalCell && prov.entry.points > preview
        ? prov.entry.points
        : preview;

    if (effectivePoints == 0) {
      final String title;
      final String message;
      final String confirmLabel;

      if (isFirstDoubles) {
        title = 'Risco provisório em ${category.label}?';
        message =
            'Os dados valem 0 nesta casa. Deseja mandar um risco (X) provisório? O 2º jogador da dupla ainda poderá trocar.';
        confirmLabel = 'Mandar X provisório';
      } else if (prov != null && !isProvisionalCell) {
        final provLabel = prov.entry.scratched
            ? 'risco (X)'
            : '${prov.entry.points} pts';
        title = 'Riscar ${category.label}?';
        message =
            'Os dados atuais valem 0 nesta casa. Riscar aqui descartará o provisório de ${prov.playerName} ($provLabel em ${prov.category.label}).';
        confirmLabel = 'Riscar (X)';
      } else if (isProvisionalCell) {
        title = 'Confirmar risco em ${category.label}?';
        message =
            'Confirmar o risco (X) provisório em ${category.label} como marcação definitiva da dupla nesta rodada?';
        confirmLabel = 'Confirmar (X)';
      } else {
        title = 'Riscar ${category.label}?';
        message =
            'Os dados atuais valem 0 nesta casa. Deseja marcar um "X" (torar ${category.label})?';
        confirmLabel = 'Riscar (X)';
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: PenTheme.paperWhite,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: PenTheme.inkBlue, width: 1.8),
          ),
          title: Text(
            title,
            style: PenTheme.handwriting(size: 24, weight: FontWeight.w700),
          ),
          content: Text(
            message,
            style: PenTheme.handwriting(
              size: 18,
              color: PenTheme.inkBlueDark,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                'Cancelar',
                style: PenTheme.handwriting(
                  size: 18,
                  color: PenTheme.inkBlueSoft,
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                confirmLabel,
                style: PenTheme.handwriting(
                  size: 18,
                  weight: FontWeight.w700,
                  color: PenTheme.inkAlert,
                ),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    HapticFeedback.selectionClick();
    _ctrl.scoreCategory(category);
  }

  Future<void> _handleAcceptProvisional() async {
    final prov = _ctrl.provisionalScore;
    if (!_ctrl.isSecondDoublesPlayer || prov == null) return;
    if (_ctrl.phase == TurnPhase.revealed) {
      await _handleCategoryTap(prov.category);
      return;
    }
    if (_ctrl.phase != TurnPhase.readyToShake) return;

    if (prov.entry.scratched) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: PenTheme.paperWhite,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: PenTheme.inkBlue, width: 1.8),
          ),
          title: Text(
            'Confirmar risco em ${prov.category.label}?',
            style: PenTheme.handwriting(size: 24, weight: FontWeight.w700),
          ),
          content: Text(
            'Você ainda não jogou os dados. Deseja confirmar o risco (X) provisório sem tentar outra jogada?',
            style: PenTheme.handwriting(
              size: 18,
              color: PenTheme.inkBlueDark,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                'Cancelar',
                style: PenTheme.handwriting(
                  size: 18,
                  color: PenTheme.inkBlueSoft,
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                'Confirmar (X)',
                style: PenTheme.handwriting(
                  size: 18,
                  weight: FontWeight.w700,
                  color: PenTheme.inkAlert,
                ),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    HapticFeedback.selectionClick();
    _ctrl.acceptProvisionalScore();
  }

  void _openSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: PenTheme.paperWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: PenTheme.inkBlue, width: 1.6),
      ),
      builder: (ctx) {
        return AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            final s = _ctrl.settings;
            return SafeArea(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Opções do Jogo',
                      textAlign: TextAlign.center,
                      style: PenTheme.initialScript(size: 32),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      dense: true,
                      activeThumbColor: PenTheme.inkBlue,
                      title: Text(
                        'Efeitos sonoros (copo e dados)',
                        style: PenTheme.handwriting(size: 18),
                      ),
                      value: s.soundEnabled,
                      onChanged: (v) =>
                          _ctrl.updateSettings(s.copyWith(soundEnabled: v)),
                    ),
                    SwitchListTile(
                      dense: true,
                      activeThumbColor: PenTheme.inkBlue,
                      title: Text(
                        'Microfone para gritar "Embaixo!"',
                        style: PenTheme.handwriting(size: 18),
                      ),
                      subtitle: Text(
                        s.embaixoInputMode == EmbaixoInputMode.voiceAndButton
                            ? 'Ativo enquanto sacode (com botão Desfazer)'
                            : 'Desativado — apenas botão manual na tela',
                        style: PenTheme.handwriting(
                          size: 14,
                          color: PenTheme.inkBlueSoft,
                        ),
                      ),
                      value:
                          s.embaixoInputMode == EmbaixoInputMode.voiceAndButton,
                      onChanged: (v) => _ctrl.updateSettings(
                        s.copyWith(
                          embaixoInputMode: v
                              ? EmbaixoInputMode.voiceAndButton
                              : EmbaixoInputMode.manualOnly,
                        ),
                      ),
                    ),
                    if (s.embaixoInputMode == EmbaixoInputMode.voiceAndButton)
                      SwitchListTile(
                        dense: true,
                        activeThumbColor: PenTheme.inkBlue,
                        title: Text(
                          'Filtro rigoroso contra ruído',
                          style: PenTheme.handwriting(size: 18),
                        ),
                        subtitle: Text(
                          'Só aceita "embaixo" completo (ignora "baixo" solto)',
                          style: PenTheme.handwriting(
                            size: 14,
                            color: PenTheme.inkBlueSoft,
                          ),
                        ),
                        value: s.strictVoiceMatch,
                        onChanged: (v) => _ctrl
                            .updateSettings(s.copyWith(strictVoiceMatch: v)),
                      ),
                    SwitchListTile(
                      dense: true,
                      activeThumbColor: PenTheme.inkBlue,
                      title: Text(
                        'Virar e levantar o copo automaticamente',
                        style: PenTheme.handwriting(size: 18),
                      ),
                      subtitle: Text(
                        'Revela os dados sozinho após chacoalhar (desligue para levantar manualmente)',
                        style: PenTheme.handwriting(
                          size: 14,
                          color: PenTheme.inkBlueSoft,
                        ),
                      ),
                      value: s.autoSlamCup,
                      onChanged: (v) =>
                          _ctrl.updateSettings(s.copyWith(autoSlamCup: v)),
                    ),
                    SwitchListTile(
                      dense: true,
                      activeThumbColor: PenTheme.inkBlue,
                      title: Text(
                        'Gestos no celular (sacudir e levantar)',
                        style: PenTheme.handwriting(size: 18),
                      ),
                      subtitle: Text(
                        'Trava de 2s após virar (zera na hora ao guardar um dado)',
                        style: PenTheme.handwriting(
                          size: 14,
                          color: PenTheme.inkBlueSoft,
                        ),
                      ),
                      value: s.shakeSensorEnabled,
                      onChanged: (v) {
                        _ctrl.updateSettings(s.copyWith(shakeSensorEnabled: v));
                        _syncShakeSensor();
                      },
                    ),
                    SwitchListTile(
                      dense: true,
                      activeThumbColor: PenTheme.inkBlue,
                      title: Text(
                        'Mostrar dicas sutis nas casas vazias',
                        style: PenTheme.handwriting(size: 18),
                      ),
                      value: s.showCellHints,
                      onChanged: (v) =>
                          _ctrl.updateSettings(s.copyWith(showCellHints: v)),
                    ),
                    Divider(
                      height: 16,
                      color: PenTheme.inkBlue.withValues(alpha: 0.2),
                    ),
                    SwitchListTile(
                      dense: true,
                      activeThumbColor: PenTheme.inkBlue,
                      title: Text(
                        'Quadrada só com 4 faces iguais',
                        style: PenTheme.handwriting(size: 18),
                      ),
                      subtitle: Text(
                        '5 iguais não valem Quadrada (pode devolver 1 dado ao copo)',
                        style: PenTheme.handwriting(
                          size: 14,
                          color: PenTheme.inkBlueSoft,
                        ),
                      ),
                      value: s.strictQuadradaExactlyFour,
                      onChanged: (v) => _ctrl.updateSettings(
                        s.copyWith(strictQuadradaExactlyFour: v),
                      ),
                    ),
                    SwitchListTile(
                      dense: true,
                      activeThumbColor: PenTheme.inkBlue,
                      title: Text(
                        '"De boca" em qualquer jogada',
                        style: PenTheme.handwriting(size: 18),
                      ),
                      subtitle: Text(
                        'Vale de boca (1ª, 2ª ou 3ª) com os 5 dados no copo',
                        style: PenTheme.handwriting(
                          size: 14,
                          color: PenTheme.inkBlueSoft,
                        ),
                      ),
                      value: s.deBocaOnAnyFullCupRoll,
                      onChanged: (v) => _ctrl.updateSettings(
                        s.copyWith(deBocaOnAnyFullCupRoll: v),
                      ),
                    ),
                    SwitchListTile(
                      dense: true,
                      activeThumbColor: PenTheme.inkBlue,
                      title: Text(
                        'Vitória automática com 3 Generais',
                        style: PenTheme.handwriting(size: 18),
                      ),
                      subtitle: Text(
                        '1 na casa General + 2 nas casas de 1 a 6 vence na hora',
                        style: PenTheme.handwriting(
                          size: 14,
                          color: PenTheme.inkBlueSoft,
                        ),
                      ),
                      value: s.winByThreeGenerals,
                      onChanged: (v) => _ctrl.updateSettings(
                        s.copyWith(winByThreeGenerals: v),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: PenButton(
                            label: 'Reiniciar Partida',
                            compact: true,
                            accentColor: PenTheme.inkAlert,
                            onTap: () {
                              Navigator.of(ctx).pop();
                              _ctrl.restartMatch();
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: PenButton(
                            label: 'Fechar',
                            compact: true,
                            filled: true,
                            onTap: () => Navigator.of(ctx).pop(),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _buildTurnSubtitle() {
    final String rollPart;
    if (_ctrl.rollNumber == 0) {
      rollPart = '1ª jogada (vale de boca!)';
    } else if (_ctrl.settings.deBocaOnAnyFullCupRoll &&
        _ctrl.phase == TurnPhase.revealed &&
        _ctrl.isCurrentRollDeBocaEligible) {
      rollPart = 'Jogada ${_ctrl.rollNumber}/3 • vale de boca!';
    } else if (_ctrl.settings.deBocaOnAnyFullCupRoll &&
        _ctrl.canShakeMore &&
        _ctrl.unkeptDiceCount == 5) {
      rollPart = 'Jogada ${_ctrl.rollNumber}/3 • 5 no copo = de boca!';
    } else {
      rollPart = 'Jogada ${_ctrl.rollNumber} de 3';
    }

    if (_ctrl.isDoubles) {
      return '${_ctrl.currentPlayer.name} (${_ctrl.currentTeamMemberIndex + 1}º/2) • $rollPart';
    }
    return rollPart;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PaperBackground(
        child: SafeArea(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) {
              final s = _ctrl.settings;
              final voiceEnabled =
                  s.embaixoInputMode == EmbaixoInputMode.voiceAndButton;
              final prov = _ctrl.provisionalScore;

              return Column(
                children: [
                  // Minimal blue-pen top bar
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Voltar',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: PenTheme.inkBlue,
                            size: 20,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                _ctrl.phase == TurnPhase.gameOver
                                    ? 'Fim de Partida'
                                    : 'Vez de ${_ctrl.activeRollerName}',
                                style: PenTheme.handwriting(
                                  size: 20,
                                  weight: FontWeight.w700,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (_ctrl.phase != TurnPhase.gameOver)
                                Text(
                                  _buildTurnSubtitle(),
                                  style: PenTheme.handwriting(
                                    size: 13,
                                    color: PenTheme.inkBlueSoft,
                                    height: 1.0,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                        // Quick one-tap mic toggle (for noisy environments)
                        IconButton(
                          tooltip: voiceEnabled
                              ? 'Microfone ativo (toque para só botão)'
                              : 'Microfone desligado (toque para ativar voz)',
                          onPressed: () {
                            _ctrl.updateSettings(
                              s.copyWith(
                                embaixoInputMode: voiceEnabled
                                    ? EmbaixoInputMode.manualOnly
                                    : EmbaixoInputMode.voiceAndButton,
                              ),
                            );
                          },
                          icon: Icon(
                            voiceEnabled ? Icons.mic : Icons.mic_off_outlined,
                            color: _ctrl.voiceListening
                                ? PenTheme.inkAlert
                                : PenTheme.inkBlue,
                            size: 22,
                          ),
                        ),
                        IconButton(
                          tooltip: s.soundEnabled ? 'Silenciar' : 'Ativar som',
                          onPressed: () => _ctrl.updateSettings(
                            s.copyWith(soundEnabled: !s.soundEnabled),
                          ),
                          icon: Icon(
                            s.soundEnabled
                                ? Icons.volume_up_outlined
                                : Icons.volume_off_outlined,
                            color: PenTheme.inkBlue,
                            size: 22,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Opções',
                          onPressed: _openSettingsSheet,
                          icon: const Icon(
                            Icons.tune_rounded,
                            color: PenTheme.inkBlue,
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 1. Hand-drawn blue-pen `#` Scorecards (side by side!)
                  Expanded(
                    flex: 5,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: _ScorecardsRow(
                        controller: _ctrl,
                        onCategoryTap: _handleCategoryTap,
                      ),
                    ),
                  ),

                  // 1b. Doubles provisional-score indicator banner (2nd partner's turn)
                  if (prov != null && _ctrl.phase != TurnPhase.gameOver)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: PenTheme.inkProvisional.withValues(alpha: 0.11),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: PenTheme.inkProvisional.withValues(alpha: 0.65),
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Provisório (${prov.playerName}): '
                                '${prov.entry.scratched ? 'Risco (X)' : '${prov.entry.points} pts${prov.entry.deBoca ? ' ★' : ''}'}'
                                ' em ${prov.category.label}',
                                style: PenTheme.handwriting(
                                  size: 14,
                                  weight: FontWeight.w700,
                                  color: PenTheme.inkProvisional,
                                  height: 1.1,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (_ctrl.phase == TurnPhase.readyToShake ||
                                (_ctrl.phase == TurnPhase.revealed &&
                                    !_ctrl.showingPreFlipEmbaixo)) ...[
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: _handleAcceptProvisional,
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: PenTheme.inkProvisional,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'Manter',
                                    style: PenTheme.handwriting(
                                      size: 13,
                                      weight: FontWeight.w700,
                                      color: Colors.white,
                                      height: 1.1,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                  // 2. Immediate Embaixo false-positive recovery banner
                  if (_ctrl.embaixoActive)
                    EmbaixoAlertBanner(
                      triggeredByVoice: _ctrl.embaixoTriggeredByVoice,
                      heardTranscript: _ctrl.embaixoHeardTranscript,
                      canUndo: _ctrl.canUndoEmbaixo,
                      isRevealed: _ctrl.phase == TurnPhase.revealed &&
                          !_ctrl.showingPreFlipEmbaixo,
                      onUndo: () {
                        HapticFeedback.lightImpact();
                        _ctrl.undoEmbaixo(wasFalsePositive: true);
                      },
                      onSwitchToManualOnly: _ctrl.embaixoTriggeredByVoice
                          ? () {
                              _ctrl.undoEmbaixo(wasFalsePositive: true);
                              _ctrl.updateSettings(
                                s.copyWith(
                                  embaixoInputMode: EmbaixoInputMode.manualOnly,
                                ),
                              );
                            }
                          : null,
                    ),

                  // 3. General de Boca instant victory callout
                  if (_ctrl.isCurrentRollGeneralDeBoca && _ctrl.isHumanTurn)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      child: PenButton(
                        label: '★ GENERAL DE BOCA! Vencer agora ★',
                        filled: true,
                        accentColor: PenTheme.inkGold,
                        onTap: () => _ctrl.claimGeneralDeBocaVictory(),
                      ),
                    ),

                  // 4. Realistic Dice & Leather Cup Tabletop Area
                  Expanded(
                    flex: 4,
                    child: _TabletopArea(controller: _ctrl),
                  ),

                  // 5. Simple Blue-Pen Status Line & Controls
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _ctrl.voiceListening &&
                                  (_ctrl.liveVoiceTranscript ?? '').isNotEmpty
                              ? '🎤 "${_ctrl.liveVoiceTranscript}"'
                              : _ctrl.statusMessage,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: PenTheme.handwriting(
                            size: 15,
                            color: _ctrl.voiceListening
                                ? PenTheme.inkAlert
                                : PenTheme.inkBlueSoft,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _BottomControls(
                          controller: _ctrl,
                          onNewSetup: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ScorecardsRow extends StatelessWidget {
  const _ScorecardsRow({
    required this.controller,
    required this.onCategoryTap,
  });

  final BozoController controller;
  final void Function(BozoCategory category) onCategoryTap;

  @override
  Widget build(BuildContext context) {
    final players = controller.players;

    // For 2 players or 2 doubles teams, lay out side by side cleanly!
    if (players.length == 2) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < players.length; i++) ...[
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: 175,
                    child: PenScorecardGrid(
                      player: players[i],
                      playerIndex: i,
                      isActiveTurn: controller.currentPlayerIndex == i &&
                          controller.phase != TurnPhase.gameOver,
                      showHints: controller.settings.showCellHints,
                      scorePreviews: controller.currentPlayerIndex == i
                          ? controller.currentScorePreviews
                          : const {},
                      provisionalScore: controller.currentPlayerIndex == i
                          ? controller.provisionalScore
                          : null,
                      onCategoryTap: controller.currentPlayerIndex == i &&
                              controller.phase == TurnPhase.revealed
                          ? onCategoryTap
                          : null,
                    ),
                  ),
                ),
              ),
            ),
            if (i == 0) const SizedBox(width: 12),
          ],
        ],
      );
    }

    // For 3-4 players, smooth horizontal scroll of blue-pen grids
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      itemCount: players.length,
      separatorBuilder: (_, _) => const SizedBox(width: 14),
      itemBuilder: (context, i) {
        return Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: 168,
              child: PenScorecardGrid(
                player: players[i],
                playerIndex: i,
                isActiveTurn: controller.currentPlayerIndex == i &&
                    controller.phase != TurnPhase.gameOver,
                showHints: controller.settings.showCellHints,
                scorePreviews: controller.currentPlayerIndex == i
                    ? controller.currentScorePreviews
                    : const {},
                provisionalScore: controller.currentPlayerIndex == i
                    ? controller.provisionalScore
                    : null,
                onCategoryTap: controller.currentPlayerIndex == i &&
                        controller.phase == TurnPhase.revealed
                    ? onCategoryTap
                    : null,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TabletopArea extends StatelessWidget {
  const _TabletopArea({required this.controller});

  final BozoController controller;

  @override
  Widget build(BuildContext context) {
    final phase = controller.phase;
    final keptDice = controller.dice.where((d) => d.kept).toList();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: PenTheme.tableFelt,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: PenTheme.inkBlue.withValues(alpha: 0.25),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          Center(
            child: _buildTableContent(phase, keptDice),
          ),
          if (controller.isHumanTurn &&
              controller.settings.shakeSensorEnabled &&
              controller.isShakeGestureCoolingDown &&
              (phase == TurnPhase.cupDown ||
                  (phase == TurnPhase.revealed && controller.canShakeMore)))
            Positioned(
              right: 4,
              bottom: 0,
              child: IgnorePointer(
                child: Text(
                  'chacoalhar: ${controller.shakeCooldownSecondsRemaining}s',
                  style: PenTheme.handwriting(
                    size: 11,
                    color: PenTheme.inkBlue.withValues(alpha: 0.36),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTableContent(TurnPhase phase, List<DieState> keptDice) {
    if (phase == TurnPhase.gameOver) {
      final winnerLabel = controller.winner?.winnerDisplayName ?? '';
      final bool specialInstantWin =
          controller.wonByGeneralDeBoca || controller.wonByThreeGenerals;
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            controller.wonByGeneralDeBoca
                ? '★ GENERAL DE BOCA! ★'
                : controller.wonByThreeGenerals
                    ? '★ 3 GENERAIS! ★'
                    : controller.isTie
                        ? 'Empate!'
                        : 'Vitória de $winnerLabel!',
            style: PenTheme.initialScript(
              size: 32,
              color: specialInstantWin ? PenTheme.inkGold : PenTheme.inkBlue,
            ),
            textAlign: TextAlign.center,
          ),
          if (specialInstantWin && winnerLabel.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'Vitória de $winnerLabel!',
              style: PenTheme.handwriting(
                size: 19,
                weight: FontWeight.w700,
                color: PenTheme.inkBlueDark,
              ),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              for (final p in controller.players)
                Text(
                  '${p.shortDisplayName}: ${p.totalScore} pts',
                  style: PenTheme.handwriting(
                    size: 18,
                    weight: FontWeight.w700,
                    color: PenTheme.inkBlueDark,
                  ),
                ),
            ],
          ),
        ],
      );
    }

    if (phase == TurnPhase.revealed) {
      final canToggleKeep = controller.isHumanTurn &&
          controller.rollNumber < 3 &&
          !controller.showingPreFlipEmbaixo;
      final rolledDice = controller.dice.where((d) => !d.kept).toList();
      final bool hasBothZones = keptDice.isNotEmpty && rolledDice.isNotEmpty;
      final double dieSize = hasBothZones ? 46 : 54;

      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Distinct zone 1: Kept dice ("Guardados") — never mixed with rolled dice
            if (keptDice.isNotEmpty) ...[
              Text(
                'Guardados',
                style: PenTheme.handwriting(
                  size: 13,
                  weight: FontWeight.w700,
                  color: PenTheme.inkBlue,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final die in keptDice)
                      RealisticDieWidget(
                        die: die,
                        size: dieSize,
                        interactive: canToggleKeep,
                        showPreFlipFace: controller.showingPreFlipEmbaixo,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          controller.toggleKeepDie(die.id);
                        },
                      ),
                  ],
                ),
              ),
            ],

            // Subtle blue-pen divider separating Guardados from the newly revealed throw
            if (hasBothZones)
              Container(
                width: 210,
                height: 1.2,
                margin: const EdgeInsets.symmetric(vertical: 6),
                color: PenTheme.inkBlue.withValues(alpha: 0.28),
              ),

            // Distinct zone 2: Newly rolled / unkept dice from under the cup
            if (rolledDice.isNotEmpty) ...[
              if (hasBothZones)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'Jogada atual',
                    style: PenTheme.handwriting(
                      size: 13,
                      color: PenTheme.inkBlueSoft,
                      height: 1.0,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final die in rolledDice)
                      RealisticDieWidget(
                        die: die,
                        size: dieSize,
                        interactive: canToggleKeep,
                        showPreFlipFace: controller.showingPreFlipEmbaixo,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          controller.toggleKeepDie(die.id);
                        },
                      ),
                  ],
                ),
              ),
            ],

            if (canToggleKeep)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Toque nos dados para guardar/soltar • ou toque na tabela para marcar',
                  style: PenTheme.handwriting(
                    size: 13,
                    color: PenTheme.inkBlueSoft,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      );
    }

    // readyToShake, shaking, or cupDown: show leather cup + any kept dice beside it
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (keptDice.isNotEmpty) ...[
          Flexible(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Guardados',
                  style: PenTheme.handwriting(
                    size: 13,
                    color: PenTheme.inkBlueSoft,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final die in keptDice)
                      RealisticDieWidget(
                        die: die,
                        size: 42,
                        interactive: false,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
        ],
        BozoCupWidget(
          phase: phase,
          diceCountInCup: controller.unkeptDiceCount,
          embaixoActive: controller.embaixoActive,
          onHoldStart: controller.isHumanTurn
              ? () {
                  HapticFeedback.lightImpact();
                  controller.startShaking();
                }
              : null,
          onHoldEnd: controller.isHumanTurn
              ? () {
                  HapticFeedback.mediumImpact();
                  controller.stopShakingAndSlam();
                }
              : null,
          onTapCup: controller.isHumanTurn && phase == TurnPhase.cupDown
              ? () {
                  HapticFeedback.mediumImpact();
                  controller.liftCup();
                }
              : null,
        ),
      ],
    );
  }
}

class _BottomControls extends StatelessWidget {
  const _BottomControls({
    required this.controller,
    required this.onNewSetup,
  });

  final BozoController controller;
  final VoidCallback onNewSetup;

  @override
  Widget build(BuildContext context) {
    final phase = controller.phase;

    if (phase == TurnPhase.gameOver) {
      return Row(
        children: [
          Expanded(
            child: PenButton(
              label: 'Nova Partida',
              icon: Icons.refresh_rounded,
              filled: true,
              onTap: controller.restartMatch,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: PenButton(
              label: 'Jogadores',
              icon: Icons.people_outline,
              onTap: onNewSetup,
            ),
          ),
        ],
      );
    }

    if (!controller.isHumanTurn) {
      return SizedBox(
        height: 48,
        child: Center(
          child: Text(
            'Aguardando jogada de ${controller.currentPlayer.name}...',
            style: PenTheme.handwriting(
              size: 18,
              color: PenTheme.inkBlueSoft,
            ),
          ),
        ),
      );
    }

    if (phase == TurnPhase.shaking) {
      return Row(
        children: [
          if (!controller.embaixoActive) ...[
            Expanded(
              child: PenButton(
                label: 'EMBAIXO!',
                icon: Icons.flip_camera_android_rounded,
                accentColor: PenTheme.inkGold,
                filled: true,
                onTap: () {
                  HapticFeedback.heavyImpact();
                  controller.triggerEmbaixo(fromVoice: false);
                },
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: PenButton(
              label: 'Virar Copo',
              icon: Icons.arrow_downward_rounded,
              filled: controller.embaixoActive,
              onTap: () {
                HapticFeedback.mediumImpact();
                controller.stopShakingAndSlam(allowQuickTapExtension: false);
              },
            ),
          ),
        ],
      );
    }

    if (phase == TurnPhase.cupDown) {
      return Row(
        children: [
          if (!controller.embaixoActive) ...[
            Expanded(
              child: PenButton(
                label: 'EMBAIXO!',
                icon: Icons.flip_camera_android_rounded,
                accentColor: PenTheme.inkGold,
                onTap: () {
                  HapticFeedback.heavyImpact();
                  controller.triggerEmbaixo(fromVoice: false);
                },
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            flex: 2,
            child: PenButton(
              label: 'Levantar Copo',
              icon: Icons.visibility_outlined,
              filled: true,
              onTap: () {
                HapticFeedback.mediumImpact();
                controller.liftCup();
              },
            ),
          ),
        ],
      );
    }

    // readyToShake or revealed
    if (controller.canShakeMore) {
      final isFirstRoll = controller.rollNumber == 0;
      final bool nextRollIsDeBoca = !isFirstRoll &&
          controller.settings.deBocaOnAnyFullCupRoll &&
          controller.unkeptDiceCount == 5;
      return SizedBox(
        width: double.infinity,
        child: PenButton(
          label: isFirstRoll
              ? 'Sacudir Copo'
              : 'Sacudir ${controller.unkeptDiceCount} dado${controller.unkeptDiceCount == 1 ? '' : 's'} (${controller.rollNumber + 1}/3${nextRollIsDeBoca ? ' • de boca!' : ''})',
          subtitle: controller.settings.embaixoInputMode ==
                  EmbaixoInputMode.voiceAndButton
              ? 'Toque aqui, segure o copo ou chacoalhe o celular'
              : 'Toque aqui ou segure o copo',
          icon: Icons.casino_outlined,
          filled: true,
          onTap: () {
            HapticFeedback.lightImpact();
            controller.startShaking(allowAutoSlam: true);
          },
        ),
      );
    }

    // Revealed on roll 3 (or all 5 dice kept): prompt to tap a cell
    return SizedBox(
      height: 44,
      child: Center(
        child: Text(
          controller.unkeptDiceCount == 0 && controller.rollNumber < 3
              ? 'Todos os dados guardados — marque na tabela ou solte algum dado'
              : (controller.isSecondDoublesPlayer &&
                      controller.provisionalScore != null
                  ? 'Toque na casa laranja para manter ou em outra casa para trocar'
                  : 'Toque em uma casa da sua tabela acima para anotar'),
          textAlign: TextAlign.center,
          style: PenTheme.handwriting(
            size: 16,
            weight: FontWeight.w700,
            color: PenTheme.inkBlue,
          ),
        ),
      ),
    );
  }
}
