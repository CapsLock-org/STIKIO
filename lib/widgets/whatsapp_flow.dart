import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/sticker_models.dart';
import '../services/pack_store.dart';
import '../services/pack_validator.dart';
import '../services/whatsapp_service.dart';
import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';

typedef SnackFn = void Function(String message, {bool isError, bool isSuccess});

/// Parcours complet « Ajouter à WhatsApp » :
/// sauvegarde → validation locale → choix WhatsApp / Business → écran WhatsApp.
///
/// Renvoie l'appli où le pack se trouve désormais (ajouté maintenant ou déjà
/// présent), ou null si l'ajout n'a pas eu lieu.
///
/// [usePreferred] : si WhatsApp et Business sont installés, on prend directement
/// l'appli choisie la dernière fois au lieu de redemander (ajout automatique).
Future<WhatsAppTarget?> publishPackFlow(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
  required SnackFn snack,
  VoidCallback? onDone,
  bool quietIfAlreadyAdded = false,
  bool usePreferred = false,
}) async {
  if (!WhatsAppService.supported) {
    snack("L'ajout direct à WhatsApp n'est disponible que sur Android.");
    return null;
  }
  final apps = await WhatsAppService.installedApps();
  if (apps.isEmpty) {
    snack("WhatsApp n'est pas installé sur cet appareil.", isError: true);
    return null;
  }

  await store.save(pack); // normalise (statique/animé) + régénère l'icône
  final report = await PackValidator.validate(store, pack);
  if (!context.mounted) return null;
  if (!report.ok) {
    await showPackReport(context, pack: pack, report: report);
    return null;
  }

  final status = await WhatsAppService.packStatus(pack.identifier);
  var candidates = status.anyInstalled ? status.missingIn : apps;
  if (candidates.isEmpty) {
    if (!quietIfAlreadyAdded) {
      snack(
        'Pack déjà dans WhatsApp ✓ Tes modifications y sont synchronisées automatiquement.',
        isSuccess: true,
      );
    }
    onDone?.call();
    return status.addedIn.keys.first;
  }

  final preferred = store.preferredWhatsApp;
  WhatsAppTarget? target = candidates.first;
  if (candidates.length > 1) {
    if (usePreferred && preferred != null && candidates.contains(preferred)) {
      target = preferred;
    } else {
      if (!context.mounted) return null;
      target = await pickWhatsAppTarget(
        context,
        candidates,
        title: 'Ajouter le pack à…',
        preferred: preferred,
      );
      if (target == null) return null;
      await store.setPreferredWhatsApp(target);
    }
  }

  try {
    final r = await WhatsAppService.addPack(
      identifier: pack.identifier,
      name: pack.name,
      target: target,
    );
    if (r.added) {
      HapticFeedback.heavyImpact();
      snack(
        '« ${pack.name} » est dans ${target.label} ! '
        'Discussion → 😊 → Stickers.',
        isSuccess: true,
      );
      return target;
    } else if (r.error == 'already_added') {
      return target;
    } else if (r.readableError != null) {
      snack('WhatsApp a refusé le pack : ${r.readableError}', isError: true);
    } else if (pack.stickers.length < StickerPack.whatsappDocMinStickers) {
      // WhatsApp ne dit pas toujours pourquoi : on donne la piste la plus probable.
      snack(
        'Ajout annulé ou refusé. Si tu n’as rien annulé, WhatsApp veut sans doute '
        '${StickerPack.whatsappDocMinStickers} stickers (${pack.stickers.length} ici).',
        isError: true,
      );
    } else {
      snack('Ajout annulé.');
    }
    return null;
  } on PlatformException catch (e) {
    snack(e.message ?? e.code, isError: true);
    return null;
  } finally {
    onDone?.call();
  }
}

/// Ce que l'utilisateur veut faire après la synchro automatique.
enum AfterSaveAction { none, createMore }

/// Packs dont l'utilisateur a annulé l'ajout automatique : on ne relance plus
/// l'écran WhatsApp à chaque sticker (pendant cette session).
final Set<String> _autoAddDeclined = {};

/// Appelé juste après l'enregistrement d'un ou plusieurs stickers, comme
/// Stickify : le pack part dans WhatsApp sans étape supplémentaire.
///
/// - pack vide → on propose d'en créer un ;
/// - pack déjà dans WhatsApp → rien à faire, WhatsApp relit le pack
///   (la version d'images a été incrémentée à l'enregistrement) ;
/// - sinon → écran « Ajouter à WhatsApp » ouvert directement.
Future<AfterSaveAction> syncPackAfterSave(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
  required SnackFn snack,
  VoidCallback? onDone,
  bool quietIfSynced = false,
}) async {
  if (!WhatsAppService.supported) return AfterSaveAction.none;
  final apps = await WhatsAppService.installedApps();
  if (apps.isEmpty || !context.mounted) return AfterSaveAction.none;

  if (!pack.isPublishable) {
    final more = await showPackProgressSheet(context, store: store, pack: pack);
    return more == true ? AfterSaveAction.createMore : AfterSaveAction.none;
  }

  final status = await WhatsAppService.packStatus(pack.identifier);
  if (!context.mounted) return AfterSaveAction.none;
  if (status.addedSomewhere) {
    if (!quietIfSynced) {
      final where = status.addedIn.entries.where((e) => e.value).map((e) => e.key.label).join(' et ');
      snack('Enregistré ✓ Déjà disponible dans $where.', isSuccess: true);
    }
    onDone?.call();
    return AfterSaveAction.none;
  }

  if (_autoAddDeclined.contains(pack.identifier)) {
    if (!quietIfSynced) snack('Enregistré ✓ Touche « Ajouter à WhatsApp » quand tu es prêt.');
    return AfterSaveAction.none;
  }

  final target = await publishPackFlow(
    context,
    store: store,
    pack: pack,
    snack: snack,
    onDone: onDone,
    quietIfAlreadyAdded: true,
    usePreferred: true,
  );
  if (target == null) _autoAddDeclined.add(pack.identifier);
  return AfterSaveAction.none;
}

/// Ouvre le WhatsApp qui contient le pack (choix si les deux l'ont).
Future<void> openPackInWhatsApp(
  BuildContext context, {
  required PackStore store,
  required PackWhatsAppStatus status,
  required SnackFn snack,
}) async {
  final present = status.addedIn.entries.where((e) => e.value).map((e) => e.key).toList();
  if (present.isEmpty) return;
  var target = present.first;
  if (present.length > 1) {
    final preferred = store.preferredWhatsApp;
    final t = await pickWhatsAppTarget(context, present, title: 'Ouvrir…', preferred: preferred);
    if (t == null) return;
    target = t;
  }
  final ok = await WhatsAppService.openApp(target);
  if (!ok) snack("Impossible d'ouvrir ${target.label}.", isError: true);
}

/// « Sticker enregistré, encore N » : les cases montrent ce qu'il manque pour
/// atteindre le minimum WhatsApp. Renvoie true si l'utilisateur veut continuer.
Future<bool?> showPackProgressSheet(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
}) {
  final missing = StickerPack.minStickers - pack.stickers.length;
  return showModalBottomSheet<bool>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sticker enregistré ✓',
              style: StikioTypography.subtitle(ctx),
            ),
            const SizedBox(height: 4),
            Text(
              'Encore $missing sticker${missing > 1 ? 's' : ''} et « ${pack.name} » '
              'part tout seul dans WhatsApp.',
              style: StikioTypography.caption(ctx),
            ),
            const SizedBox(height: 14),
            PackMinimumSlots(store: store, pack: pack),
            const SizedBox(height: 16),
            StickerButton(
              label: 'Créer le suivant',
              icon: Icons.add_rounded,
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
}

/// Les 3 cases du minimum WhatsApp : stickers déjà faits + cases vides numérotées.
class PackMinimumSlots extends StatelessWidget {
  const PackMinimumSlots({super.key, required this.store, required this.pack});
  final PackStore store;
  final StickerPack pack;

  @override
  Widget build(BuildContext context) {
    final done = pack.stickers.take(StickerPack.minStickers).toList();
    return Row(
      children: [
        for (var i = 0; i < StickerPack.minStickers; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: i < done.length
                  ? Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: StikioColors.lavande,
                        borderRadius: BorderRadius.circular(StikioRadius.lg),
                        border: Border.all(color: StikioColors.violet, width: 2),
                      ),
                      child: Image.file(
                        store.fileOf(pack, done[i]),
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    )
                  : EmptyStickerSlot(number: i + 1),
            ),
          ),
        ],
      ],
    );
  }
}

/// Case vide en pointillés (grille d'un pack / progression).
class EmptyStickerSlot extends StatelessWidget {
  const EmptyStickerSlot({super.key, required this.number, this.onTap, this.caption});
  final int number;
  final VoidCallback? onTap;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: CustomPaint(
        painter: _DashedRRectPainter(color: StikioColors.violet.withValues(alpha: 0.45)),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: StikioColors.papier,
            borderRadius: BorderRadius.circular(StikioRadius.lg),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$number',
                style: StikioTypography.title(context, color: StikioColors.violet)
                    .copyWith(fontSize: 22),
              ),
              if (caption != null)
                Text(
                  caption!,
                  style: StikioTypography.caption(context).copyWith(fontSize: 10),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  _DashedRRectPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(1),
      const Radius.circular(StikioRadius.lg),
    );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 7), paint);
        d += 12;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRectPainter old) => old.color != color;
}

/// « Envoyer dans WhatsApp » pour UN sticker, comme Sticker Maker / Stickify.
///
/// Android ne permet pas à une appli d'insérer un sticker dans une discussion :
/// un fichier partagé arrive toujours comme une PHOTO. Le seul moyen d'obtenir
/// un vrai sticker est que son pack soit dans WhatsApp ; on l'y ajoute si besoin,
/// puis on ouvre WhatsApp en indiquant où le trouver.
Future<void> useStickerInWhatsApp(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
  required StickerItem sticker,
  required SnackFn snack,
  VoidCallback? onCreateMore,
  VoidCallback? onDone,
}) async {
  if (!WhatsAppService.supported) {
    snack("L'envoi vers WhatsApp est disponible sur Android.");
    return;
  }
  final apps = await WhatsAppService.installedApps();
  if (apps.isEmpty) {
    snack("WhatsApp n'est pas installé sur cet appareil.", isError: true);
    return;
  }

  // 1. Le pack est déjà dans WhatsApp : on y va directement.
  final status = await WhatsAppService.packStatus(pack.identifier);
  final present = status.addedIn.entries.where((e) => e.value).map((e) => e.key).toList();
  if (!context.mounted) return;
  if (present.isNotEmpty) {
    var target = present.first;
    if (present.length > 1) {
      final t = await pickWhatsAppTarget(
        context,
        present,
        title: 'Ouvrir…',
        preferred: store.preferredWhatsApp,
      );
      if (t == null || !context.mounted) return;
      target = t;
    }
    await store.save(pack); // dernières modifs synchronisées avant d'ouvrir
    if (!context.mounted) return;
    await showOpenWhatsAppTip(context, store: store, pack: pack, sticker: sticker, target: target, snack: snack);
    return;
  }

  // 2. Pack vide : rien à envoyer.
  if (!pack.isPublishable) {
    await _showNeedMoreStickers(
      context,
      store: store,
      pack: pack,
      sticker: sticker,
      snack: snack,
      onCreateMore: onCreateMore,
    );
    return;
  }

  // 3. On ajoute le pack, puis on ouvre WhatsApp.
  final target = await publishPackFlow(
    context,
    store: store,
    pack: pack,
    snack: snack,
    onDone: onDone,
    quietIfAlreadyAdded: true,
  );
  if (target == null || !context.mounted) return;
  await showOpenWhatsAppTip(context, store: store, pack: pack, sticker: sticker, target: target, snack: snack);
}

/// Rappel « où trouver le sticker » puis ouverture de WhatsApp.
Future<void> showOpenWhatsAppTip(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
  required StickerItem sticker,
  required WhatsAppTarget target,
  required SnackFn snack,
}) {
  final tray = store.trayFileOf(pack);
  return showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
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
                      Text('Prêt dans ${target.label} ✓', style: StikioTypography.subtitle(ctx)),
                      const SizedBox(height: 4),
                      Text(
                        'Ouvre une discussion → 😊 → onglet Stickers → '
                        'touche l’icône de « ${pack.name} », puis ton sticker.',
                        style: StikioTypography.caption(ctx),
                      ),
                    ],
                  ),
                ),
                if (tray.existsSync()) ...[
                  const SizedBox(width: 8),
                  Column(
                    children: [
                      Image.file(tray, width: 36, height: 36),
                      const SizedBox(height: 2),
                      Text('icône', style: StikioTypography.caption(ctx).copyWith(fontSize: 10)),
                    ],
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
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
          ],
        ),
      ),
    ),
  );
}

Future<void> _showNeedMoreStickers(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
  required StickerItem sticker,
  required SnackFn snack,
  VoidCallback? onCreateMore,
}) {
  final missing = StickerPack.minStickers - pack.stickers.length;
  return showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Encore $missing sticker${missing > 1 ? 's' : ''} et c’est bon !',
              style: StikioTypography.subtitle(ctx),
            ),
            const SizedBox(height: 6),
            Text(
              'WhatsApp n’accepte les stickers d’une appli que par pack. '
              'Envoyé seul, un sticker arrive comme une simple photo.',
              style: StikioTypography.caption(ctx),
            ),
            const SizedBox(height: 14),
            PackMinimumSlots(store: store, pack: pack),
            const SizedBox(height: 16),
            if (onCreateMore != null) ...[
              StickerButton(
                label: 'Créer un autre sticker',
                icon: Icons.add_rounded,
                expanded: true,
                onPressed: () {
                  Navigator.pop(ctx);
                  onCreateMore();
                },
              ),
              const SizedBox(height: 8),
            ],
            StickerButton(
              label: 'Envoyer quand même (photo)',
              icon: Icons.image_outlined,
              variant: StickerButtonVariant.secondary,
              height: 46,
              expanded: true,
              onPressed: () {
                Navigator.pop(ctx);
                sendStickerToChat(context, store: store, pack: pack, sticker: sticker, snack: snack);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

/// Partage les FICHIERS du sticker (image webp et/ou son) dans une discussion.
/// Attention : WhatsApp les reçoit comme photo / fichier audio, pas comme sticker.
Future<void> sendStickerToChat(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
  required StickerItem sticker,
  required SnackFn snack,
  bool withAudio = false,
  bool audioOnly = false,
}) async {
  if (!WhatsAppService.supported) {
    snack("L'envoi direct est disponible sur Android.");
    return;
  }
  final apps = await WhatsAppService.installedApps();
  if (apps.isEmpty) {
    snack("WhatsApp n'est pas installé sur cet appareil.", isError: true);
    return;
  }
  WhatsAppTarget? target = apps.first;
  if (apps.length > 1) {
    if (!context.mounted) return;
    target = await pickWhatsAppTarget(
      context,
      apps,
      title: 'Envoyer avec…',
      preferred: store.preferredWhatsApp,
    );
    if (target == null) return;
  }

  final img = store.fileOf(pack, sticker).path;
  final audio = store.audioOf(pack, sticker)?.path;
  final List<String> paths;
  final String mime;
  if (audioOnly) {
    if (audio == null) return;
    paths = [audio];
    mime = 'audio/*';
  } else if (withAudio && audio != null) {
    paths = [img, audio];
    mime = '*/*';
  } else {
    paths = [img];
    mime = 'image/webp';
  }
  final ok = await WhatsAppService.shareToWhatsApp(
    paths: paths,
    mimeType: mime,
    target: target,
  );
  if (!ok) snack("Impossible d'ouvrir ${target.label}.", isError: true);
}

Future<WhatsAppTarget?> pickWhatsAppTarget(
  BuildContext context,
  List<WhatsAppTarget> targets, {
  required String title,
  WhatsAppTarget? preferred,
}) {
  // L'appli choisie la dernière fois passe en premier (bouton principal).
  final main = preferred != null && targets.contains(preferred) ? preferred : WhatsAppTarget.consumer;
  final ordered = [...targets]..sort((a, b) => (a == main ? 0 : 1) - (b == main ? 0 : 1));
  return showModalBottomSheet<WhatsAppTarget>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: StikioTypography.subtitle(ctx)),
            const SizedBox(height: 12),
            for (final t in ordered) ...[
              StickerButton(
                label: t.label,
                icon: t == WhatsAppTarget.business
                    ? Icons.storefront_outlined
                    : Icons.chat_bubble_outline_rounded,
                variant: t == main
                    ? StickerButtonVariant.primary
                    : StickerButtonVariant.secondary,
                expanded: true,
                onPressed: () => Navigator.pop(ctx, t),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Rapport de validation lisible (erreurs bloquantes + conseils).
Future<void> showPackReport(
  BuildContext context, {
  required StickerPack pack,
  required PackReport report,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    report.ok ? Icons.verified_rounded : Icons.error_outline_rounded,
                    color: report.ok ? StikioColors.succes : StikioColors.erreur,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      report.ok
                          ? 'Pack conforme à WhatsApp'
                          : '${report.errors.length} point(s) à corriger',
                      style: StikioTypography.subtitle(ctx),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                report.ok
                    ? 'Toutes les règles WhatsApp sont respectées (taille, format, icône, emojis).'
                    : 'WhatsApp refuserait le pack en l’état. Corrige ces points puis réessaie.',
                style: StikioTypography.caption(ctx),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final i in [...report.errors, ...report.warnings])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: i.isError ? StikioColors.erreurHalo : StikioColors.lavande,
                            borderRadius: BorderRadius.circular(StikioRadius.md),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                i.isError ? Icons.close_rounded : Icons.lightbulb_outline_rounded,
                                size: 18,
                                color: i.isError ? StikioColors.erreur : StikioColors.violet,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(i.message, style: StikioTypography.body(ctx)),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              StickerButton(
                label: 'Compris',
                expanded: true,
                onPressed: () => Navigator.pop(ctx),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
