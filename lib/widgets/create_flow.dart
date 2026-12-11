import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/sticker_models.dart';
import '../screens/editor_screen.dart';
import '../services/media_import.dart';
import '../services/pack_store.dart';
import '../services/sound_library.dart';
import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';

/// D'où part un nouveau sticker.
enum CreateSource {
  gallery('Galerie', Icons.photo_library_rounded),
  video('Vidéo', Icons.video_library_rounded),
  camera('Caméra', Icons.photo_camera_rounded),
  text('Texte', Icons.text_fields_rounded),
  express('Plusieurs', Icons.burst_mode_rounded);

  const CreateSource(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Feuille « Créer » : la galerie d'abord (comme WhatsApp) et la galerie
/// limitée aux vidéos en grand, puis les autres départs. Avec [sound], le
/// son choisi est rappelé en tête.
Future<CreateSource?> showCreateSheet(BuildContext context, {PickedSound? sound}) {
  const main = [CreateSource.gallery, CreateSource.video];
  final more = [
    CreateSource.camera,
    CreateSource.text,
    if (sound == null) CreateSource.express,
  ];
  return showModalBottomSheet<CreateSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: StikioColors.lavande,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            if (sound != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: StikioColors.encre,
                  borderRadius: BorderRadius.circular(StikioRadius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SoundWaveIcon(size: 18, color: StikioColors.soleil),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        sound.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: StikioTypography.bodyBold(ctx, color: StikioColors.white),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            _CreateRow(
              sources: main,
              height: 92,
              onTap: (s) => Navigator.pop(ctx, s),
            ),
            const SizedBox(height: 10),
            _CreateRow(
              sources: more,
              height: 72,
              onTap: (s) => Navigator.pop(ctx, s),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Une rangée de tuiles ; la galerie (s'il y en a une) en violet.
class _CreateRow extends StatelessWidget {
  const _CreateRow({required this.sources, required this.height, required this.onTap});
  final List<CreateSource> sources;
  final double height;
  final ValueChanged<CreateSource> onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < sources.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: _CreateTile(
              source: sources[i],
              primary: sources[i] == CreateSource.gallery,
              height: height,
              onTap: () => onTap(sources[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _CreateTile extends StatelessWidget {
  const _CreateTile({
    required this.source,
    required this.primary,
    required this.height,
    required this.onTap,
  });
  final CreateSource source;
  final bool primary;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    void tap() {
      HapticFeedback.selectionClick();
      onTap();
    }

    return Semantics(
      button: true,
      label: source.label,
      onTap: tap,
      excludeSemantics: true,
      child: Material(
        color: primary ? StikioColors.violet : StikioColors.lavande,
        borderRadius: BorderRadius.circular(StikioRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(StikioRadius.lg),
          onTap: tap,
          child: SizedBox(
            height: height,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  source.icon,
                  size: height >= 90 ? 30 : 26,
                  color: primary ? StikioColors.white : StikioColors.violet,
                ),
                const SizedBox(height: 8),
                Text(
                  source.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: primary ? StikioColors.white : StikioColors.encre,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ouvre la source choisie (galerie ou vidéos → « Couper » pour une vidéo,
/// caméra ou texte) puis le studio. Renvoie l'id du sticker enregistré, ou null.
/// [CreateSource.express] est géré par l'appelant (plusieurs photos).
Future<String?> createSticker(
  BuildContext context, {
  required PackStore store,
  required SoundLibrary sounds,
  required StickerPack pack,
  required CreateSource source,
  PickedSound? sound,
}) async {
  StickerSource? media;
  try {
    switch (source) {
      case CreateSource.gallery:
        media = await MediaImport.fromGallery(context);
        if (media == null) return null;
      case CreateSource.video:
        media = await MediaImport.fromVideoGallery(context);
        if (media == null) return null;
      case CreateSource.camera:
        media = await MediaImport.fromCamera();
        if (media == null) return null;
      case CreateSource.text:
        break;
      case CreateSource.express:
        return null;
    }
  } on UnsupportedError {
    if (context.mounted) _message(context, 'La vidéo est disponible sur Android.');
    return null;
  } catch (e) {
    if (context.mounted) _message(context, 'Impossible d’ouvrir ce fichier : $e', error: true);
    return null;
  }
  if (!context.mounted) return null;
  return _openEditor(
    context,
    store: store,
    sounds: sounds,
    pack: pack,
    media: media,
    sound: sound,
    startWithText: source == CreateSource.text,
  );
}

/// Création depuis le menu « Partager » d'Android : une vidéo passe par
/// « Couper », une image ouvre le studio. La copie en cache est supprimée
/// à l'annulation, après lecture (image) ou à la fermeture du studio (vidéo).
Future<String?> createStickerFromShared(
  BuildContext context, {
  required PackStore store,
  required SoundLibrary sounds,
  required StickerPack pack,
  required String path,
  required bool isVideo,
}) async {
  StickerSource? media;
  try {
    if (isVideo) {
      media = await MediaImport.fromVideo(context, path);
    } else {
      final bytes = await File(path).readAsBytes();
      await MediaImport.discardPicked(path);
      media = await MediaImport.fromImageBytes(bytes);
    }
  } catch (_) {
    await MediaImport.discardPicked(path);
    if (context.mounted) _message(context, 'Impossible d’ouvrir ce fichier.', error: true);
    return null;
  }
  if (media == null || !context.mounted) return null;
  return _openEditor(context, store: store, sounds: sounds, pack: pack, media: media);
}

Future<String?> _openEditor(
  BuildContext context, {
  required PackStore store,
  required SoundLibrary sounds,
  required StickerPack pack,
  StickerSource? media,
  PickedSound? sound,
  bool startWithText = false,
}) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (_) => EditorScreen(
        store: store,
        sounds: sounds,
        pack: pack,
        source: media,
        initialSound: sound,
        startWithText: startWithText,
      ),
    ),
  );
}

void _message(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      backgroundColor: error ? StikioColors.erreur : StikioColors.encre,
      content: Text(text),
    ));
}
