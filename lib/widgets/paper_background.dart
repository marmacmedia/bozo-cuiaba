import 'package:material_ui/material_ui.dart';

import '../theme/pen_theme.dart';

/// Clean white sulfite paper background with ultra-subtle notebook warmth.
class PaperBackground extends StatelessWidget {
  const PaperBackground({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            PenTheme.paperWhite,
            Color(0xFFF7F5EE),
            PenTheme.paperWhite,
          ],
        ),
      ),
      child: child,
    );
  }
}
