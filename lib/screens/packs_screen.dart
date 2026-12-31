import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/sticker_models.dart';
import '../onboarding/showcase_plan.dart';
import '../onboarding/onboarding.dart';
import '../onboarding/stikio_showcase.dart';
import '../services/app_log.dart';
import '../services/pack_store.dart';
import '../services/share_inbox.dart';
import '../services/sound_library.dart';
import '../services/wa_stickers.dart';
import '../services/whatsapp_service.dart';
import '../theme/stikio_theme.dart';
import '../widgets/create_flow.dart';
import '../widgets/home_nav_bar.dart';
import '../widgets/language_sheet.dart';
import '../l10n/locale_controller.dart';
import '../widgets/link_guide_sheet.dart';
import '../widgets/pack_picker.dart';
import '../widgets/stikio_widgets.dart';
import '../widgets/whatsapp_flow.dart';
import '../widgets/whats_new_sheet.dart';
import 'pack_screen.dart';
import 'sounds_screen.dart';
import 'wa_stickers_screen.dart';

/// Accueil : onglets « Stickers » et « Sons », bouton « Créer » au centre.
class PacksScreen extends StatefulWidget {
  const PacksScreen({
    super.key,
    required this.store,
    required this.sounds,
    this.tourReady = true,
  });
  final PackStore store;
  final SoundLibrary sounds;

  /// `false` tant que le splash brand est visible.
  final bool tourReady;

  @override
  State<PacksScreen> createState() => _PacksScreenState();
}

class _PacksScreenState extends State<PacksScreen> with WidgetsBindingObserver {
  final ImagePicker _picker = ImagePicker();
  final Map<String, PackWhatsAppStatus> _status = {};
  String? _publishingId;
  int _tab = 0;

  /// Un partage est en cours de traitement (les suivants attendent leur tour).
  bool _sharing = false;

  /// Lien partagé : l'utilisateur est reparti enregistrer la vidéo (heure du départ).
  DateTime? _savingSince;

  /// Stikio est bien passé en arrière-plan depuis [_savingSince].
  bool _awayToSave = false;

  PackStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshStatuses();
    // Image ou vidéo partagée depuis une autre appli : à l'ouverture et appli ouverte.
    ShareInbox.listen(_takeShared);
    _takeShared();
    if (widget.tourReady) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startHomeGuide());
    }
  }

  @override
  void didUpdateWidget(covariant PacksScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.tourReady && widget.tourReady) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startHomeGuide());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ShareInbox.listen(null);
    super.dispose();
  }

  /// Premier lancement : +, Stickers, Sons, puis la création du premier
  /// sticker (feuille Créer, studio, pack : chaque écran a son guide).
  /// Toucher + pendant le guide lance la création tout de suite.
  Future<void> _startHomeGuide() async {
    if (!mounted || !widget.tourReady || _sharing) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    if (await Onboarding.takeNews()) {
      if (!mounted) return;
      if (await showWhatsNewSheet(context) && mounted) _openTab(1);
      return;
    }
    await Onboarding.start(
      Guide.home,
      ShowcasePlan.home(),
      delay: const Duration(milliseconds: 450),
      onFinish: () {
        if (mounted) _create();
      },
    );
  }

  void _openTab(int tab) {
    setState(() => _tab = tab);
    if (tab == 1) _startSoundsGuide();
  }

  /// Première visite de l'onglet Sons.
  void _startSoundsGuide() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _tab != 1) return;
      Onboarding.start(Guide.sounds, ShowcasePlan.sounds());
    });
  }

  /// Retour après « Retour à TikTok » : la vidéo vient d'être enregistrée,
  /// la galerie (vidéos, les plus récentes d'abord) s'ouvre toute seule.
  /// Stikio ne lit pas la galerie lui-même : aucune permission n'est demandée.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final since = _savingSince;
    if (since == null) return;
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _awayToSave = true;
      return;
    }
    if (state != AppLifecycleState.resumed || !_awayToSave) return;
    _savingSince = null;
    _awayToSave = false;
    if (DateTime.now().difference(since) > const Duration(minutes: 15)) return;
    _openSavedVideo();
  }

  Future<void> _openSavedVideo() async {
    // Revenu en partageant la vidéo depuis la galerie : ce partage suffit.
    if (_sharing || await ShareInbox.hasIncoming() || !mounted) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    await _createFrom(CreateSource.video);
  }

  /// Ouvre la création sur chaque fichier partagé : « Couper » pour une vidéo,
  /// le studio pour une image. Enregistré : le pack s'ouvre, comme avec « Créer ».
  Future<void> _takeShared() async {
    if (_sharing) return;
    _sharing = true;
    try {
      while (mounted) {
        final shared = await ShareInbox.take();
        if (shared == null || !mounted) return;
        if (shared.link != null) {
          final choice = await showLinkGuideSheet(
            context,
            source: shared.linkSource,
          );
          if (!mounted) return;
          if (choice == LinkGuideChoice.pick) {
            await _createFrom(CreateSource.video);
          } else if (choice == LinkGuideChoice.back) {
            _savingSince = DateTime.now();
            _awayToSave = false;
            if (!await ShareInbox.moveToBack()) _savingSince = null;
          }
          continue;
        }
        final path = shared.path;
        if (path == null) {
          _snack(shared.errorMessage, isError: true);
          continue;
        }
        final (pack, created) = await _targetPack();
        if (!mounted) return;
        final savedId = await createStickerFromShared(
          context,
          store: store,
          sounds: widget.sounds,
          pack: pack,
          path: path,
          isVideo: shared.isVideo,
        );
        if (savedId == null) {
          await _dropIfUnused(pack, created);
          continue;
        }
        if (!mounted) return;
        setState(() => _tab = 0);
        // Sans attendre : un autre partage peut arriver pendant que le pack est ouvert.
        unawaited(_openPack(pack, justSavedId: savedId));
      }
    } finally {
      _sharing = false;
    }
  }

  Future<void> _refreshStatuses() async {
    for (final p in List<StickerPack>.from(store.packs)) {
      final s = await WhatsAppService.packStatus(p.identifier);
      if (!mounted) return;
      setState(() => _status[p.identifier] = s);
    }
  }

  void _snack(String message, {bool isError = false, bool isSuccess = false}) {
    if (!mounted) return;
    final bg = isError
        ? StikioColors.erreur
        : (isSuccess ? StikioColors.succes : StikioColors.encre);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(backgroundColor: bg, content: Text(message)));
  }

  Future<void> _openPack(
    StickerPack p, {
    String? justSavedId,
    bool syncOnOpen = false,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PackScreen(
          store: store,
          sounds: widget.sounds,
          pack: p,
          justSavedId: justSavedId,
          syncOnOpen: syncOnOpen,
        ),
      ),
    );
    _refreshStatuses();
  }

  Future<void> _newPack() async {
    final name = TextEditingController();
    final publisher = TextEditingController(text: store.defaultPublisher);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l.newPack, style: StikioTypography.title(ctx)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              maxLength: 50,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: ctx.l.packName),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: publisher,
              maxLength: 50,
              decoration: InputDecoration(labelText: ctx.l.author),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.l.cancel),
          ),
          StickerButton(
            label: ctx.l.create,
            height: 44,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final p = await store.createPack(
      name: name.text,
      publisher: publisher.text,
    );
    if (mounted) _openPack(p);
  }

  /// Pack cible d'une création depuis l'accueil (+ indique s'il vient d'être créé).
  Future<(StickerPack, bool)> _targetPack() async {
    final before = store.packs.length;
    final pack = await store.packForNewSticker();
    return (pack, store.packs.length > before);
  }

  /// Supprime un pack créé pour rien (création annulée).
  Future<void> _dropIfUnused(StickerPack pack, bool created) async {
    if (created && pack.stickers.isEmpty) await store.deletePack(pack);
  }

  /// Bouton « Créer » (et « Créer un sticker » depuis l'onglet Sons).
  Future<void> _create({PickedSound? sound}) async {
    final source = await showCreateSheet(context, sound: sound);
    if (source == null || !mounted) return;
    await _createFrom(source, sound: sound);
  }

  /// Création depuis [source] dans le pack du moment ; enregistré, le pack s'ouvre.
  Future<void> _createFrom(CreateSource source, {PickedSound? sound}) async {
    if (source == CreateSource.whatsapp) return _whatsAppStickers(sound: sound);
    final (pack, created) = await _targetPack();
    if (!mounted) return;
    if (source == CreateSource.express) {
      await _express(pack, created);
      return;
    }
    final savedId = await createSticker(
      context,
      store: store,
      sounds: widget.sounds,
      pack: pack,
      source: source,
      sound: sound,
    );
    if (savedId == null) {
      await _dropIfUnused(pack, created);
      return;
    }
    if (!mounted) return;
    setState(() => _tab = 0);
    _openPack(pack, justSavedId: savedId);
  }

  /// Stickers déjà dans WhatsApp : en choisir pour un pack, ou en ouvrir un
  /// dans le studio (avec [sound] s'il a été choisi avant).
  Future<void> _whatsAppStickers({PickedSound? sound}) async {
    final r = await Navigator.of(context).push<WaStickersOutcome>(
      MaterialPageRoute(
        builder: (_) =>
            WaStickersScreen(store: store, sounds: widget.sounds, sound: sound),
      ),
    );
    if (r == null || !mounted) return;
    setState(() => _tab = 0);
    if (r.savedId == null) _snack(r.message, isSuccess: true);
    unawaited(_openPack(r.pack, justSavedId: r.savedId));
  }

  Future<void> _express(StickerPack pack, bool created) async {
    final remaining = StickerPack.maxStickers - pack.stickers.length;
    final opts = await showBatchOptionsSheet(context, remaining: remaining);
    if (opts == null || !mounted) {
      await _dropIfUnused(pack, created);
      return;
    }
    final files = await _picker.pickMultiImage(
      maxWidth: 1280,
      maxHeight: 1280,
      limit: remaining >= 2 ? remaining : null,
    );
    if (files.isEmpty || !mounted) {
      await _dropIfUnused(pack, created);
      return;
    }
    final r = await runBatchWithProgress(
      context,
      store: store,
      pack: pack,
      files: files.take(remaining).toList(),
      options: opts,
    );
    if (r == null || !mounted) return;
    if (r.created == 0) await _dropIfUnused(pack, created);
    _snack(tr.stickersAdded(r.created, pack.name), isSuccess: r.created > 0);
    if (r.created > 0) {
      setState(() => _tab = 0);
      _openPack(pack, syncOnOpen: true);
    }
  }

  Future<void> _quickPublish(StickerPack p) async {
    setState(() => _publishingId = p.identifier);
    try {
      await publishPackFlow(
        context,
        store: store,
        pack: p,
        snack: _snack,
        onDone: _refreshStatuses,
      );
    } finally {
      if (mounted) setState(() => _publishingId = null);
    }
  }

  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Le contenu défile sous les tuiles flottantes de la barre du bas.
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _tab,
          children: [
            _buildStickersTab(),
            SoundsTab(
              library: widget.sounds,
              onCreate: (p) => _create(sound: p),
            ),
          ],
        ),
      ),
      bottomNavigationBar: HomeNavBar(
        selected: _tab,
        onSelect: _openTab,
        onCreate: () => _create(),
        createShowcase: (child) => StikioShowcase(
          showcaseKey: ShowcasePlan.createButton,
          title: ShowcaseCopy.create.title,
          description: ShowcaseCopy.create.body,
          // Toucher + : on passe directement à la création.
          onTargetTap: () => _create(),
          child: child,
        ),
        stickersShowcase: (child) => StikioShowcase(
          showcaseKey: ShowcasePlan.stickersTab,
          title: ShowcaseCopy.stickers.title,
          description: ShowcaseCopy.stickers.body,
          child: child,
        ),
        soundsShowcase: (child) => StikioShowcase(
          showcaseKey: ShowcasePlan.soundsTab,
          title: ShowcaseCopy.sounds.title,
          description: ShowcaseCopy.sounds.body,
          // Dernière bulle : on enchaîne sur la création du premier sticker.
          nextLabel: context.l.createMySticker,
          child: child,
        ),
      ),
    );
  }

  Widget _buildStickersTab() {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final packs = store.packs;
        // Hauteur de la barre flottante (+ barre de gestes) sous le corps.
        final bottom = MediaQuery.paddingOf(context).bottom;
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 8, 10),
                child: Row(
                  children: [
                    // Appui long sur le logo : envoyer le journal (aide au dépannage).
                    GestureDetector(
                      onLongPress: AppLog.share,
                      child: const StikioLogo(markSize: 30, fontSize: 26),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: context.l.language,
                      icon: const Icon(
                        Icons.translate_rounded,
                        color: StikioColors.encre,
                      ),
                      onPressed: () => showLanguageSheet(context),
                    ),
                    IconButton(
                      tooltip: context.l.newPack,
                      icon: const Icon(
                        Icons.create_new_folder_outlined,
                        color: StikioColors.encre,
                      ),
                      onPressed: _newPack,
                    ),
                  ],
                ),
              ),
            ),
            if (packs.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmpty(bottom),
              )
            else ...[
              if (WaStickers.supported)
                SliverToBoxAdapter(child: _buildWhatsAppCard()),
              SliverPadding(
                padding: EdgeInsets.only(bottom: 16 + bottom),
                sliver: SliverList.builder(
                  itemCount: packs.length,
                  itemBuilder: (_, i) => _buildPackCard(packs[i]),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildEmpty(double bottom) {
    return Padding(
      padding: EdgeInsets.fromLTRB(32, 0, 32, 48 + bottom),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const StikioMark(size: 72),
          const SizedBox(height: 16),
          Text(context.l.noSticker, style: StikioTypography.subtitle(context)),
          const SizedBox(height: 20),
          StickerButton(
            label: context.l.createSticker,
            icon: Icons.add_rounded,
            onPressed: () => _create(),
          ),
          if (WaStickers.supported) ...[
            const SizedBox(height: 12),
            StickerButton(
              label: context.l.waStickersMine,
              icon: Icons.sync_rounded,
              variant: StickerButtonVariant.secondary,
              onPressed: _whatsAppStickers,
            ),
          ],
        ],
      ),
    );
  }

  /// Entrée vers les stickers que l'utilisateur a déjà dans WhatsApp.
  Widget _buildWhatsAppCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: StikioColors.lavande,
        borderRadius: BorderRadius.circular(StikioRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(StikioRadius.lg),
          onTap: _whatsAppStickers,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
            child: Row(
              children: [
                const Icon(Icons.sync_rounded, color: StikioColors.violet),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    context.l.waStickersMine,
                    style: StikioTypography.bodyBold(context),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: StikioColors.encreDouce,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPackCard(StickerPack p) {
    final n = p.stickers.length;
    final status = _status[p.identifier] ?? PackWhatsAppStatus.empty;
    final previews = p.stickers.take(5).toList();

    Widget? trailing;
    if (status.addedSomewhere) {
      trailing = _PackPill(
        label: context.l.open,
        icon: Icons.check_circle_rounded,
        background: StikioColors.succesBg,
        foreground: StikioColors.succes,
        onTap: () => openPackInWhatsApp(
          context,
          store: store,
          status: status,
          snack: _snack,
        ),
      );
    } else if (p.isPublishable) {
      trailing = _PackPill(
        label: context.l.add,
        icon: Icons.add_rounded,
        background: StikioColors.whatsapp,
        foreground: StikioColors.white,
        relief: StikioColors.whatsappDark,
        loading: _publishingId == p.identifier,
        onTap: () => _quickPublish(p),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: StikioColors.white,
        borderRadius: BorderRadius.circular(StikioRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(StikioRadius.lg),
          onTap: () => _openPack(p),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(StikioRadius.lg),
              border: Border.all(color: StikioColors.lavande, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: PackTrayThumb(store: store, pack: p),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.name,
                            style: StikioTypography.bodyBold(context),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            p.animated
                                ? context.l.stickerCountAnimated(n)
                                : context.l.stickerCount(n),
                            style: StikioTypography.caption(context),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    ?trailing,
                  ],
                ),
                if (previews.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (var i = 0; i < 5; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: i < previews.length
                                ? Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: StikioColors.papier,
                                      borderRadius: BorderRadius.circular(
                                        StikioRadius.md,
                                      ),
                                    ),
                                    child: Image.file(
                                      store.fileOf(p, previews[i]),
                                      fit: BoxFit.contain,
                                      gaplessPlayback: true,
                                      errorBuilder: (_, _, _) =>
                                          const SizedBox.shrink(),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pilule d'état d'un pack (Ajouter / Ouvrir).
class _PackPill extends StatelessWidget {
  const _PackPill({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.relief,
    this.loading = false,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final Color? relief;
  final VoidCallback onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      // excludeSemantics retire le toucher de l'enfant : TalkBack l'active ici.
      onTap: loading ? null : onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: loading ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40, minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(StikioRadius.pill),
            boxShadow: relief == null
                ? null
                : [BoxShadow(color: relief!, offset: const Offset(0, 3))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (loading)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: foreground,
                  ),
                )
              else
                Icon(icon, size: 18, color: foreground),
              const SizedBox(width: 6),
              Text(
                label,
                style: StikioTypography.bodyBold(
                  context,
                  color: foreground,
                ).copyWith(fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
