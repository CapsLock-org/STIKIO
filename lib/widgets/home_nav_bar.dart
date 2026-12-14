import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/locale_controller.dart';
import '../theme/stikio_theme.dart';

/// Barre du bas de l'accueil, façon Pinterest : trois tuiles qui flottent
/// au-dessus du contenu (Stickers · Créer · Sons), icônes seules. L'onglet
/// ouvert est violet (icône pleine, blanche), l'autre blanc (icône au trait) ;
/// « + » au milieu reste jaune, avec la tranche des boutons Stikio.
///
/// À poser dans `Scaffold(extendBody: true)` : le contenu défile sous les
/// tuiles, et `MediaQuery.paddingOf(context).bottom` donne, dans le corps,
/// la place à laisser en bas pour que la fin des listes reste visible.
class HomeNavBar extends StatelessWidget {
  const HomeNavBar({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onCreate,
    this.stickersShowcase,
    this.createShowcase,
    this.soundsShowcase,
  });

  /// Onglet ouvert : 0 = Stickers, 1 = Sons.
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onCreate;

  /// Enveloppes Showcase optionnelles (tour d'accueil).
  final Widget Function(Widget child)? stickersShowcase;
  final Widget Function(Widget child)? createShowcase;
  final Widget Function(Widget child)? soundsShowcase;

  /// Côté d'une tuile.
  static const double tileSize = 52;

  /// Écart entre deux tuiles.
  static const double gap = 8;

  /// Marge sous les tuiles, au-dessus de la barre de gestes.
  static const double bottomGap = 16;

  static const double radius = 14;

  static Widget _wrap(Widget Function(Widget child)? wrap, Widget child) =>
      wrap == null ? child : wrap(child);

  @override
  Widget build(BuildContext context) {
    void openTab(int i) {
      HapticFeedback.selectionClick();
      onSelect(i);
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: bottomGap),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _wrap(
              stickersShowcase,
              _NavTile(
                label: context.l.navStickers,
                icon: Icons.collections_bookmark_outlined,
                selectedIcon: Icons.collections_bookmark_rounded,
                selected: selected == 0,
                onTap: () => openTab(0),
              ),
            ),
            const SizedBox(width: gap),
            _wrap(
              createShowcase,
              _NavTile(
                label: context.l.createSticker,
                icon: Icons.add_rounded,
                color: StikioColors.soleil,
                relief: StikioColors.soleilDark,
                // Le « + » est plus maigre que les autres pictos à taille égale.
                iconSize: 30,
                onTap: () {
                  HapticFeedback.mediumImpact();
                  onCreate();
                },
              ),
            ),
            const SizedBox(width: gap),
            _wrap(
              soundsShowcase,
              _NavTile(
                label: context.l.navSounds,
                icon: Icons.library_music_outlined,
                selectedIcon: Icons.library_music_rounded,
                selected: selected == 1,
                onTap: () => openTab(1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tuile aux coins doux, ombre légère ; rétrécit un peu sous le doigt.
/// Un appui long affiche son nom.
class _NavTile extends StatefulWidget {
  const _NavTile({
    required this.label,
    required this.icon,
    required this.onTap,
    this.selectedIcon,
    this.selected,
    this.color,
    this.relief,
    this.iconSize = 26,
  });

  final String label;
  final IconData icon;

  /// Icône pleine de l'onglet ouvert.
  final IconData? selectedIcon;

  /// `null` pour une action (Créer), sinon onglet ouvert ou non.
  final bool? selected;

  /// Fond d'une action ; un onglet est violet s'il est ouvert, blanc sinon.
  final Color? color;

  /// Tranche sous la tuile, comme sous les boutons de Stikio.
  final Color? relief;

  final double iconSize;
  final VoidCallback onTap;

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  static const Duration _fade = Duration(milliseconds: 180);

  static const ShapeBorder _shape = RoundedSuperellipseBorder(
    borderRadius: BorderRadius.all(Radius.circular(HomeNavBar.radius)),
  );

  static const List<BoxShadow> _softShadow = [
    BoxShadow(color: Color(0x1A1B1033), blurRadius: 14, offset: Offset(0, 4)),
    BoxShadow(color: Color(0x0F1B1033), blurRadius: 2, offset: Offset(0, 1)),
  ];

  bool _pressed = false;

  void _press(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.selected ?? false;
    final background =
        widget.color ?? (on ? StikioColors.violet : StikioColors.white);
    final foreground = on ? StikioColors.white : StikioColors.encre;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      // excludeSemantics retire aussi le toucher du GestureDetector : on le
      // redonne ici pour TalkBack.
      onTap: widget.onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: widget.label,
        preferBelow: false,
        excludeFromSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.9 : 1,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: _fade,
              curve: Curves.easeOut,
              width: HomeNavBar.tileSize,
              height: HomeNavBar.tileSize,
              decoration: ShapeDecoration(
                color: background,
                shape: _shape,
                shadows: [
                  ..._softShadow,
                  if (widget.relief case final relief?)
                    BoxShadow(color: relief, offset: const Offset(0, 3)),
                ],
              ),
              // L'icône change de couleur au même rythme que le fond.
              child: TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: foreground),
                duration: _fade,
                curve: Curves.easeOut,
                builder: (context, color, _) => Icon(
                  on ? widget.selectedIcon ?? widget.icon : widget.icon,
                  size: widget.iconSize,
                  color: color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
