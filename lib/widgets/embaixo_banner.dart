import 'package:material_ui/material_ui.dart';

import '../theme/pen_theme.dart';

/// Immediate visual banner shown whenever "Embaixo!" is active (especially
/// when triggered by microphone), offering a one-tap "Não pedi / Desfazer"
/// recovery button so misrecognized voice triggers never ruin a throw.
class EmbaixoAlertBanner extends StatelessWidget {
  const EmbaixoAlertBanner({
    super.key,
    required this.triggeredByVoice,
    required this.heardTranscript,
    required this.canUndo,
    required this.onUndo,
    this.isRevealed = false,
    this.onSwitchToManualOnly,
  });

  final bool triggeredByVoice;
  final String? heardTranscript;
  final bool canUndo;
  final bool isRevealed;
  final VoidCallback onUndo;
  final VoidCallback? onSwitchToManualOnly;

  @override
  Widget build(BuildContext context) {
    final String headline = isRevealed
        ? (triggeredByVoice
            ? 'Voz pediu "EMBAIXO" — dados já virados!'
            : 'EMBAIXO aplicado — dados já virados!')
        : (triggeredByVoice
            ? 'Voz detectou "EMBAIXO!"'
            : 'EMBAIXO ativado (valerá a face de baixo)');

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: triggeredByVoice ? PenTheme.inkAlert : PenTheme.inkGold,
          width: 1.8,
        ),
      ),
      child: Row(
        children: [
          Icon(
            triggeredByVoice ? Icons.mic : Icons.flip_camera_android_rounded,
            color: triggeredByVoice ? PenTheme.inkAlert : PenTheme.inkGold,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  headline,
                  style: PenTheme.handwriting(
                    size: 16,
                    weight: FontWeight.w700,
                    color: triggeredByVoice
                        ? PenTheme.inkAlert
                        : PenTheme.inkGold,
                    height: 1.05,
                  ),
                ),
                if (triggeredByVoice &&
                    heardTranscript != null &&
                    heardTranscript!.isNotEmpty)
                  Text(
                    'Ouvido: "$heardTranscript" — Foi engano?',
                    style: PenTheme.handwriting(
                      size: 13,
                      color: PenTheme.inkBlueDark.withValues(alpha: 0.78),
                      height: 1.1,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (canUndo) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onUndo,
              style: TextButton.styleFrom(
                backgroundColor: PenTheme.inkAlert.withValues(alpha: 0.12),
                foregroundColor: PenTheme.inkAlert,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                  side: const BorderSide(color: PenTheme.inkAlert, width: 1.3),
                ),
              ),
              child: Text(
                'Não pedi',
                style: PenTheme.handwriting(
                  size: 15,
                  weight: FontWeight.w700,
                  color: PenTheme.inkAlert,
                  height: 1.0,
                ),
              ),
            ),
          ],
          if (triggeredByVoice && onSwitchToManualOnly != null) ...[
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'Desativar microfone (só botão manual)',
              onPressed: onSwitchToManualOnly,
              icon: const Icon(
                Icons.mic_off_outlined,
                size: 19,
                color: PenTheme.inkBlueSoft,
              ),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            ),
          ],
        ],
      ),
    );
  }
}
