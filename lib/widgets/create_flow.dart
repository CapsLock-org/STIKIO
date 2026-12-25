import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../l10n/locale_controller.dart';
import '../models/sticker_models.dart';
import '../onboarding/onboarding.dart';
import '../onboarding/showcase_plan.dart';
import '../onboarding/stikio_showcase.dart';
import '../screens/editor_screen.dart';
import '../services/media_import.dart';
import '../services/pack_store.dart';
import '../services/sound_library.dart';
import '../services/wa_stickers.dart';
import '../services/webp_animator.dart';
import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';

/// D'où part un nouveau sticker.
enum CreateSource {
  gallery(Icons.photo_library_rounded),
  video(Icons.video_library_rounded),
  camera(Icons.photo_camera_rounded),
  text(Icons.text_fields_rounded),
  express(Icons.burst_mode_rounded),
  whatsapp(Icons.sync_rounded);

  const CreateSource(this.icon);
  final IconData icon;

  /// Nom affiché, dans la langue courante.
  String get label => switch (this) {
    gallery => tr.srcGallery,
    video => tr.srcVideo,
    camera => tr.srcCamera,
    text => tr.srcText,
    express => tr.srcMany,
    whatsapp => 'WhatsApp',
  };
}

/// Feuille « Créer » : la galerie d'abord (comme WhatsApp) et la galerie
/// limitée aux vidéos en grand, puis les autres départs. Avec [sound], le
/// son choisi est rappelé en tête.
Future<CreateSource?> showCreateSheet(
  BuildContext context, {
  PickedSound? sound,
}) {
  const main = [CreateSource.gallery, CreateSource.video];
  final more = [
    CreateSource.camera,
    CreateSource.text,
    if (sound == null) CreateSource.express,
    // Les stickers déjà dans WhatsApp (illisibles sur iPhone).
    if (WaStickers.supported) CreateSource.whatsapp,
  ];
  return showModalBottomSheet<CreateSource>(
    context: context,
    builder: (ctx) => _GuideStarter(
      // Première ouverture : Galerie, Vidéo, Texte, Caméra. Toucher une
      // tuile pendant le guide la choisit, comme d'habitude.
      start: () => Onboarding.start(Guide.create, ShowcasePlan.create()),
      child: SafeArea(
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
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
                          style: StikioTypography.bodyBold(
                            ctx,
                            color: StikioColors.white,
                          ),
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
    ),
  );
}

/// Lance un guide une fois l'écran affiché (feuille, écran poussé...).
class _GuideStarter extends StatefulWidget {
  const _GuideStarter({required this.start, required this.child});
  final Future<bool> Function() start;
  final Widget child;

  @override
  State<_GuideStarter> createState() => _GuideStarterState();
}

class _GuideStarterState extends State<_GuideStarter> {
  @override
  void initState() {
    super.initState();
    // Après l'animation d'ouverture de la feuille.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.start();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Bulle du guide « Créer » pour une tuile.
Widget _guided(CreateSource source, Widget tile, VoidCallback onTap) {
  final (key, copy, next) = switch (source) {
    CreateSource.gallery => (
      ShowcasePlan.createGallery,
      ShowcaseCopy.gallery,
      tr.next,
    ),
    CreateSource.video => (
      ShowcasePlan.createVideo,
      ShowcaseCopy.video,
      tr.next,
    ),
    CreateSource.text => (ShowcasePlan.createText, ShowcaseCopy.text, tr.next),
    CreateSource.camera => (
      ShowcasePlan.createCamera,
      ShowcaseCopy.camera,
      tr.yourTurn,
    ),
    CreateSource.express || CreateSource.whatsapp => (null, null, ''),
  };
  if (key == null || copy == null) return tile;
  return StikioShowcase(
    showcaseKey: key,
    title: copy.title,
    description: copy.body,
    nextLabel: next,
    onTargetTap: onTap,
    child: tile,
  );
}

/// Une rangée de tuiles ; la galerie (s'il y en a une) en violet.
class _CreateRow extends StatelessWidget {
  const _CreateRow({
    required this.sources,
    required this.height,
    required this.onTap,
  });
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
            child: _guided(
              sources[i],
              _CreateTile(
                source: sources[i],
                primary: sources[i] == CreateSource.gallery,
                height: height,
                onTap: () => onTap(sources[i]),
              ),
              () => onTap(sources[i]),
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
/// [CreateSource.express] (plusieurs photos) et [CreateSource.whatsapp] sont
/// gérés par l'appelant.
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
      case CreateSource.whatsapp:
        return null;
    }
  } on UnsupportedError {
    if (context.mounted) _message(context, context.l.videoAndroidOnly);
    return null;
  } catch (e) {
    if (context.mounted) {
      _message(context, context.l.cannotOpenFileWith('$e'), error: true);
    }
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
      if (WebpInfo.parse(bytes).isSticker) {
        final ready = await WaStickerImport.prepare(bytes);
        if (!context.mounted) return null;
        return await openExistingSticker(
          context,
          store: store,
          sounds: sounds,
          pack: pack,
          sticker: ready,
        );
      }
      media = await MediaImport.fromImageBytes(bytes);
    }
  } catch (_) {
    await MediaImport.discardPicked(path);
    if (context.mounted) {
      _message(context, context.l.cannotOpenFile, error: true);
    }
    return null;
  }
  if (media == null || !context.mounted) return null;
  return _openEditor(
    context,
    store: store,
    sounds: sounds,
    pack: pack,
    media: media,
  );
}

/// Ouvre dans le studio un sticker déjà fait, venu de WhatsApp : si seul le son
/// change, son image reste intacte. Il n'entre dans [pack] que s'il est
/// enregistré ; renvoie alors son id, sinon null et le pack est comme avant.
Future<String?> openExistingSticker(
  BuildContext context, {
  required PackStore store,
  required SoundLibrary sounds,
  required StickerPack pack,
  required PreparedSticker sticker,
  String? origin,
  PickedSound? sound,
  EditorTool? startTool,
}) async {
  final navigator = Navigator.of(context);
  final item = await store.addSticker(
    pack,
    webp: sticker.webp,
    animated: sticker.animated,
    emojis: sticker.emojis,
    origin: origin,
    persist: false,
  );
  final savedId = navigator.mounted
      ? await navigator.push<String>(
          MaterialPageRoute(
            builder: (_) => EditorScreen(
              store: store,
              sounds: sounds,
              pack: pack,
              editingSticker: item,
              initialSound: sound,
              startTool: startTool,
            ),
          ),
        )
      : null;
  if (savedId == null) await store.discardUnsaved(pack, item);
  return savedId;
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
    ..showSnackBar(
      SnackBar(
        backgroundColor: error ? StikioColors.erreur : StikioColors.encre,
        content: Text(text),
      ),
    );
}
