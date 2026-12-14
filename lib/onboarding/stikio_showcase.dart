import '../l10n/locale_controller.dart';

import 'package:flutter/material.dart';
import 'package:showcaseview/showcaseview.dart';

import '../theme/stikio_theme.dart';
import 'onboarding.dart';

/// Bulle de guide aux couleurs Stikio, avec deux choix : « Passer tout » et
/// [nextLabel] (« Suivant » par défaut). Toucher la cible :
/// - avec [onTargetTap] : fait l'action du bouton (ex. ouvrir « Créer ») et
///   laisse le guide de l'écran suivant prendre le relais ;
/// - sans : passe à la bulle suivante.
///
/// [showcaseKey] est la clé passée à `Onboarding.start` (pas le `Key` du widget).
class StikioShowcase extends StatelessWidget {
  const StikioShowcase({
    super.key,
    required this.showcaseKey,
    required this.title,
    required this.description,
    required this.child,
    this.nextLabel,
    this.onTargetTap,
    this.targetPadding = const EdgeInsets.all(4),
    this.targetRadius = StikioRadius.lg,
  });

  final GlobalKey showcaseKey;
  final String title;
  final String description;
  final Widget child;
  final String? nextLabel;
  final VoidCallback? onTargetTap;
  final EdgeInsets targetPadding;
  final double targetRadius;

  @override
  Widget build(BuildContext context) {
    if (!Onboarding.isRegistered) return child;
    final action = onTargetTap;
    return Showcase(
      key: showcaseKey,
      title: title,
      description: description,
      targetPadding: targetPadding,
      targetBorderRadius: BorderRadius.circular(targetRadius),
      tooltipBorderRadius: BorderRadius.circular(StikioRadius.lg),
      tooltipBackgroundColor: StikioColors.white,
      textColor: StikioColors.encre,
      titleTextStyle: StikioTypography.bodyBold(
        context,
        color: StikioColors.encre,
      ).copyWith(fontSize: 16),
      descTextStyle: StikioTypography.body(
        context,
        color: StikioColors.encreDouce,
      ).copyWith(fontSize: 14, height: 1.35),
      titleAlignment: Alignment.centerLeft,
      descriptionAlignment: Alignment.centerLeft,
      tooltipPadding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      overlayColor: StikioColors.encre,
      overlayOpacity: 0.6,
      disposeOnTap: action == null ? null : true,
      onTargetClick: action == null ? null : () => Onboarding.leaveFor(action),
      tooltipActionConfig: const TooltipActionConfig(
        position: TooltipActionPosition.inside,
        alignment: MainAxisAlignment.spaceBetween,
        actionGap: 12,
        gapBetweenContentAndAction: 14,
        crossAxisAlignment: CrossAxisAlignment.center,
      ),
      tooltipActions: [
        // Couleurs toujours données : sans fond, le paquet prend la couleur
        // primaire du thème (violet), et le texte violet y disparaissait.
        TooltipActionButton(
          type: TooltipDefaultActionType.skip,
          name: context.l.skipAll,
          backgroundColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          textStyle: StikioTypography.bodyBold(
            context,
            color: StikioColors.encreDouce,
          ).copyWith(fontSize: 14),
          onTap: Onboarding.skipAll,
        ),
        TooltipActionButton(
          type: TooltipDefaultActionType.next,
          name: nextLabel ?? context.l.next,
          backgroundColor: StikioColors.violet,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          borderRadius: BorderRadius.circular(StikioRadius.pill),
          textStyle: StikioTypography.bodyBold(
            context,
            color: StikioColors.white,
          ).copyWith(fontSize: 14),
        ),
      ],
      child: child,
    );
  }
}
