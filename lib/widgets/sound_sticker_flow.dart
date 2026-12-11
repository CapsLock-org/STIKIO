import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/sticker_models.dart';
import '../services/pack_store.dart';
import '../services/sound_engine.dart';
import '../services/sound_sticker_exporter.dart';
import '../services/whatsapp_service.dart';
import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';
import 'whatsapp_flow.dart';

enum _SoundAction { whatsappSticker, video }

/// Dernier fond choisi (gardé pendant la session).
Color _lastBackground = SoundStickerExporter.backgrounds.first;

/// Après l'enregistrement d'un sticker avec son : propose d'en faire tout de
/// suite un sticker sonore WhatsApp.
Future<void> offerSoundSticker(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
  required String stickerId,
  required SnackFn snack,
}) async {
  if (!SoundEngine.supported) return;
  final i = pack.stickers.indexWhere((s) => s.id == stickerId);
  if (i == -1) return;
  final sticker = pack.stickers[i];
  if (store.audioOf(pack, sticker) == null) return;
  // WhatsApp 2.26.48.10+ garde le son dans le pack : rien à proposer.
  final apps = await WhatsAppService.soundInfo();
  final preferred = store.preferredWhatsApp;
  final relevant = preferred != null && apps.containsKey(preferred) ? [apps[preferred]!] : apps.values;
  if (relevant.any((a) => a.playsPackSounds) && store.waSoundOf(pack, sticker) != null) return;
  if (!context.mounted) return;
  final go = await showModalBottomSheet<bool>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: StikioColors.lavande,
                    borderRadius: BorderRadius.circular(StikioRadius.lg),
                  ),
                  child: Image.file(store.fileOf(pack, sticker), fit: BoxFit.contain),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Ton sticker a du son 🔊', style: StikioTypography.subtitle(ctx)),
                      const SizedBox(height: 4),
                      Text(
                        'Ton WhatsApp coupe le son des packs. La version sonore le garde.',
                        style: StikioTypography.caption(ctx),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            StickerButton(
              label: 'Créer la version sonore',
              icon: Icons.volume_up_rounded,
              expanded: true,
              onPressed: () => Navigator.pop(ctx, true),
            ),
            const SizedBox(height: 8),
            StickerButton(
              label: 'Plus tard',
              variant: StickerButtonVariant.secondary,
              height: 46,
              expanded: true,
              onPressed: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      ),
    ),
  );
  if (go == true && context.mounted) {
    await showSoundStickerSheet(context, store: store, pack: pack, sticker: sticker, snack: snack);
  }
}

/// Parcours complet « Sticker sonore WhatsApp ».
Future<void> showSoundStickerSheet(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
  required StickerItem sticker,
  required SnackFn snack,
}) async {
  if (!SoundEngine.supported) {
    snack('Les stickers sonores sont disponibles sur Android.');
    return;
  }
  final audio = store.audioOf(pack, sticker);
  if (audio == null) {
    snack('Ajoute d’abord un son : Modifier › Son.');
    return;
  }
  final apps = await WhatsAppService.installedApps();
  if (apps.isEmpty) {
    snack("WhatsApp n'est pas installé sur cet appareil.", isError: true);
    return;
  }
  if (!context.mounted) return;

  final choice = await showModalBottomSheet<(_SoundAction, Color)>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _SoundStickerSheet(
      file: store.fileOf(pack, sticker),
      initial: _lastBackground,
    ),
  );
  if (choice == null || !context.mounted) return;
  final (action, background) = choice;
  _lastBackground = background;

  var target = apps.first;
  if (apps.length > 1) {
    final t = await pickWhatsAppTarget(
      context,
      apps,
      title: action == _SoundAction.video ? 'Envoyer avec…' : 'Créer le sticker dans…',
      preferred: store.preferredWhatsApp,
    );
    if (t == null || !context.mounted) return;
    target = t;
  }

  final progress = ValueNotifier<double>(0);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, v, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('🔊', style: TextStyle(fontSize: 40)),
              const SizedBox(height: 10),
              Text('Préparation du sticker sonore…', style: StikioTypography.bodyBold(ctx)),
              const SizedBox(height: 14),
              LinearProgressIndicator(
                value: v <= 0 ? null : v,
                color: StikioColors.violet,
                backgroundColor: StikioColors.lavande,
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  ({String path, int durationMs})? video;
  Object? error;
  try {
    final bytes = await store.fileOf(pack, sticker).readAsBytes();
    video = await SoundStickerExporter.buildMp4(
      stickerBytes: bytes,
      audioPath: audio.path,
      background: background,
      onProgress: (p) => progress.value = p,
    );
  } on PlatformException catch (e) {
    error = e.message ?? e.code;
  } catch (e) {
    error = e;
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
  if (video == null) {
    snack('Impossible de préparer la vidéo : $error', isError: true);
    return;
  }

  if (action == _SoundAction.video) {
    final ok = await WhatsAppService.shareToWhatsApp(
      paths: [video.path],
      mimeType: 'video/mp4',
      target: target,
    );
    if (!ok) snack("Impossible d'ouvrir ${target.label}.", isError: true);
    return;
  }

  final saved = await SoundEngine.saveVideoToGallery(
    video.path,
    name: 'Stikio_sonore_${DateTime.now().millisecondsSinceEpoch}.mp4',
  );
  if (saved == GallerySaveResult.needsPermission) {
    snack('Autorise l’accès aux fichiers, puis touche à nouveau « Créer dans WhatsApp ».');
    return;
  }
  if (saved == GallerySaveResult.failed) {
    snack("Impossible d'enregistrer la vidéo dans la galerie.", isError: true);
    return;
  }
  HapticFeedback.mediumImpact();
  if (!context.mounted) return;
  await _showWhatsAppGuide(
    context,
    target: target,
    videoPath: video.path,
    durationMs: video.durationMs,
    snack: snack,
  );
}

Future<void> _showWhatsAppGuide(
  BuildContext context, {
  required WhatsAppTarget target,
  required String videoPath,
  required int durationMs,
  required SnackFn snack,
}) {
  final secs = (durationMs / 1000).toStringAsFixed(1).replaceAll('.', ',');
  Widget step(int n, String title, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: StikioColors.violet, shape: BoxShape.circle),
              child: Text(
                '$n',
                style: const TextStyle(color: StikioColors.white, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Builder(
                builder: (ctx) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: StikioTypography.bodyBold(ctx)),
                    const SizedBox(height: 2),
                    Text(text, style: StikioTypography.caption(ctx)),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: StikioColors.succes),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Vidéo sonore prête ($secs s)', style: StikioTypography.subtitle(ctx)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Dans ta galerie (Films › Stikio). Dans ${target.label} :',
              style: StikioTypography.caption(ctx),
            ),
            const SizedBox(height: 16),
            // Parcours relevé sur WhatsApp Business 2.26.47 (déc. 2026).
            step(1, 'Créer un sticker', 'Discussion › 😊 › Stickers › Créer.'),
            step(
              2,
              'Choisis la vidéo Stikio',
              durationMs > 5000
                  ? 'La 1re des « Récents ». Garde le bon passage (5 s), puis « Terminé ».'
                  : 'La 1re des « Récents », puis « Terminé ».',
            ),
            step(3, 'Active le son', 'Touche l’onde sonore (elle devient verte), puis ajoute.'),
            Container(
              margin: const EdgeInsets.only(top: 4, bottom: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: StikioColors.lavande,
                borderRadius: BorderRadius.circular(StikioRadius.md),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline_rounded, size: 18, color: StikioColors.violet),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Pas d’onde sonore ? WhatsApp l’active compte par compte. '
                      'Envoie-le alors en vidéo.',
                      style: StikioTypography.caption(ctx),
                    ),
                  ),
                ],
              ),
            ),
            StickerButton(
              label: 'Ouvrir ${target.label}',
              icon: Icons.open_in_new_rounded,
              expanded: true,
              onPressed: () async {
                Navigator.pop(ctx);
                final ok = await WhatsAppService.openApp(target);
                if (!ok) snack("Impossible d'ouvrir ${target.label}.", isError: true);
              },
            ),
            const SizedBox(height: 8),
            StickerButton(
              label: 'Envoyer plutôt en vidéo',
              icon: Icons.movie_outlined,
              variant: StickerButtonVariant.secondary,
              height: 46,
              expanded: true,
              onPressed: () async {
                Navigator.pop(ctx);
                final ok = await WhatsAppService.shareToWhatsApp(
                  paths: [videoPath],
                  mimeType: 'video/mp4',
                  target: target,
                );
                if (!ok) snack("Impossible d'ouvrir ${target.label}.", isError: true);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _SoundStickerSheet extends StatefulWidget {
  const _SoundStickerSheet({required this.file, required this.initial});
  final File file;
  final Color initial;

  @override
  State<_SoundStickerSheet> createState() => _SoundStickerSheetState();
}

class _SoundStickerSheetState extends State<_SoundStickerSheet> {
  late Color _bg = widget.initial;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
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
            const SizedBox(height: 14),
            Text('Version sonore', style: StikioTypography.subtitle(context)),
            const SizedBox(height: 16),
            Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 156,
                height: 156,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _bg,
                  borderRadius: BorderRadius.circular(StikioRadius.lg),
                  border: Border.all(color: StikioColors.lavande, width: 2),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(child: Image.file(widget.file, fit: BoxFit.contain)),
                    const Positioned(
                      right: 0,
                      bottom: 0,
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: StikioColors.encre,
                        child: Icon(Icons.volume_up_rounded, size: 16, color: StikioColors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text('FOND', style: StikioTypography.kicker(context)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final c in SoundStickerExporter.backgrounds)
                  GestureDetector(
                    onTap: () => setState(() => _bg = c),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _bg == c ? StikioColors.violet : StikioColors.lavande,
                          width: _bg == c ? 4 : 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            StickerButton(
              label: 'Créer dans WhatsApp',
              icon: Icons.volume_up_rounded,
              expanded: true,
              onPressed: () => Navigator.pop(context, (_SoundAction.whatsappSticker, _bg)),
            ),
            const SizedBox(height: 8),
            StickerButton(
              label: 'Envoyer en vidéo',
              icon: Icons.movie_outlined,
              variant: StickerButtonVariant.secondary,
              height: 46,
              expanded: true,
              onPressed: () => Navigator.pop(context, (_SoundAction.video, _bg)),
            ),
          ],
        ),
      ),
    );
  }
}
