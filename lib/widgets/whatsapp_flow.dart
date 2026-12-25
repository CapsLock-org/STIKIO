import '../services/ios_whatsapp.dart';
import '../l10n/locale_controller.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/sticker_models.dart';
import '../services/pack_store.dart';
import '../services/pack_validator.dart';
import '../services/whatsapp_service.dart';
import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';

typedef SnackFn = void Function(String message, {bool isError, bool isSuccess});

/// WhatsApp installés qui n'ont pas encore le pack, dans l'ordre WhatsApp puis
/// Business. Vide : il est déjà partout ; un seul : ajout direct ; deux : choix.
List<WhatsAppTarget> addTargetsFor(
  List<WhatsAppTarget> installed,
  PackWhatsAppStatus status,
) {
  final missing = status.anyInstalled ? status.missingIn : installed;
  return [...missing]..sort((a, b) => a.index - b.index);
}

/// Parcours complet « Ajouter à WhatsApp » :
/// sauvegarde → validation locale → choix des WhatsApp → écran(s) WhatsApp.
///
/// Un seul WhatsApp n'a pas le pack : ajout direct. WhatsApp et Business ne
/// l'ont ni l'un ni l'autre : on propose l'un, l'autre ou les deux (WhatsApp
/// demande alors de confirmer dans chacun, l'un après l'autre).
/// [only] limite les destinations (ex. l'appli choisie pour envoyer un sticker).
///
/// Renvoie les applis visées où le pack se trouve désormais (ajouté maintenant
/// ou déjà présent) ; vide si rien n'a été ajouté.
/// iPhone : sauvegarde, validation, puis envoi du pack à WhatsApp.
/// Pas de choix entre WhatsApp et Business, ni de sons de sticker.
Future<List<WhatsAppTarget>> _publishOnIos(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
  required SnackFn snack,
  VoidCallback? onDone,
}) async {
  if (!await IosWhatsApp.isInstalled()) {
    snack(tr.ssNoWhatsapp, isError: true);
    return const [];
  }
  await store.save(pack);
  final report = await PackValidator.validate(store, pack);
  if (!context.mounted) return const [];
  if (!report.ok) {
    await showPackReport(context, pack: pack, report: report);
    return const [];
  }
  final error = await IosWhatsApp.send(store, pack);
  if (error != null) {
    snack(tr.waIosFailed(error), isError: true);
  } else {
    snack(tr.waIosSent, isSuccess: true);
  }
  onDone?.call();
  return const [];
}

Future<List<WhatsAppTarget>> publishPackFlow(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
  required SnackFn snack,
  VoidCallback? onDone,
  bool quietIfAlreadyAdded = false,
  List<WhatsAppTarget>? only,
}) async {
  if (IosWhatsApp.supported) {
    return _publishOnIos(
      context,
      store: store,
      pack: pack,
      snack: snack,
      onDone: onDone,
    );
  }
  if (!WhatsAppService.supported) {
    snack(tr.waAndroidOnlyAdd);
    return const [];
  }
  final apps = await WhatsAppService.installedApps();
  if (apps.isEmpty) {
    snack(tr.ssNoWhatsapp, isError: true);
    return const [];
  }

  await store.save(pack); // normalise (statique/animé) + régénère l'icône
  final report = await PackValidator.validate(store, pack);
  if (!context.mounted) return const [];
  if (!report.ok) {
    await showPackReport(context, pack: pack, report: report);
    return const [];
  }

  final status = await WhatsAppService.packStatus(pack.identifier);
  bool wanted(WhatsAppTarget t) => only == null || only.contains(t);
  final missing = addTargetsFor(apps, status).where(wanted).toList();
  if (missing.isEmpty) {
    if (!quietIfAlreadyAdded) {
      snack(tr.waAlreadyIn, isSuccess: true);
    }
    onDone?.call();
    return [
      for (final e in status.addedIn.entries)
        if (e.value && wanted(e.key)) e.key,
    ];
  }

  var targets = missing;
  if (missing.length > 1) {
    if (!context.mounted) return const [];
    final chosen = await pickAddTargets(
      context,
      missing,
      preferred: store.preferredWhatsApp,
    );
    if (chosen == null || chosen.isEmpty) return const [];
    if (chosen.length == 1) await store.setPreferredWhatsApp(chosen.single);
    targets = chosen;
  }

  final done = <WhatsAppTarget>[];
  final soundsRefused = <WhatsAppTarget>{};
  _AddOutcome? failure;
  try {
    for (final target in targets) {
      final outcome = await _addTo(pack, target);
      if (outcome.ok) {
        done.add(target);
        if (outcome.soundsRefused) soundsRefused.add(target);
        continue;
      }
      failure = outcome;
      // Annulé dans WhatsApp : on n'enchaîne pas sur l'autre appli.
      if (!outcome.result.rejectedByWhatsApp) break;
    }
  } on PlatformException catch (e) {
    snack(e.message ?? e.code, isError: true);
    return done;
  } finally {
    onDone?.call();
  }

  if (done.isNotEmpty) {
    HapticFeedback.heavyImpact();
    var message = await _addedMessage(store, pack, done, soundsRefused);
    if (failure != null) {
      final what = failure.result.readableError != null
          ? tr.waRefusedWord
          : tr.waCancelledWord;
      message = tr.waTargetOutcome(message, failure.target.label, what);
    }
    snack(message, isSuccess: true);
  } else if (failure != null) {
    _snackFailure(snack, pack, failure.result);
  }
  return done;
}

/// Résultat de l'ajout dans une appli.
class _AddOutcome {
  const _AddOutcome(this.target, this.result, {this.soundsRefused = false});
  final WhatsAppTarget target;
  final AddPackResult result;

  /// Ajouté, mais sans les sons que cette version refuse.
  final bool soundsRefused;

  bool get ok => result.added || result.error == 'already_added';
}

/// Ajoute le pack à [target]. Si l'appli refuse un pack qui avait des sons
/// (constaté sur WhatsApp Business 2.26.48.77, WhatsApp/stickers#1163), on
/// réessaie le même pack sans les sons.
Future<_AddOutcome> _addTo(StickerPack pack, WhatsAppTarget target) async {
  final first = await WhatsAppService.addPack(
    identifier: pack.identifier,
    name: pack.name,
    target: target,
  );
  if (!first.rejectedByWhatsApp || !first.soundsServed) {
    return _AddOutcome(target, first);
  }
  await WhatsAppService.setSoundsBlocked(target, true);
  final retry = await WhatsAppService.addPack(
    identifier: pack.identifier,
    name: pack.name,
    target: target,
  );
  if (retry.rejectedByWhatsApp) {
    // Refusé même sans son : le son n'y était pour rien.
    await WhatsAppService.setSoundsBlocked(target, false);
    return _AddOutcome(target, retry);
  }
  return _AddOutcome(target, retry, soundsRefused: true);
}

void _snackFailure(SnackFn snack, StickerPack pack, AddPackResult r) {
  if (r.readableError != null) {
    snack(tr.waRefusedPack('${r.readableError}'), isError: true);
  } else if (pack.stickers.length < StickerPack.whatsappDocMinStickers) {
    // WhatsApp ne dit pas toujours pourquoi : on donne la piste la plus probable.
    snack(
      tr.waCancelledOrRefused(
        StickerPack.whatsappDocMinStickers,
        pack.stickers.length,
      ),
      isError: true,
    );
  } else {
    snack(tr.waAddCancelled);
  }
}

/// Message après l'ajout : où, et avec ou sans le son dans chaque appli.
Future<String> _addedMessage(
  PackStore store,
  StickerPack pack,
  List<WhatsAppTarget> targets,
  Set<WhatsAppTarget> soundsRefused,
) async {
  final where = tr.waWhere(pack.name, targets.map((t) => t.label).join(tr.and));
  final hasAudio = pack.stickers.any((s) => store.audioOf(pack, s) != null);
  if (!hasAudio) return tr.waWhereTip(where);
  if (!pack.stickers.any((s) => store.waSoundOf(pack, s) != null)) {
    return tr.waNoSound(where);
  }
  final infos = await WhatsAppService.soundInfo();
  // Pourquoi une appli coupe le son (null : elle le garde).
  String? why(WhatsAppTarget t) {
    if (soundsRefused.contains(t)) return tr.waSoundRefusedVersion;
    final info = infos[t];
    if (info != null && !info.versionSupportsSounds) {
      return tr.waUpdateApp(t.label);
    }
    return null;
  }

  final muted = targets.where((t) => why(t) != null).toList();
  if (muted.isEmpty) return tr.waWithSound(where);
  if (targets.length == 1) return tr.waNoSoundWhy(where, why(muted.single)!);
  if (muted.length == targets.length) {
    final old = muted.every((t) => !soundsRefused.contains(t));
    return tr.waNoSoundWhy(where, old ? tr.waUpdateThem : tr.waNotAcceptedYet);
  }
  final loud = targets.firstWhere((t) => why(t) == null);
  final quiet = muted.single;
  return tr.waSoundMixed(where, loud.label, quiet.label, why(quiet)!);
}

/// Packs dont l'utilisateur a annulé l'ajout automatique : on ne relance plus
/// l'écran WhatsApp à chaque sticker (pendant cette session).
final Set<String> _autoAddDeclined = {};

/// Appelé juste après l'enregistrement d'un ou plusieurs stickers, comme
/// Stickify : le pack part dans WhatsApp sans étape supplémentaire.
///
/// - pack déjà dans WhatsApp → rien à faire, WhatsApp relit le pack
///   (la version d'images a été incrémentée à l'enregistrement) ;
/// - sinon → écran « Ajouter à WhatsApp » ouvert directement, ou d'abord le
///   choix WhatsApp / Business / les deux si les deux sont installés.
Future<void> syncPackAfterSave(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
  required SnackFn snack,
  VoidCallback? onDone,
  bool quietIfSynced = false,
}) async {
  if (!WhatsAppService.supported || !pack.isPublishable) return;
  final apps = await WhatsAppService.installedApps();
  if (apps.isEmpty || !context.mounted) return;

  final status = await WhatsAppService.packStatus(pack.identifier);
  if (!context.mounted) return;
  if (status.addedSomewhere) {
    if (!quietIfSynced) {
      final where = status.addedIn.entries
          .where((e) => e.value)
          .map((e) => e.key.label)
          .join(tr.and);
      snack(tr.waSavedAlready(where), isSuccess: true);
    }
    onDone?.call();
    return;
  }

  // Sans réponse de WhatsApp, on ne propose pas un pack qu'il a peut-être déjà.
  if (status.unknown.isNotEmpty || _autoAddDeclined.contains(pack.identifier)) {
    if (!quietIfSynced) snack(tr.saved);
    return;
  }

  final added = await publishPackFlow(
    context,
    store: store,
    pack: pack,
    snack: snack,
    onDone: onDone,
    quietIfAlreadyAdded: true,
  );
  if (added.isEmpty) _autoAddDeclined.add(pack.identifier);
}

/// Ouvre le WhatsApp qui contient le pack (choix si les deux l'ont).
Future<void> openPackInWhatsApp(
  BuildContext context, {
  required PackStore store,
  required PackWhatsAppStatus status,
  required SnackFn snack,
}) async {
  final present = status.addedIn.entries
      .where((e) => e.value)
      .map((e) => e.key)
      .toList();
  if (present.isEmpty) return;
  var target = present.first;
  if (present.length > 1) {
    final preferred = store.preferredWhatsApp;
    final t = await pickWhatsAppTarget(
      context,
      present,
      title: tr.openEllipsis,
      preferred: preferred,
    );
    if (t == null) return;
    target = t;
  }
  final ok = await WhatsAppService.openApp(target);
  if (!ok) snack(tr.ssCantOpen(target.label), isError: true);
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
  VoidCallback? onDone,
}) async {
  // iPhone : un sticker ne part qu'avec son pack.
  if (IosWhatsApp.supported) {
    await publishPackFlow(
      context,
      store: store,
      pack: pack,
      snack: snack,
      onDone: onDone,
    );
    return;
  }
  if (!WhatsAppService.supported) {
    snack(tr.waSendAndroidOnly);
    return;
  }
  final apps = await WhatsAppService.installedApps();
  if (apps.isEmpty) {
    snack(tr.ssNoWhatsapp, isError: true);
    return;
  }

  // 1. Deux WhatsApp : on demande lequel (celui qui a déjà le pack en premier).
  final status = await WhatsAppService.packStatus(pack.identifier);
  if (!context.mounted) return;
  var target = apps.first;
  if (apps.length > 1) {
    final present = [
      for (final e in status.addedIn.entries)
        if (e.value) e.key,
    ];
    final t = await pickWhatsAppTarget(
      context,
      apps,
      title: tr.ssSendWith,
      preferred: present.length == 1 ? present.first : store.preferredWhatsApp,
    );
    if (t == null || !context.mounted) return;
    target = t;
  }

  // 2. Le pack y est déjà : on y va directement.
  if (status.addedIn[target] == true) {
    await store.save(pack); // dernières modifs synchronisées avant d'ouvrir
    if (!context.mounted) return;
    await showOpenWhatsAppTip(
      context,
      store: store,
      pack: pack,
      sticker: sticker,
      target: target,
      snack: snack,
    );
    return;
  }

  // 3. Sinon on l'y ajoute, puis on ouvre WhatsApp.
  final added = await publishPackFlow(
    context,
    store: store,
    pack: pack,
    snack: snack,
    onDone: onDone,
    quietIfAlreadyAdded: true,
    only: [target],
  );
  if (added.isEmpty || !context.mounted) return;
  await showOpenWhatsAppTip(
    context,
    store: store,
    pack: pack,
    sticker: sticker,
    target: added.first,
    snack: snack,
  );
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
                  child: Image.file(
                    store.fileOf(pack, sticker),
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ctx.l.waReadyIn(target.label),
                        style: StikioTypography.subtitle(ctx),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        ctx.l.waReadyPath(pack.name),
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
                      Text(
                        ctx.l.icon,
                        style: StikioTypography.caption(ctx)
                            .copyWith(fontSize: 10),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            StickerButton(
              label: ctx.l.ssOpenApp(target.label),
              icon: Icons.open_in_new_rounded,
              expanded: true,
              onPressed: () async {
                Navigator.pop(ctx);
                final ok = await WhatsAppService.openApp(target);
                if (!ok) snack(tr.ssCantOpen(target.label), isError: true);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

/// Un sticker animé arrive dans un pack fixe : les autres passent au format
/// animé (sans bouger), car WhatsApp refuse les packs mixtes. Vrai : continuer.
Future<bool> confirmAnimatedPack(
  BuildContext context, {
  required int staticCount,
  required String packName,
}) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.l.animatedPack, style: StikioTypography.title(ctx)),
      content: Text(
        ctx.l.animatedPackBody(staticCount, packName),
        style: StikioTypography.body(ctx),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(ctx.l.cancel),
        ),
        StickerButton(
          label: ctx.l.continueLabel,
          height: 44,
          onPressed: () => Navigator.pop(ctx, true),
        ),
      ],
    ),
  );
  return go == true;
}

IconData whatsAppIcon(WhatsAppTarget t) => t == WhatsAppTarget.business
    ? Icons.storefront_outlined
    : Icons.chat_bubble_outline_rounded;

/// Côté du logo d'une appli dans les choix « WhatsApp / Business ».
const double _appLogoSize = 56;

/// Logos des [targets] à la taille de l'écran (chargés avant d'ouvrir la
/// feuille, pour qu'ils y soient dès la première image).
Future<Map<WhatsAppTarget, Uint8List>> _logosFor(
  BuildContext context,
  List<WhatsAppTarget> targets,
) {
  final px = (_appLogoSize * MediaQuery.devicePixelRatioOf(context)).round();
  return WhatsAppService.appIcons(targets, size: px);
}

/// Où ajouter le pack quand WhatsApp et Business ne l'ont ni l'un ni l'autre :
/// « Les deux » d'abord, puis les deux applis en grille, chacune à sa place
/// (celle choisie la dernière fois cerclée de violet).
/// Renvoie les applis dans l'ordre d'ajout, ou null si la fenêtre est fermée.
Future<List<WhatsAppTarget>?> pickAddTargets(
  BuildContext context,
  List<WhatsAppTarget> targets, {
  WhatsAppTarget? preferred,
}) async {
  final all = [...targets]..sort((a, b) => a.index - b.index);
  final logos = await _logosFor(context, all);
  if (!context.mounted) return null;
  return showModalBottomSheet<List<WhatsAppTarget>>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(ctx.l.waAddPackTo, style: StikioTypography.subtitle(ctx)),
            const SizedBox(height: 4),
            Text(ctx.l.waBoth, style: StikioTypography.caption(ctx)),
            const SizedBox(height: 12),
            StickerButton(
              label: ctx.l.both,
              icon: Icons.done_all_rounded,
              expanded: true,
              onPressed: () => Navigator.pop(ctx, all),
            ),
            const SizedBox(height: 12),
            _AppGrid(
              targets: all,
              logos: logos,
              highlighted: preferred,
              onPick: (t) => Navigator.pop(ctx, [t]),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Choix d'UN WhatsApp (ouvrir, envoyer…) : les applis en grille, chacune à
/// sa place ; celle choisie la dernière fois est cerclée de violet.
Future<WhatsAppTarget?> pickWhatsAppTarget(
  BuildContext context,
  List<WhatsAppTarget> targets, {
  required String title,
  WhatsAppTarget? preferred,
}) async {
  final main = preferred != null && targets.contains(preferred)
      ? preferred
      : WhatsAppTarget.consumer;
  final ordered = [...targets]..sort((a, b) => a.index - b.index);
  final logos = await _logosFor(context, ordered);
  if (!context.mounted) return null;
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
            _AppGrid(
              targets: ordered,
              logos: logos,
              highlighted: main,
              onPick: (t) => Navigator.pop(ctx, t),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Les WhatsApp côte à côte, tuiles de même hauteur.
class _AppGrid extends StatelessWidget {
  const _AppGrid({
    required this.targets,
    required this.logos,
    required this.onPick,
    this.highlighted,
  });

  final List<WhatsAppTarget> targets;
  final Map<WhatsAppTarget, Uint8List> logos;
  final ValueChanged<WhatsAppTarget> onPick;
  final WhatsAppTarget? highlighted;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, t) in targets.indexed) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(
              child: _AppTile(
                target: t,
                logo: logos[t],
                highlighted: t == highlighted,
                onTap: () => onPick(t),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tuile d'une appli : son logo, son nom en dessous.
class _AppTile extends StatelessWidget {
  const _AppTile({
    required this.target,
    required this.logo,
    required this.onTap,
    this.highlighted = false,
  });

  final WhatsAppTarget target;
  final Uint8List? logo;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final png = logo;
    return Semantics(
      button: true,
      label: target.label,
      // excludeSemantics retire aussi le toucher de l'InkWell : on le redonne ici.
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: StikioColors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StikioRadius.lg),
          side: highlighted
              ? const BorderSide(color: StikioColors.violet, width: 2)
              : const BorderSide(color: StikioColors.lavande, width: 1.5),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 18, 10, 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (png != null)
                  Image.memory(
                    png,
                    width: _appLogoSize,
                    height: _appLogoSize,
                    filterQuality: FilterQuality.medium,
                    gaplessPlayback: true,
                  )
                else
                  Container(
                    width: _appLogoSize,
                    height: _appLogoSize,
                    decoration: const ShapeDecoration(
                      color: StikioColors.whatsapp,
                      shape: RoundedSuperellipseBorder(
                        borderRadius: BorderRadius.all(
                          Radius.circular(StikioRadius.lg),
                        ),
                      ),
                    ),
                    child: Icon(
                      whatsAppIcon(target),
                      color: StikioColors.white,
                      size: 28,
                    ),
                  ),
                const SizedBox(height: 10),
                Text(
                  target.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: StikioTypography.bodyBold(context)
                      .copyWith(fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.75,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    report.ok
                        ? Icons.verified_rounded
                        : Icons.error_outline_rounded,
                    color: report.ok
                        ? StikioColors.succes
                        : StikioColors.erreur,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      report.ok
                          ? ctx.l.waPackCompliant
                          : ctx.l.waPointsToFix(report.errors.length),
                      style: StikioTypography.subtitle(ctx),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                report.ok ? ctx.l.waAllRulesOk : ctx.l.waWouldRefuse,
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
                            color: i.isError
                                ? StikioColors.erreurHalo
                                : StikioColors.lavande,
                            borderRadius: BorderRadius.circular(
                              StikioRadius.md,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                i.isError
                                    ? Icons.close_rounded
                                    : Icons.lightbulb_outline_rounded,
                                size: 18,
                                color: i.isError
                                    ? StikioColors.erreur
                                    : StikioColors.violet,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  i.message,
                                  style: StikioTypography.body(ctx),
                                ),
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
                label: ctx.l.gotIt,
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
