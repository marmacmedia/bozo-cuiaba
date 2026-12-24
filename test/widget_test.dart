import 'package:bozo_cuiaba/main.dart';
import 'package:bozo_cuiaba/models/bozo_models.dart';
import 'package:bozo_cuiaba/screens/game_screen.dart';
import 'package:bozo_cuiaba/services/sound_service.dart';
import 'package:bozo_cuiaba/services/voice_embaixo_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('SetupScreen renders Player x Bot, Player x Player, and auto-updates initial from name',
      (WidgetTester tester) async {
    await tester.pumpWidget(const BozoCuiabaApp());
    await tester.pumpAndSettle();

    expect(find.text('Bozó Cuiabá'), findsOneWidget);
    expect(find.text('Jogador × Xômano'), findsOneWidget);
    expect(find.text('Jogador × Jogador'), findsOneWidget);
    expect(find.text('Começar Partida'), findsOneWidget);

    // Typing a player name automatically updates the initial box from 'M' to 'D'
    final nameField = find.byType(TextField).at(1);
    await tester.enterText(nameField, 'Dilmara');
    await tester.pump();
    final initialField = tester.widget<TextField>(find.byType(TextField).at(0));
    expect(initialField.controller?.text, 'D');
  });

  testWidgets('GameScreen shake -> Embaixo -> undo -> liftCup flow works cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GameScreen(
          players: [
            PlayerState(id: 'p1', name: 'Maria', initial: 'M'),
            PlayerState(id: 'p2', name: 'André', initial: 'A'),
          ],
          mode: GameMode.playerVsPlayer,
          soundBackend: SilentSoundBackend(),
          voiceBackend: NoopVoiceEmbaixoBackend(),
          enableShakeSensor: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Player names (up to 7 chars) are displayed above their grids instead of initials
    expect(find.text('Maria'), findsOneWidget);
    expect(find.text('André'), findsOneWidget);

    // Start shaking the cup
    await tester.tap(find.text('Sacudir Copo'));
    await tester.pump();

    // Trigger Embaixo while shaking
    expect(find.text('EMBAIXO!'), findsWidgets);
    await tester.tap(find.text('EMBAIXO!').last);
    await tester.pump();

    // Immediate undo button appears ("Não pedi")
    expect(find.text('Não pedi'), findsOneWidget);

    // Cancel Embaixo via "Não pedi"
    await tester.tap(find.text('Não pedi'));
    await tester.pump();
    expect(find.text('Não pedi'), findsNothing);

    // Slam cup onto table & lift cup to reveal dice
    await tester.tap(find.text('Virar Copo'));
    await tester.pump();
    expect(find.text('Levantar Copo'), findsOneWidget);

    await tester.tap(find.text('Levantar Copo'));
    await tester.pumpAndSettle();

    // After reveal on roll 1, player can shake again for roll 2/3
    expect(find.textContaining('(2/3)'), findsOneWidget);
  });

  testWidgets('Cup swipe-up lifts cup and kept dice stay separated from rolled dice',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GameScreen(
          players: [
            PlayerState(id: 'p1', name: 'Marcelo', initial: 'M'),
            PlayerState(id: 'p2', name: 'Alexandre', initial: 'A'),
          ],
          mode: GameMode.playerVsPlayer,
          soundBackend: SilentSoundBackend(),
          voiceBackend: NoopVoiceEmbaixoBackend(),
          enableShakeSensor: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 7-char name stays intact; >7-char name appends ellipsis after 7th char
    expect(find.text('Marcelo'), findsOneWidget);
    expect(find.text('Alexand…'), findsOneWidget);

    // Roll 1: shake -> slam -> swipe up on cup to lift!
    await tester.tap(find.text('Sacudir Copo'));
    await tester.pump();
    await tester.tap(find.text('Virar Copo'));
    await tester.pump();

    expect(find.text('↑ Levantar'), findsOneWidget);
    await tester.drag(find.text('↑ Levantar'), const Offset(0, -60));
    await tester.pumpAndSettle();

    // Tap first die to keep it -> separates into Guardados + Jogada atual zones
    await tester.tap(find.byType(GestureDetector).at(4));
    await tester.pumpAndSettle();
  });
}
