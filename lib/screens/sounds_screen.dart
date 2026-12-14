import '../l10n/locale_controller.dart';

import 'package:flutter/material.dart';

import '../services/sound_library.dart';
import '../theme/stikio_theme.dart';
import '../widgets/sound_browser.dart';

/// Onglet « Sons » : enregistrer, importer, garder ses sons et bruitages,
/// puis en faire un sticker (photo ou vidéo + son).
class SoundsTab extends StatelessWidget {
  const SoundsTab({super.key, required this.library, required this.onCreate});

  final SoundLibrary library;

  /// « Créer un sticker » avec le son choisi.
  final ValueChanged<PickedSound> onCreate;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Text(context.l.sounds, style: StikioTypography.title(context)),
        ),
        Expanded(
          child: SoundBrowser(
            library: library,
            manage: true,
            actionLabel: context.l.createSticker,
            actionIcon: Icons.add_rounded,
            onUse: onCreate,
          ),
        ),
      ],
    );
  }
}
