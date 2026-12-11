import 'package:flutter/material.dart';
import 'package:showcaseview/showcaseview.dart';

import '../theme/stikio_theme.dart';

/// [Showcase] aux couleurs Stikio. [showcaseKey] doit être la clé passée à
/// [ShowcaseView.startShowCase] (pas le `Key` du wrapper).
class StikioShowcase extends StatelessWidget {
  const StikioShowcase({
    super.key,
    required this.showcaseKey,
    required this.title,
    required this.description,
    required this.child,
    this.targetPadding = const EdgeInsets.all(4),
  });

  final GlobalKey showcaseKey;
  final String title;
  final String description;
  final Widget child;
  final EdgeInsets targetPadding;

  @override
  Widget build(BuildContext context) {
    return Showcase(
      key: showcaseKey,
      title: title,
      description: description,
      targetPadding: targetPadding,
      targetBorderRadius: BorderRadius.circular(StikioRadius.lg),
      tooltipBorderRadius: BorderRadius.circular(StikioRadius.lg),
      tooltipBackgroundColor: StikioColors.white,
      textColor: StikioColors.encre,
      titleTextStyle: StikioTypography.bodyBold(context).copyWith(fontSize: 15),
      descTextStyle: StikioTypography.body(context).copyWith(
        fontSize: 13.5,
        color: StikioColors.encreDouce,
        height: 1.35,
      ),
      tooltipPadding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      overlayColor: StikioColors.encre,
      overlayOpacity: 0.55,
      child: child,
    );
  }
}
