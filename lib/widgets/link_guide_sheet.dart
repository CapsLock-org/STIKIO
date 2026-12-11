import 'package:flutter/material.dart';

import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';

enum LinkGuideChoice {
  /// Revenir dans l'appli d'origine pour enregistrer la vidéo.
  back,

  /// La vidéo est déjà enregistrée : ouvrir la galerie.
  pick,
}

/// Lien de vidéo partagé (TikTok…) : Stikio ne télécharge pas depuis un lien.
/// Explique comment enregistrer la vidéo, puis la reprendre dans la galerie.
/// [source] est le nom de l'appli (« TikTok »), ou null si inconnue.
Future<LinkGuideChoice?> showLinkGuideSheet(
  BuildContext context, {
  String? source,
}) {
  final app = source ?? 'l’appli';
  final save = source == 'TikTok'
      ? 'Partager, puis Enregistrer la vidéo'
      : 'enregistre la vidéo';
  return showModalBottomSheet<LinkGuideChoice>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Padding(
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
                source == null ? 'Vidéo d’un lien' : 'Vidéo $source',
                style: StikioTypography.title(ctx),
              ),
              const SizedBox(height: 6),
              Text(
                'Enregistre d’abord la vidéo sur ton téléphone.',
                style: StikioTypography.body(
                  ctx,
                  color: StikioColors.encreDouce,
                ),
              ),
              const SizedBox(height: 16),
              _Step(number: 1, text: 'Dans $app : $save'),
              const SizedBox(height: 10),
              const _Step(number: 2, text: 'Reviens ici : la galerie s’ouvre'),
              const SizedBox(height: 20),
              StickerButton(
                label: source == null ? 'Retour' : 'Retour à $source',
                expanded: true,
                onPressed: () => Navigator.pop(ctx, LinkGuideChoice.back),
              ),
              const SizedBox(height: 10),
              StickerButton(
                label: 'Déjà enregistrée',
                variant: StickerButtonVariant.secondary,
                expanded: true,
                onPressed: () => Navigator.pop(ctx, LinkGuideChoice.pick),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text});
  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: StikioColors.lavande,
            shape: BoxShape.circle,
          ),
          child: Text(
            '$number',
            style: StikioTypography.bodyBold(
              context,
              color: StikioColors.violet,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: StikioTypography.bodyBold(context))),
      ],
    );
  }
}
