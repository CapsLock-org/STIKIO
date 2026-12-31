import 'package:flutter/material.dart';

import '../l10n/locale_controller.dart';
import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';

/// « Quoi de neuf » : la nouveauté de la mise à jour, montrée une seule fois
/// (voir `Onboarding.takeNews`). Vrai si l'utilisateur veut l'essayer.
Future<bool> showWhatsNewSheet(BuildContext context) async {
  final go = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: StikioColors.lavande,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              ctx.l.whatsNew,
              textAlign: TextAlign.center,
              style: StikioTypography.caption(ctx),
            ),
            const SizedBox(height: 14),
            const _VideoToSound(),
            const SizedBox(height: 18),
            Text(
              ctx.l.newsVideoSoundTitle,
              textAlign: TextAlign.center,
              style: StikioTypography.title(ctx),
            ),
            const SizedBox(height: 6),
            Text(
              ctx.l.newsVideoSoundBody,
              textAlign: TextAlign.center,
              style: StikioTypography.body(ctx),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: StickerButton(
                    label: ctx.l.later,
                    variant: StickerButtonVariant.secondary,
                    expanded: true,
                    onPressed: () => Navigator.pop(ctx, false),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: StickerButton(
                    label: ctx.l.tryIt,
                    expanded: true,
                    onPressed: () => Navigator.pop(ctx, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return go ?? false;
}

/// Une vidéo devient un son.
class _VideoToSound extends StatelessWidget {
  const _VideoToSound();

  @override
  Widget build(BuildContext context) {
    Widget tile(Color color, Widget child) => Container(
      width: 72,
      height: 72,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(StikioRadius.lg),
      ),
      child: child,
    );
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          tile(
            StikioColors.lavande,
            const Icon(
              Icons.movie_rounded,
              size: 34,
              color: StikioColors.violet,
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Icon(
              Icons.arrow_forward_rounded,
              color: StikioColors.encreDouce,
            ),
          ),
          tile(
            StikioColors.violet,
            const SoundWaveIcon(size: 34, color: StikioColors.soleil),
          ),
        ],
      ),
    );
  }
}
