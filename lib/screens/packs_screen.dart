import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../models/sticker_models.dart';
import '../services/pack_store.dart';
import '../services/whatsapp_service.dart';
import '../theme/stikio_theme.dart';
import '../widgets/stikio_widgets.dart';
import '../widgets/whatsapp_flow.dart';
import 'editor_screen.dart';
import 'pack_screen.dart';

/// Accueil : création express + liste de tous les packs.
class PacksScreen extends StatefulWidget {
  const PacksScreen({super.key, required this.store});
  final PackStore store;

  @override
  State<PacksScreen> createState() => _PacksScreenState();
}

class _PacksScreenState extends State<PacksScreen> {
  final ImagePicker _picker = ImagePicker();
  final Map<String, PackWhatsAppStatus> _status = {};
  String? _publishingId;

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
    final bg = isError
        ? StikioColors.erreur
        : (isSuccess ? StikioColors.succes : StikioColors.encre);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(backgroundColor: bg, content: Text(message)));
  }

  Future<void> _openPack(StickerPack p, {String? justSavedId, bool syncOnOpen = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PackScreen(
          store: store,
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
              decoration: const InputDecoration(
                labelText: 'Nom du pack',
                hintText: 'Ex. Réactions de la team',
              ),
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
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          StickerButton(
            label: 'Créer',
            height: 44,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final p = await store.createPack(name: name.text, publisher: publisher.text);
    if (mounted) _openPack(p);
  }

  /// Pack cible d'une création rapide (+ indique s'il vient d'être créé).
  Future<(StickerPack, bool)> _targetPack() async {
    final before = store.packs.length;
    final pack = await store.packForNewSticker();
    return (pack, store.packs.length > before);
  }

  /// Supprime un pack créé pour rien (création annulée).
  Future<void> _dropIfUnused(StickerPack pack, bool created) async {
    if (created && pack.stickers.isEmpty) await store.deletePack(pack);
  }

  Future<void> _quickStudio({bool text = false, bool sound = false}) async {
    final (pack, created) = await _targetPack();
    if (!mounted) return;
    final savedId = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => EditorScreen(
          store: store,
          pack: pack,
          startWithTextMode: text,
          startOnSoundTab: sound,
        ),
      ),
    );
    if (savedId != null) {
      if (mounted) _openPack(pack, justSavedId: savedId);
    } else {
      await _dropIfUnused(pack, created);
    }
  }

  Future<void> _quickExpress() async {
    final (pack, created) = await _targetPack();
    if (!mounted) return;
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
    if (r.created > 0) _openPack(pack, syncOnOpen: true);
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

  Widget _quickAction({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool accent = false,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
          decoration: BoxDecoration(
            color: accent ? StikioColors.soleil : StikioColors.white,
            borderRadius: BorderRadius.circular(StikioRadius.lg),
            boxShadow: [
              BoxShadow(
                color: accent ? StikioColors.soleilDark : StikioColors.violet.withValues(alpha: 0.18),
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: accent ? StikioColors.encre : StikioColors.violet, size: 26),
              const SizedBox(height: 8),
              Text(title, style: StikioTypography.bodyBold(context).copyWith(fontSize: 14)),
              Text(
                subtitle,
                style: StikioTypography.caption(context).copyWith(fontSize: 11),
                maxLines: 2,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHero() {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: StikioColors.violet,
        borderRadius: BorderRadius.circular(StikioRadius.xl),
        boxShadow: const [BoxShadow(color: StikioColors.violetDark, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Crée. Envoie. Fais rire.',
            style: StikioTypography.title(context, color: StikioColors.white).copyWith(fontSize: 24),
          ),
          const SizedBox(height: 4),
          Text(
            'Tes stickers arrivent dans WhatsApp en un seul tap.',
            style: StikioTypography.caption(context, color: StikioColors.lavande),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _quickAction(
                icon: Icons.auto_awesome_rounded,
                title: 'Pack express',
                subtitle: 'Photos → stickers IA',
                accent: true,
                onTap: _quickExpress,
              ),
              const SizedBox(width: 10),
              _quickAction(
                icon: Icons.brush_outlined,
                title: 'Studio',
                subtitle: 'Photo, vidéo, GIF',
                onTap: _quickStudio,
              ),
              const SizedBox(width: 10),
              _quickAction(
                icon: Icons.title_rounded,
                title: 'Texte',
                subtitle: 'Réactions animées',
                onTap: () => _quickStudio(text: true),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildSoundBanner(),
        ],
      ),
    );
  }

  /// Entrée « Sticker sonore » : photo / vidéo + voix, son ou bruitage.
  Widget _buildSoundBanner() {
    return Material(
      color: StikioColors.encre,
      borderRadius: BorderRadius.circular(StikioRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(StikioRadius.lg),
        onTap: () => _quickStudio(sound: true),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: StikioColors.soleil, shape: BoxShape.circle),
                child: const Icon(Icons.volume_up_rounded, color: StikioColors.encre),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Sticker sonore',
                            overflow: TextOverflow.ellipsis,
                            style: StikioTypography.bodyBold(context, color: StikioColors.white)
                                .copyWith(fontSize: 15),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: StikioColors.soleil,
                            borderRadius: BorderRadius.circular(StikioRadius.pill),
                          ),
                          child: Text(
                            'NOUVEAU',
                            style: StikioTypography.caption(context, color: StikioColors.encre)
                                .copyWith(fontSize: 10, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Photo ou vidéo + ta voix, un son ou un bruitage',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: StikioTypography.caption(context, color: StikioColors.lavande)
                          .copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: StikioColors.white),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPackCard(StickerPack p) {
    final n = p.stickers.length;
    final status = _status[p.identifier] ?? PackWhatsAppStatus.empty;
    final previews = p.stickers.take(4).toList();

    // État WhatsApp lisible d'un coup d'œil (comme Stickify : « Add » / « Added »).
    final Widget trailing;
    if (!p.isPublishable) {
      final missing = StickerPack.minStickers - n;
      trailing = _PackPill(
        label: 'Encore $missing',
        icon: Icons.add_rounded,
        background: StikioColors.soleil,
        foreground: StikioColors.encre,
        relief: StikioColors.soleilDark,
        onTap: () => _openPack(p),
      );
    } else if (status.addedSomewhere) {
      trailing = _PackPill(
        label: 'Ouvrir',
        icon: Icons.check_circle_rounded,
        background: StikioColors.succesBg,
        foreground: StikioColors.succes,
        onTap: () => openPackInWhatsApp(context, store: store, status: status, snack: _snack),
      );
    } else {
      trailing = _PackPill(
        label: 'Ajouter',
        icon: Icons.add_to_home_screen_rounded,
        background: StikioColors.whatsapp,
        foreground: StikioColors.white,
        relief: StikioColors.whatsappDark,
        loading: _publishingId == p.identifier,
        onTap: () => _quickPublish(p),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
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
              border: Border.all(color: StikioColors.lavande, width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(width: 56, height: 56, child: PackTrayThumb(store: store, pack: p)),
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
                          const SizedBox(height: 2),
                          Text(
                            '${p.publisher} · $n/${StickerPack.maxStickers}${p.animated ? ' · animé' : ''}',
                            style: StikioTypography.caption(context),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (status.addedSomewhere)
                            Text(
                              status.addedEverywhere
                                  ? 'Dans WhatsApp ✓'
                                  : 'Dans ${status.addedIn.entries.where((e) => e.value).map((e) => e.key.label).join(', ')} ✓',
                              style: StikioTypography.caption(context, color: StikioColors.succes)
                                  .copyWith(fontWeight: FontWeight.w700),
                            ),
                        ],
                      ),
                    ),
                    trailing,
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(StikioRadius.pill),
                  child: LinearProgressIndicator(
                    minHeight: 6,
                    value: n / StickerPack.maxStickers,
                    color: p.isPublishable ? StikioColors.violet : StikioColors.soleilDark,
                    backgroundColor: StikioColors.lavande,
                  ),
                ),
                if (previews.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final s in previews) ...[
                        Expanded(
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: StikioColors.papier,
                                borderRadius: BorderRadius.circular(StikioRadius.md),
                              ),
                              child: Image.file(
                                store.fileOf(p, s),
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                                errorBuilder: (_, _, _) => const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      for (var i = previews.length; i < 4; i++) ...[
                        const Expanded(child: SizedBox()),
                        const SizedBox(width: 6),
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

  Widget _buildEmpty() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
      child: Column(
        children: [
          const StikioMark(size: 64),
          const SizedBox(height: 14),
          Text('Aucun pack pour l’instant', style: StikioTypography.subtitle(context)),
          const SizedBox(height: 6),
          Text(
            'Lance le Pack express : choisis quelques photos, Stikio les détoure et '
            'les transforme en stickers WhatsApp.',
            textAlign: TextAlign.center,
            style: StikioTypography.body(context, color: StikioColors.encreDouce),
          ),
          const SizedBox(height: 18),
          StickerButton(
            label: 'Créer mon premier pack',
            icon: Icons.add_rounded,
            expanded: true,
            onPressed: _newPack,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final packs = store.packs;
        return Scaffold(
          body: SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                    child: Row(
                      children: [
                        const StikioLogo(markSize: 34, fontSize: 28),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: StikioColors.lavande,
                            borderRadius: BorderRadius.circular(StikioRadius.pill),
                          ),
                          child: Text(
                            '${packs.length} pack${packs.length > 1 ? 's' : ''} · ${store.totalStickers} stickers',
                            style: StikioTypography.caption(context, color: StikioColors.violet)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(child: _buildHero()),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('MES PACKS', style: StikioTypography.kicker(context)),
                        ),
                        StickerChip(
                          label: 'Nouveau pack',
                          selected: false,
                          leading: const Icon(Icons.add_rounded, size: 18, color: StikioColors.violet),
                          onTap: _newPack,
                        ),
                      ],
                    ),
                  ),
                ),
                if (packs.isEmpty)
                  SliverToBoxAdapter(child: _buildEmpty())
                else
                  SliverList.builder(
                    itemCount: packs.length,
                    itemBuilder: (_, i) => _buildPackCard(packs[i]),
                  ),
                SliverToBoxAdapter(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 8, 0, 16),
                      child: Text(
                        'FAIT PAR CAPSLOCK',
                        style: GoogleFonts.dmSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2.4,
                          color: StikioColors.encreDouce,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Bouton-pilule d'état d'un pack sur l'accueil.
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
      child: GestureDetector(
        onTap: loading ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
                  width: 18,
                  height: 18,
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
