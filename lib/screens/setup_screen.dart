import 'package:material_ui/material_ui.dart';

import '../models/bozo_models.dart';
import '../theme/pen_theme.dart';
import '../widgets/paper_background.dart';
import '../widgets/pen_button.dart';
import 'game_screen.dart';

/// Simple, blue-pen-on-paper setup screen allowing the user to pick
/// Jogador x Jogador (2-4 players) or Jogador x Bot, customize initials
/// (defaulting to M and A like the user's sketch), and configure Embaixo input.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  GameMode _mode = GameMode.playerVsBot;
  int _playerCount = 2;
  EmbaixoInputMode _embaixoMode = EmbaixoInputMode.voiceAndButton;
  bool _strictQuadradaExactlyFour = false;
  bool _deBocaOnAnyFullCupRoll = false;
  bool _winByThreeGenerals = false;

  static const List<String> _defaultInitials = ['M', 'A', 'J', 'C'];

  final List<TextEditingController> _initialCtrls = [
    TextEditingController(text: 'M'),
    TextEditingController(text: 'A'),
    TextEditingController(text: 'J'),
    TextEditingController(text: 'C'),
  ];

  final List<TextEditingController> _nameCtrls = [
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  ];

  // Doubles mode: 2 human teams (no bot), each with optional team name + 2 partner names
  final List<TextEditingController> _teamNameCtrls = [
    TextEditingController(),
    TextEditingController(),
  ];
  final List<TextEditingController> _doublesMemberCtrls = [
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  ];

  final List<bool> _initialManuallyEdited = [false, false, false, false];

  void _onNameChanged(int index, String value) {
    if (_initialManuallyEdited[index]) return;
    final trimmed = value.trim();
    final autoInitial = trimmed.isEmpty
        ? _defaultInitials[index]
        : trimmed.substring(0, 1).toUpperCase();
    if (_initialCtrls[index].text != autoInitial) {
      _initialCtrls[index].value = TextEditingValue(
        text: autoInitial,
        selection: TextSelection.collapsed(offset: autoInitial.length),
      );
    }
  }

  void _onInitialChanged(int index, String value) {
    final trimmed = value.trim();
    _initialManuallyEdited[index] = trimmed.isNotEmpty;
  }

  @override
  void dispose() {
    for (final c in _initialCtrls) {
      c.dispose();
    }
    for (final c in _nameCtrls) {
      c.dispose();
    }
    for (final c in _teamNameCtrls) {
      c.dispose();
    }
    for (final c in _doublesMemberCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  void _startGame() {
    final players = <PlayerState>[];

    if (_mode == GameMode.playerVsBot) {
      final rawName = _nameCtrls[0].text.trim();
      final fallbackInitial = rawName.isNotEmpty
          ? rawName.substring(0, 1).toUpperCase()
          : _defaultInitials[0];
      final p1Initial = _initialManuallyEdited[0]
          ? _cleanInitial(_initialCtrls[0].text, fallbackInitial)
          : fallbackInitial;
      final p1Name = rawName.isEmpty ? 'Você' : rawName;
      players.add(PlayerState(
        id: 'p1',
        name: p1Name,
        initial: p1Initial,
      ));
      players.add(PlayerState(
        id: 'bot',
        name: 'Xômano',
        initial: 'X',
        isBot: true,
      ));
    } else if (_mode == GameMode.doubles) {
      // Up to 2 human-only doubles teams (no bot participation)
      for (var t = 0; t < 2; t++) {
        final rawTeam = _teamNameCtrls[t].text.trim();
        final m1Raw = _doublesMemberCtrls[t * 2].text.trim();
        final m2Raw = _doublesMemberCtrls[t * 2 + 1].text.trim();
        final m1 = m1Raw.isEmpty ? 'Jog. ${t * 2 + 1}' : m1Raw;
        final m2 = m2Raw.isEmpty ? 'Jog. ${t * 2 + 2}' : m2Raw;
        final autoInitialsLabel = (m1Raw.isEmpty && m2Raw.isEmpty)
            ? 'J${t * 2 + 1}/J${t * 2 + 2}'
            : PlayerState.formatTeamInitials(m1, m2);
        final teamName = rawTeam.isEmpty ? autoInitialsLabel : rawTeam;
        players.add(PlayerState(
          id: 'team_${t + 1}',
          name: teamName,
          initial: _cleanInitial(teamName, 'D${t + 1}'),
          memberNames: [m1, m2],
        ));
      }
    } else {
      for (var i = 0; i < _playerCount; i++) {
        final rawName = _nameCtrls[i].text.trim();
        final fallbackInitial = rawName.isNotEmpty
            ? rawName.substring(0, 1).toUpperCase()
            : _defaultInitials[i];
        final init = _initialManuallyEdited[i]
            ? _cleanInitial(_initialCtrls[i].text, fallbackInitial)
            : fallbackInitial;
        final name = rawName.isEmpty ? 'Jog. ${i + 1}' : rawName;
        players.add(PlayerState(
          id: 'p${i + 1}',
          name: name,
          initial: init,
        ));
      }
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GameScreen(
          players: players,
          mode: _mode,
          initialSettings: BozoSettings(
            embaixoInputMode: _embaixoMode,
            strictQuadradaExactlyFour: _strictQuadradaExactlyFour,
            deBocaOnAnyFullCupRoll: _deBocaOnAnyFullCupRoll,
            winByThreeGenerals: _winByThreeGenerals,
          ),
        ),
      ),
    );
  }

  String _cleanInitial(String raw, String fallback) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return fallback;
    return trimmed.substring(0, trimmed.length >= 2 ? 2 : 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final activeSlots = _mode == GameMode.playerVsBot ? 1 : _playerCount;

    return Scaffold(
      body: PaperBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                // Handwritten blue-pen title
                Center(
                  child: Column(
                    children: [
                      Text(
                        'Bozó Cuiabá',
                        style: PenTheme.initialScript(
                          size: 48,
                          color: PenTheme.inkBlue,
                        ),
                      ),
                      Text(
                        'Pontuação curta • Caneta azul no papel',
                        style: PenTheme.handwriting(
                          size: 16,
                          color: PenTheme.inkBlueSoft,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                // Game mode selector: Player x Bot, Player x Player, or Doubles (human-only)
                Text(
                  'Modo de jogo',
                  style: PenTheme.handwriting(
                    size: 20,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: PenButton(
                        label: 'Jogador × Xômano',
                        icon: Icons.smart_toy_outlined,
                        filled: _mode == GameMode.playerVsBot,
                        onTap: () => setState(() => _mode = GameMode.playerVsBot),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: PenButton(
                        label: 'Jogador × Jogador',
                        icon: Icons.people_outline,
                        filled: _mode == GameMode.playerVsPlayer,
                        onTap: () =>
                            setState(() => _mode = GameMode.playerVsPlayer),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                PenButton(
                  label: 'Duplas (2 duplas • só humanos)',
                  icon: Icons.groups_outlined,
                  compact: true,
                  filled: _mode == GameMode.doubles,
                  onTap: () => setState(() => _mode = GameMode.doubles),
                ),

                if (_mode == GameMode.playerVsPlayer) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(
                        'Jogadores:',
                        style: PenTheme.handwriting(size: 18),
                      ),
                      const SizedBox(width: 10),
                      for (final count in [2, 3, 4]) ...[
                        PenButton(
                          label: '$count',
                          compact: true,
                          filled: _playerCount == count,
                          onTap: () => setState(() => _playerCount = count),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ],

                const SizedBox(height: 18),

                if (_mode == GameMode.doubles) ...[
                  Text(
                    'Duplas na tabela',
                    style: PenTheme.handwriting(
                      size: 20,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (var t = 0; t < 2; t++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.68),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: PenTheme.inkBlue.withValues(alpha: 0.4),
                          width: 1.4,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _teamNameCtrls[t],
                            textCapitalization: TextCapitalization.words,
                            style: PenTheme.handwriting(
                              size: 19,
                              weight: FontWeight.w700,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Nome da Dupla ${t + 1} (opcional)',
                              hintStyle: PenTheme.handwriting(
                                size: 17,
                                color: PenTheme.inkBlueGhost,
                              ),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                              enabledBorder: const UnderlineInputBorder(
                                borderSide: BorderSide(
                                  color: PenTheme.inkBlueSoft,
                                  width: 1.4,
                                ),
                              ),
                              focusedBorder: const UnderlineInputBorder(
                                borderSide: BorderSide(
                                  color: PenTheme.inkBlue,
                                  width: 2.0,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _doublesMemberCtrls[t * 2],
                                  textCapitalization: TextCapitalization.words,
                                  style: PenTheme.handwriting(size: 17),
                                  decoration: InputDecoration(
                                    hintText: '1º jogador (Jog. ${t * 2 + 1})',
                                    hintStyle: PenTheme.handwriting(
                                      size: 15,
                                      color: PenTheme.inkBlueGhost,
                                    ),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 8,
                                    ),
                                    enabledBorder: const UnderlineInputBorder(
                                      borderSide: BorderSide(
                                        color: PenTheme.inkBlueGhost,
                                        width: 1.2,
                                      ),
                                    ),
                                    focusedBorder: const UnderlineInputBorder(
                                      borderSide: BorderSide(
                                        color: PenTheme.inkBlue,
                                        width: 1.8,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _doublesMemberCtrls[t * 2 + 1],
                                  textCapitalization: TextCapitalization.words,
                                  style: PenTheme.handwriting(size: 17),
                                  decoration: InputDecoration(
                                    hintText: '2º jogador (Jog. ${t * 2 + 2})',
                                    hintStyle: PenTheme.handwriting(
                                      size: 15,
                                      color: PenTheme.inkBlueGhost,
                                    ),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 8,
                                    ),
                                    enabledBorder: const UnderlineInputBorder(
                                      borderSide: BorderSide(
                                        color: PenTheme.inkBlueGhost,
                                        width: 1.2,
                                      ),
                                    ),
                                    focusedBorder: const UnderlineInputBorder(
                                      borderSide: BorderSide(
                                        color: PenTheme.inkBlue,
                                        width: 1.8,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ] else ...[
                  // Player names (displayed above each `#` grid, up to 7 chars + ellipsis)
                  Text(
                    'Jogadores na tabela',
                    style: PenTheme.handwriting(
                      size: 20,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < activeSlots; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 62,
                            child: TextField(
                              controller: _initialCtrls[i],
                              onChanged: (v) => _onInitialChanged(i, v),
                              maxLength: 2,
                              textAlign: TextAlign.center,
                              textCapitalization: TextCapitalization.characters,
                              style: PenTheme.initialScript(
                                size: 30,
                                color: PenTheme.inkBlue,
                              ),
                              decoration: InputDecoration(
                                counterText: '',
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                  horizontal: 6,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(
                                    color: PenTheme.inkBlue,
                                    width: 1.6,
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(
                                    color: PenTheme.inkBlueDark,
                                    width: 2.2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _nameCtrls[i],
                              onChanged: (v) => _onNameChanged(i, v),
                              textCapitalization: TextCapitalization.words,
                              style: PenTheme.handwriting(size: 19),
                              decoration: InputDecoration(
                                hintText: 'Nome do jogador ${i + 1}',
                                hintStyle: PenTheme.handwriting(
                                  size: 17,
                                  color: PenTheme.inkBlueGhost,
                                ),
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                enabledBorder: const UnderlineInputBorder(
                                  borderSide: BorderSide(
                                    color: PenTheme.inkBlueSoft,
                                    width: 1.5,
                                  ),
                                ),
                                focusedBorder: const UnderlineInputBorder(
                                  borderSide: BorderSide(
                                    color: PenTheme.inkBlue,
                                    width: 2.2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],

                const SizedBox(height: 12),

                // Embaixo voice vs manual toggle
                Text(
                  'Pedido de "Embaixo"',
                  style: PenTheme.handwriting(
                    size: 20,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: PenButton(
                        label: 'Voz + Botão',
                        subtitle: 'Grite "Embaixo!"',
                        icon: Icons.mic_none,
                        compact: true,
                        filled:
                            _embaixoMode == EmbaixoInputMode.voiceAndButton,
                        onTap: () => setState(
                          () => _embaixoMode = EmbaixoInputMode.voiceAndButton,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: PenButton(
                        label: 'Só Botão',
                        subtitle: 'Sem microfone',
                        icon: Icons.touch_app_outlined,
                        compact: true,
                        filled: _embaixoMode == EmbaixoInputMode.manualOnly,
                        onTap: () => setState(
                          () => _embaixoMode = EmbaixoInputMode.manualOnly,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Optional house rules (apply to individual & doubles matches)
                Text(
                  'Regras opcionais',
                  style: PenTheme.handwriting(
                    size: 20,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Material(
                  color: Colors.white.withValues(alpha: 0.68),
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: PenTheme.inkBlue.withValues(alpha: 0.35),
                      width: 1.3,
                    ),
                  ),
                  child: Column(
                    children: [
                      SwitchListTile(
                        dense: true,
                        activeThumbColor: PenTheme.inkBlue,
                        title: Text(
                          'Quadrada só com 4 faces iguais',
                          style: PenTheme.handwriting(
                            size: 17,
                            weight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          '5 iguais não valem Quadrada (pode devolver 1 dado ao copo)',
                          style: PenTheme.handwriting(
                            size: 13,
                            color: PenTheme.inkBlueSoft,
                          ),
                        ),
                        value: _strictQuadradaExactlyFour,
                        onChanged: (v) =>
                            setState(() => _strictQuadradaExactlyFour = v),
                      ),
                      Divider(
                        height: 1,
                        color: PenTheme.inkBlue.withValues(alpha: 0.16),
                      ),
                      SwitchListTile(
                        dense: true,
                        activeThumbColor: PenTheme.inkBlue,
                        title: Text(
                          '"De boca" em qualquer jogada',
                          style: PenTheme.handwriting(
                            size: 17,
                            weight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          'Vale de boca (1ª, 2ª ou 3ª) com os 5 dados no copo',
                          style: PenTheme.handwriting(
                            size: 13,
                            color: PenTheme.inkBlueSoft,
                          ),
                        ),
                        value: _deBocaOnAnyFullCupRoll,
                        onChanged: (v) =>
                            setState(() => _deBocaOnAnyFullCupRoll = v),
                      ),
                      Divider(
                        height: 1,
                        color: PenTheme.inkBlue.withValues(alpha: 0.16),
                      ),
                      SwitchListTile(
                        dense: true,
                        activeThumbColor: PenTheme.inkBlue,
                        title: Text(
                          'Vitória automática com 3 Generais',
                          style: PenTheme.handwriting(
                            size: 17,
                            weight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          '1 na casa General + 2 nas casas de 1 a 6 vence na hora',
                          style: PenTheme.handwriting(
                            size: 13,
                            color: PenTheme.inkBlueSoft,
                          ),
                        ),
                        value: _winByThreeGenerals,
                        onChanged: (v) =>
                            setState(() => _winByThreeGenerals = v),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Quick Cuiabá short-scoring reference card
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: PenTheme.inkBlue.withValues(alpha: 0.35),
                      width: 1.3,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pontuação curta (Cuiabá):',
                        style: PenTheme.handwriting(
                          size: 17,
                          weight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '• Às a Sena: soma dos dados iguais\n'
                        '• Fu: 10 (15 de boca)  • Seguida: 20 (25 de boca)\n'
                        '• Quadrada${_strictQuadradaExactlyFour ? ' (só 4 iguais)' : ''}: 30 (35 de boca)  • General: 40\n'
                        '• General de boca (se General aberto): vence na hora!'
                        '${_deBocaOnAnyFullCupRoll ? '\n• De boca: vale em qualquer jogada com os 5 dados no copo' : ''}'
                        '${_winByThreeGenerals ? '\n• 3 Generais (General + 2 em 1–6): vence na hora!' : ''}',
                        style: PenTheme.handwriting(
                          size: 15,
                          color: PenTheme.inkBlueDark.withValues(alpha: 0.85),
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                PenButton(
                  label: 'Começar Partida',
                  icon: Icons.casino_outlined,
                  filled: true,
                  onTap: _startGame,
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
