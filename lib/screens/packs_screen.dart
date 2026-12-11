import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../models/sticker_models.dart';
import '../services/pack_store.dart';
import '../services/sound_library.dart';
import '../services/whatsapp_service.dart';
import '../theme/stikio_theme.dart';
import '../widgets/create_flow.dart';
import '../widgets/stikio_widgets.dart';
import '../widgets/whatsapp_flow.dart';
import 'pack_screen.dart';
import 'sounds_screen.dart';

/// Accueil : onglets « Stickers » et « Sons », bouton « Créer » au centre.
class PacksScreen extends StatefulWidget {
  const PacksScreen({super.key, required this.store, required this.sounds});
  final PackStore store;
  final SoundLibrary sounds;

  @override
  State<PacksScreen> createState() => _PacksScreenState();
}

class _PacksScreenState extends State<PacksScreen> {
  final ImagePicker _picker = ImagePicker();
  final Map<String, PackWhatsAppStatus> _status = {};
  String? _publishingId;
  int _tab = 0;

  PackStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _refreshStatuses();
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
    final bg = isError ? StikioColors.erreur : (isSuccess ? StikioColors.succes : StikioColors.encre);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(backgroundColor: bg, content: Text(message)));
  }

  Future<void> _openPack(StickerPack p, {String? justSavedId, bool syncOnOpen = false}) async {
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
        title: Text('Nouveau pack', style: StikioTypography.title(ctx)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              maxLength: 50,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nom du pack'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: publisher,
              maxLength: 50,
              decoration: const InputDecoration(labelText: 'Auteur'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          StickerButton(label: 'Créer', height: 44, onPressed: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (ok != true) return;
    final p = await store.createPack(name: name.text, publisher: publisher.text);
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
    _snack('${r.created} sticker(s) ajouté(s) à « ${pack.name} »', isSuccess: r.created > 0);
    if (r.created > 0) {
      setState(() => _tab = 0);
      _openPack(pack, syncOnOpen: true);
    }
  }

  Future<void> _quickPublish(StickerPack p) async {
    setState(() => _publishingId = p.identifier);
    try {
      await publishPackFlow(context, store: store, pack: p, snack: _snack, onDone: _refreshStatuses);
    } finally {
      if (mounted) setState(() => _publishingId = null);
    }
  }

  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _tab,
          children: [
            _buildStickersTab(),
            SoundsTab(library: widget.sounds, onCreate: (p) => _create(sound: p)),
          ],
        ),
      ),
      bottomNavigationBar: _HomeBar(
        selected: _tab,
        onSelect: (i) => setState(() => _tab = i),
        onCreate: () => _create(),
      ),
    );
  }

  Widget _buildStickersTab() {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final packs = store.packs;
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 8, 10),
                child: Row(
                  children: [
                    const StikioLogo(markSize: 30, fontSize: 26),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Nouveau pack',
                      icon: const Icon(Icons.create_new_folder_outlined, color: StikioColors.encre),
                      onPressed: _newPack,
                    ),
                  ],
                ),
              ),
            ),
            if (packs.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: _buildEmpty())
            else
              SliverPadding(
                padding: const EdgeInsets.only(bottom: 16),
                sliver: SliverList.builder(
                  itemCount: packs.length,
                  itemBuilder: (_, i) => _buildPackCard(packs[i]),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildEmpty() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 48),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const StikioMark(size: 72),
          const SizedBox(height: 16),
          Text('Aucun sticker', style: StikioTypography.subtitle(context)),
          const SizedBox(height: 20),
          StickerButton(
            label: 'Créer un sticker',
            icon: Icons.add_rounded,
            onPressed: () => _create(),
          ),
        ],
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
        label: 'Ouvrir',
        icon: Icons.check_circle_rounded,
        background: StikioColors.succesBg,
        foreground: StikioColors.succes,
        onTap: () => openPackInWhatsApp(context, store: store, status: status, snack: _snack),
      );
    } else if (p.isPublishable) {
      trailing = _PackPill(
        label: 'Ajouter',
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
                    SizedBox(width: 48, height: 48, child: PackTrayThumb(store: store, pack: p)),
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
                            '$n sticker${n > 1 ? 's' : ''}${p.animated ? (n > 1 ? ' · animés' : ' · animé') : ''}',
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
                                      borderRadius: BorderRadius.circular(StikioRadius.md),
                                    ),
                                    child: Image.file(
                                      store.fileOf(p, previews[i]),
                                      fit: BoxFit.contain,
                                      gaplessPlayback: true,
                                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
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

/// Barre du bas : Stickers · Créer · Sons.
class _HomeBar extends StatelessWidget {
  const _HomeBar({required this.selected, required this.onSelect, required this.onCreate});
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    Widget item(int i, IconData icon, IconData activeIcon, String label) {
      final on = selected == i;
      final color = on ? StikioColors.violet : StikioColors.encreDouce;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              onSelect(i);
            },
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 56,
                  height: 30,
                  decoration: BoxDecoration(
                    color: on ? StikioColors.lavande : Colors.transparent,
                    borderRadius: BorderRadius.circular(StikioRadius.pill),
                  ),
                  child: Icon(on ? activeIcon : icon, color: color, size: 23),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: GoogleFonts.dmSans(
                    fontSize: 12,
                    fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: StikioColors.white,
        border: Border(top: BorderSide(color: StikioColors.lavande)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Row(
            children: [
              item(0, Icons.collections_bookmark_outlined, Icons.collections_bookmark_rounded, 'Stickers'),
              Semantics(
                button: true,
                label: 'Créer un sticker',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    onCreate();
                  },
                  child: SizedBox(
                    width: 96,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 64,
                          height: 34,
                          decoration: BoxDecoration(
                            color: StikioColors.soleil,
                            borderRadius: BorderRadius.circular(StikioRadius.pill),
                            boxShadow: const [
                              BoxShadow(color: StikioColors.soleilDark, offset: Offset(0, 3)),
                            ],
                          ),
                          child: const Icon(Icons.add_rounded, color: StikioColors.encre, size: 28),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Créer',
                          style: GoogleFonts.dmSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: StikioColors.encre,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              item(1, Icons.graphic_eq_rounded, Icons.graphic_eq_rounded, 'Sons'),
            ],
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
      excludeSemantics: true,
      child: GestureDetector(
        onTap: loading ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40, minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(StikioRadius.pill),
            boxShadow: relief == null ? null : [BoxShadow(color: relief!, offset: const Offset(0, 3))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (loading)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2.2, color: foreground),
                )
              else
                Icon(icon, size: 18, color: foreground),
              const SizedBox(width: 6),
              Text(
                label,
                style: StikioTypography.bodyBold(context, color: foreground).copyWith(fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
