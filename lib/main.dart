import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'screens/setup_screen.dart';
import 'theme/pen_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  runApp(const BozoCuiabaApp());
}

class BozoCuiabaApp extends StatelessWidget {
  const BozoCuiabaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bozó Cuiabá',
      debugShowCheckedModeBanner: false,
      theme: PenTheme.buildTheme(),
      home: const SetupScreen(),
    );
  }
}
