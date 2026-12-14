import '../l10n/locale_controller.dart';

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
  final app = source ?? context.l.linkAppGeneric;
  final save = source == 'TikTok'
      ? context.l.linkSaveTikTok
      : context.l.linkSaveOther;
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
                source == null
                    ? ctx.l.linkVideoGeneric
                    : ctx.l.linkVideoFrom(source),
                style: StikioTypography.title(ctx),
              ),
              const SizedBox(height: 6),
              Text(
                ctx.l.linkSaveFirst,
                style: StikioTypography.body(
                  ctx,
                  color: StikioColors.encreDouce,
                ),
              ),
              const SizedBox(height: 16),
              _Step(number: 1, text: ctx.l.linkStep1(app, save)),
              const SizedBox(height: 10),
              _Step(number: 2, text: ctx.l.linkStep2),
              const SizedBox(height: 20),
              StickerButton(
                label: source == null ? ctx.l.back : ctx.l.backTo(source),
                expanded: true,
                onPressed: () => Navigator.pop(ctx, LinkGuideChoice.back),
              ),
              const SizedBox(height: 10),
              StickerButton(
                label: ctx.l.alreadySaved,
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
