import '../l10n/locale_controller.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/stikio_theme.dart';

/// Kit d'interface du studio, inspiré de PixelLab et ibisPaint : une barre
/// d'outils (icône + un mot), un panneau d'options en rangées défilantes,
/// aucune phrase d'explication.

/// Palette commune : texte, contour, fond, pinceau.
const List<Color> kStikioPalette = [
  StikioColors.white,
  StikioColors.encre,
  StikioColors.violet,
  StikioColors.soleil,
  Color(0xFFFF7A1A),
  StikioColors.erreur,
  Color(0xFFFF4FA3),
  StikioColors.lavande,
  Color(0xFF2D6BFF),
  Color(0xFF00B4D8),
  StikioColors.succes,
  Color(0xFF8B5A2B),
];

TextStyle _label({
  required bool strong,
  required Color color,
  double size = 11.5,
}) => GoogleFonts.dmSans(
  fontSize: size,
  height: 1.2,
  fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
  color: color,
);

class ToolBarItem {
  const ToolBarItem({
    required this.icon,
    required this.label,
    this.dot = false,
  });
  final IconData icon;
  final String label;

  /// Pastille : l'outil contient déjà quelque chose (ex. un son attaché).
  final bool dot;
}

/// Barre d'outils du bas : un outil actif à la fois.
class EditorToolBar extends StatelessWidget {
  const EditorToolBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
    this.wrapItem,
  });

  final List<ToolBarItem> items;
  final int selected;
  final ValueChanged<int> onSelect;

  /// Enveloppe d'un bouton (ex. bulle du guide de prise en main).
  final Widget Function(int index, Widget button)? wrapItem;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) Expanded(child: _wrap(i)),
      ],
    );
  }
}

extension on EditorToolBar {
  Widget _wrap(int i) {
    final button = _ToolBarButton(
      item: items[i],
      selected: i == selected,
      onTap: () {
        HapticFeedback.selectionClick();
        onSelect(i);
      },
    );
    return wrapItem?.call(i, button) ?? button;
  }
}

class _ToolBarButton extends StatelessWidget {
  const _ToolBarButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final ToolBarItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? StikioColors.violet : StikioColors.encreDouce;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 62,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                width: 54,
                height: 30,
                decoration: BoxDecoration(
                  color: selected ? StikioColors.lavande : Colors.transparent,
                  borderRadius: BorderRadius.circular(StikioRadius.pill),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    Icon(item.icon, size: 22, color: color),
                    if (item.dot)
                      Positioned(
                        right: 12,
                        top: 3,
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: StikioColors.soleil,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: StikioColors.white,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _label(strong: selected, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum ToolTone { normal, accent, record }

/// Tuile d'action : grande icône + un mot (ou un emoji).
class ToolTile extends StatelessWidget {
  const ToolTile({
    super.key,
    required this.label,
    this.icon,
    this.emoji,
    this.preview,
    this.onTap,
    this.active = false,
    this.busy = false,
    this.tone = ToolTone.normal,
  });

  final String label;
  final IconData? icon;
  final String? emoji;

  /// Aperçu dessiné à la place de l'icône (police, filtre…).
  final Widget? preview;
  final VoidCallback? onTap;

  /// Outil ou option en cours (fond violet).
  final bool active;
  final bool busy;
  final ToolTone tone;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    Color bg;
    Color fg;
    if (active) {
      bg = StikioColors.violet;
      fg = StikioColors.white;
    } else {
      switch (tone) {
        case ToolTone.record:
          bg = StikioColors.erreur;
          fg = StikioColors.white;
        case ToolTone.accent:
          bg = StikioColors.soleil;
          fg = StikioColors.encre;
        case ToolTone.normal:
          bg = StikioColors.lavande;
          fg = StikioColors.encre;
      }
    }
    if (onTap == null) {
      bg = StikioColors.lavandeDisabled;
      fg = StikioColors.textDisabled;
    }
    final action = onTap;
    final VoidCallback? tap = enabled && action != null
        ? () {
            HapticFeedback.selectionClick();
            action();
          }
        : null;
    return Semantics(
      button: true,
      enabled: enabled,
      selected: active,
      label: label,
      onTap: tap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap,
        child: SizedBox(
          width: 64,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(StikioRadius.lg),
                ),
                child: busy
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: fg,
                        ),
                      )
                    : preview ??
                          (emoji != null
                              ? Text(
                                  emoji!,
                                  style: const TextStyle(fontSize: 25),
                                )
                              : Icon(icon, size: 24, color: fg)),
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: _label(
                  strong: active,
                  color: onTap == null
                      ? StikioColors.textDisabled
                      : (active ? StikioColors.violet : StikioColors.encre),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rangée défilante horizontale (tuiles, puces…).
class ToolRow extends StatelessWidget {
  const ToolRow({
    super.key,
    required this.children,
    this.spacing = 6,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
  });

  final List<Widget> children;
  final double spacing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(width: spacing),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Une seule rangée de pastilles de couleur.
class ColorDots extends StatelessWidget {
  const ColorDots({
    super.key,
    required this.selected,
    required this.onSelect,
    this.colors = kStikioPalette,
    this.allowNone = false,
    this.size = 32,
  });

  final Color? selected;
  final ValueChanged<Color?> onSelect;
  final List<Color> colors;

  /// Première pastille « aucune » (fond transparent).
  final bool allowNone;
  final double size;

  @override
  Widget build(BuildContext context) {
    Widget dot(Color? c) {
      final isSel = c == null ? selected == null : selected == c;
      return Semantics(
        button: true,
        selected: isSel,
        label: c == null ? context.l.noColor : context.l.color,
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onSelect(c);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: size + 10,
            height: size + 10,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isSel ? StikioColors.violet : Colors.transparent,
                width: 2.5,
              ),
            ),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: c ?? StikioColors.white,
                shape: BoxShape.circle,
                border: Border.all(
                  color: StikioColors.encre.withValues(alpha: 0.14),
                ),
              ),
              child: c == null
                  ? const Icon(
                      Icons.block_rounded,
                      size: 18,
                      color: StikioColors.erreur,
                    )
                  : null,
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [if (allowNone) dot(null), for (final c in colors) dot(c)],
      ),
    );
  }
}

/// Curseur compact : icône à gauche, valeur optionnelle à droite.
class CompactSlider extends StatelessWidget {
  const CompactSlider({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.valueText,
  });

  final IconData icon;

  /// Nom lu par le lecteur d'écran (pas affiché).
  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChangeEnd;
  final String? valueText;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Icon(icon, size: 20, color: StikioColors.encreDouce),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                activeTrackColor: StikioColors.violet,
                inactiveTrackColor: StikioColors.lavande,
                thumbColor: StikioColors.violet,
                overlayColor: StikioColors.violet.withValues(alpha: 0.12),
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
              ),
              child: Semantics(
                label: label,
                child: Slider(
                  value: value.clamp(min, max),
                  min: min,
                  max: max,
                  onChanged: onChanged,
                  onChangeStart: onChangeStart,
                  onChangeEnd: onChangeEnd,
                ),
              ),
            ),
          ),
          if (valueText != null)
            SizedBox(
              width: 44,
              child: Text(
                valueText!,
                textAlign: TextAlign.right,
                style: _label(
                  strong: true,
                  color: StikioColors.encreDouce,
                  size: 12.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Sous-onglets d'un outil (Police / Style / Couleur…).
class SegmentTabs extends StatelessWidget {
  const SegmentTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Semantics(
                button: true,
                selected: i == selected,
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelect(i);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == selected
                          ? StikioColors.encre
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(StikioRadius.pill),
                    ),
                    child: Text(
                      labels[i],
                      style: GoogleFonts.dmSans(
                        fontSize: 14,
                        fontWeight: i == selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: i == selected
                            ? StikioColors.white
                            : StikioColors.encreDouce,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Puce d'option compacte (effets de voix, vitesse…).
class OptionChip extends StatelessWidget {
  const OptionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.leading,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Emoji devant le mot.
  final String? leading;

  /// Ou icône devant le mot.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? StikioColors.violet : StikioColors.lavande,
            borderRadius: BorderRadius.circular(StikioRadius.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[
                Text(leading!, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 5),
              ] else if (icon != null) ...[
                Icon(
                  icon,
                  size: 17,
                  color: selected ? StikioColors.white : StikioColors.encre,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: GoogleFonts.dmSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? StikioColors.white : StikioColors.encre,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
