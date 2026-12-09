import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../models/sticker_models.dart';
import '../services/batch_creator.dart';
import '../services/pack_store.dart';
import '../services/pack_validator.dart';
import '../services/whatsapp_service.dart';
import '../theme/stikio_theme.dart';
import '../widgets/emoji_picker_sheet.dart';
import '../widgets/sound_sticker_flow.dart';
import '../widgets/stikio_widgets.dart';
import '../widgets/whatsapp_flow.dart';
import 'editor_screen.dart';

enum _Filter { all, withSound, withoutSound, animated }

class PackScreen extends StatefulWidget {
  const PackScreen({
    super.key,
    required this.store,
    required this.pack,
    this.justSavedId,
    this.syncOnOpen = false,
  });
  final PackStore store;
  final StickerPack pack;

  /// Sticker qui vient d'être enregistré (depuis l'accueil) : le pack est
  /// synchronisé avec WhatsApp, puis on propose le sticker sonore s'il a un son.
  final String? justSavedId;

  /// Des stickers viennent d'être ajoutés (Pack express) : synchroniser.
  final bool syncOnOpen;

  @override
  State<PackScreen> createState() => _PackScreenState();
}

class _PackScreenState extends State<PackScreen> {
  final AudioPlayer _player = AudioPlayer();
  final ImagePicker _picker = ImagePicker();
  String? _playingId;
  _Filter _filter = _Filter.all;
  bool _publishing = false;
  bool _reorderMode = false;
  PackWhatsAppStatus _status = PackWhatsAppStatus.empty;

  PackStore get store => widget.store;
  StickerPack get pack => widget.pack;

  @override
  void initState() {
    super.initState();
    store.markUsed(pack);
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingId = null);
    });
    _refreshStatus();
    final savedId = widget.justSavedId;
    if (savedId != null || widget.syncOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _afterSave(savedId, offerSound: savedId != null, quiet: widget.syncOnOpen);
      });
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _refreshStatus() async {
    final s = await WhatsAppService.packStatus(pack.identifier);
    if (mounted) setState(() => _status = s);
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

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _openEditor({
    StickerItem? editing,
    bool startWithText = false,
    bool startOnSound = false,
  }) async {
    if (editing == null && pack.isFull) {
      _snack('Ce pack contient déjà ${StickerPack.maxStickers} stickers. Crée un nouveau pack !');
      return;
    }
    await _player.stop();
    if (!mounted) return;
    final audioBefore = editing?.audio;
    final savedId = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => EditorScreen(
          store: store,
          pack: pack,
          editingSticker: editing,
          startWithTextMode: startWithText,
          startOnSoundTab: startOnSound,
        ),
      ),
    );
    if (savedId == null || !mounted) return;
    // Nouveau son (sticker créé ou son changé) : proposer le sticker sonore WhatsApp.
    final i = pack.stickers.indexWhere((s) => s.id == savedId);
    final audioAfter = i == -1 ? null : pack.stickers[i].audio;
    await _afterSave(
      savedId,
      offerSound: audioAfter != null && audioAfter != audioBefore,
    );
  }

  /// Après un enregistrement : le pack part dans WhatsApp (comme Stickify),
  /// puis, si le sticker a un nouveau son, proposition du sticker sonore.
  Future<void> _afterSave(String? savedId, {bool offerSound = false, bool quiet = false}) async {
    final action = await syncPackAfterSave(
      context,
      store: store,
      pack: pack,
      snack: _snack,
      onDone: _refreshStatus,
      quietIfSynced: quiet,
    );
    if (!mounted) return;
    if (action == AfterSaveAction.createMore) {
      await _showCreateSheet();
      return;
    }
    if (offerSound && savedId != null) {
      await offerSoundSticker(context, store: store, pack: pack, stickerId: savedId, snack: _snack);
    }
  }

  /// Choix de la source d'un nouveau sticker (case « + » de la grille).
  Future<void> _showCreateSheet() async {
    if (pack.isFull) {
      _snack('Ce pack contient déjà ${StickerPack.maxStickers} stickers. Crée un nouveau pack !');
      return;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) {
        Widget item(String value, IconData icon, String title, String subtitle, {Color? color}) =>
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(StikioRadius.md)),
              leading: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color ?? StikioColors.lavande,
                  borderRadius: BorderRadius.circular(StikioRadius.md),
                ),
                child: Icon(icon, color: StikioColors.encre),
              ),
              title: Text(title, style: StikioTypography.bodyBold(ctx)),
              subtitle: Text(subtitle, style: StikioTypography.caption(ctx)),
              onTap: () => Navigator.pop(ctx, value),
            );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Text('Nouveau sticker', style: StikioTypography.subtitle(ctx)),
                ),
                item('studio', Icons.brush_outlined, 'Photo, vidéo ou GIF',
                    'Détourage IA, découpe, texte, animation'),
                item('sound', Icons.volume_up_rounded, 'Sticker sonore',
                    'Ta voix, un son ou un bruitage', color: StikioColors.soleil),
                item('text', Icons.title_rounded, 'Sticker texte', 'Réaction animée en un tap'),
                item('batch', Icons.auto_awesome_rounded, 'Pack express',
                    'Plusieurs photos d’un coup'),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted) return;
    switch (choice) {
      case 'studio':
        await _openEditor();
      case 'sound':
        await _openEditor(startOnSound: true);
      case 'text':
        await _openEditor(startWithText: true);
      case 'batch':
        await _batchCreate();
    }
  }

  Future<void> _openInWhatsApp() =>
      openPackInWhatsApp(context, store: store, status: _status, snack: _snack);

  Future<void> _togglePlay(StickerItem s) async {
    if (_playingId == s.id) {
      await _player.stop();
      setState(() => _playingId = null);
      return;
    }
    final f = store.audioOf(pack, s);
    if (f == null) return;
    HapticFeedback.selectionClick();
    await _player.stop();
    setState(() => _playingId = s.id);
    await _player.play(DeviceFileSource(f.path));
  }

  Future<void> _publish() async {
    setState(() => _publishing = true);
    try {
      await publishPackFlow(
        context,
        store: store,
        pack: pack,
        snack: _snack,
        onDone: _refreshStatus,
      );
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Future<void> _validate() async {
    await store.save(pack);
    final report = await PackValidator.validate(store, pack);
    if (!mounted) return;
    await showPackReport(context, pack: pack, report: report);
  }

  Future<void> _editInfo() async {
    final name = TextEditingController(text: pack.name);
    final publisher = TextEditingController(text: pack.publisher);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Infos du pack', style: StikioTypography.title(ctx)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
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
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          StickerButton(
            label: 'Enregistrer',
            height: 44,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty && publisher.text.trim().isNotEmpty) {
      await store.updatePackInfo(pack, name.text, publisher.text);
      _snack('Infos mises à jour', isSuccess: true);
    }
  }

  Future<void> _deletePack() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Supprimer ce pack ?', style: StikioTypography.title(ctx)),
        content: Text(
          '« ${pack.name} » et ses ${pack.stickers.length} stickers seront supprimés. '
          'S’il est dans WhatsApp, il en disparaîtra aussi.',
          style: StikioTypography.body(ctx),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer', style: TextStyle(color: StikioColors.erreur)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _player.stop();
    await store.deletePack(pack);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _sharePackFiles() async {
    final files = [
      for (final s in pack.stickers)
        if (store.fileOf(pack, s).existsSync()) XFile(store.fileOf(pack, s).path),
    ];
    if (files.isEmpty) return;
    await SharePlus.instance.share(ShareParams(files: files, text: pack.name));
  }

  Future<StickerPack?> _pickOtherPack({required String title}) async {
    final others = store.packs.where((p) => p.identifier != pack.identifier).toList();
    return showModalBottomSheet<StickerPack>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text(title, style: StikioTypography.subtitle(ctx)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.add_circle_outline, color: StikioColors.violet),
                      title: const Text('Nouveau pack'),
                      onTap: () async {
                        final p = await store.createPack();
                        if (ctx.mounted) Navigator.pop(ctx, p);
                      },
                    ),
                    for (final p in others)
                      ListTile(
                        enabled: !p.isFull,
                        leading: SizedBox(
                          width: 40,
                          height: 40,
                          child: PackTrayThumb(store: store, pack: p),
                        ),
                        title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          p.isFull ? 'Plein (30/30)' : '${p.stickers.length}/${StickerPack.maxStickers}',
                        ),
                        onTap: () => Navigator.pop(ctx, p),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _transfer(StickerItem s, {required bool move}) async {
    final target = await _pickOtherPack(title: move ? 'Déplacer vers…' : 'Copier vers…');
    if (target == null) return;
    final ok = move
        ? await store.moveSticker(s, from: pack, to: target)
        : await store.copySticker(s, from: pack, to: target);
    _snack(
      ok
          ? '${move ? 'Déplacé' : 'Copié'} vers « ${target.name} »'
          : '« ${target.name} » est plein.',
      isSuccess: ok,
      isError: !ok,
    );
  }

  Future<void> _batchCreate() async {
    final remaining = StickerPack.maxStickers - pack.stickers.length;
    if (remaining <= 0) {
      _snack('Ce pack est plein.');
      return;
    }
    final opts = await showBatchOptionsSheet(context, remaining: remaining);
    if (opts == null || !mounted) return;
    final files = await _picker.pickMultiImage(
      maxWidth: 1280,
      maxHeight: 1280,
      limit: remaining >= 2 ? remaining : null,
    );
    if (files.isEmpty || !mounted) return;
    final picked = files.take(remaining).toList();
    final result = await runBatchWithProgress(
      context,
      store: store,
      pack: pack,
      files: picked,
      options: opts,
    );
    if (result == null) return;
    final parts = <String>['${result.created} sticker(s) créé(s)'];
    if (opts.aiCutout && result.aiCut < result.created) {
      parts.add('détourage IA indisponible pour ${result.created - result.aiCut}');
    }
    if (result.skippedFull > 0) parts.add('${result.skippedFull} ignoré(s) : pack plein');
    if (result.failed > 0) parts.add('${result.failed} échec(s)');
    _snack(parts.join(' · '), isSuccess: result.created > 0);
    if (result.created > 0 && mounted) await _afterSave(null, quiet: true);
  }

  Future<void> _editEmojis(StickerItem s) async {
    final next = await showEmojiPicker(context, initial: s.emojis);
    if (next == null) return;
    await store.setEmojis(pack, s, next);
  }

  void _showActions(StickerItem s) {
    HapticFeedback.mediumImpact();
    final hasAudio = store.audioOf(pack, s) != null;
    if (hasAudio && _playingId != s.id) _togglePlay(s);
    final isTray = pack.traySticker?.id == s.id;

    Widget tile(IconData icon, String label, VoidCallback onTap, {Color? color}) => ListTile(
          dense: true,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(StikioRadius.md)),
          leading: Icon(icon, color: color ?? StikioColors.encre),
          title: Text(label, style: TextStyle(color: color)),
          onTap: onTap,
        );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        void close() => Navigator.pop(ctx);
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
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
                  Row(
                    children: [
                      Container(
                        width: 96,
                        height: 96,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: StikioColors.lavande,
                          borderRadius: BorderRadius.circular(StikioRadius.lg),
                        ),
                        child: Image.file(store.fileOf(pack, s), fit: BoxFit.contain),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.label.isNotEmpty ? s.label : 'Sticker Stikio',
                              style: StikioTypography.subtitle(ctx),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${s.isTrulyAnimated ? 'Animé' : 'Statique'} · ${hasAudio ? 'Avec son' : 'Sans son'}${isTray ? ' · Icône du pack' : ''}',
                              style: StikioTypography.caption(ctx),
                            ),
                            const SizedBox(height: 6),
                            GestureDetector(
                              onTap: () {
                                close();
                                _editEmojis(s);
                              },
                              child: Text(
                                '${s.emojis.join(' ')}  ✎',
                                style: const TextStyle(fontSize: 20),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  StickerButton(
                    label: 'Envoyer dans WhatsApp',
                    icon: Icons.send_rounded,
                    expanded: true,
                    onPressed: () {
                      close();
                      useStickerInWhatsApp(
                        context,
                        store: store,
                        pack: pack,
                        sticker: s,
                        snack: _snack,
                        onCreateMore: _showCreateSheet,
                        onDone: _refreshStatus,
                      );
                    },
                  ),
                  if (hasAudio) ...[
                    const SizedBox(height: 8),
                    StickerButton(
                      label: 'Sticker sonore WhatsApp',
                      icon: Icons.volume_up_rounded,
                      variant: StickerButtonVariant.accent,
                      expanded: true,
                      onPressed: () {
                        close();
                        showSoundStickerSheet(context,
                            store: store, pack: pack, sticker: s, snack: _snack);
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: StickerButton(
                            label: 'Image + son',
                            icon: Icons.graphic_eq_rounded,
                            variant: StickerButtonVariant.secondary,
                            height: 48,
                            onPressed: () {
                              close();
                              sendStickerToChat(context,
                                  store: store,
                                  pack: pack,
                                  sticker: s,
                                  snack: _snack,
                                  withAudio: true);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: StickerButton(
                            label: 'Son seul',
                            icon: Icons.mic_none_rounded,
                            variant: StickerButtonVariant.secondary,
                            height: 48,
                            onPressed: () {
                              close();
                              sendStickerToChat(context,
                                  store: store,
                                  pack: pack,
                                  sticker: s,
                                  snack: _snack,
                                  audioOnly: true);
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  if (hasAudio)
                    tile(Icons.play_circle_outline, 'Écouter le son', () {
                      close();
                      _togglePlay(s);
                    }, color: StikioColors.violet),
                  tile(Icons.edit_outlined, 'Modifier dans le studio', () {
                    close();
                    _openEditor(editing: s);
                  }),
                  tile(
                    hasAudio ? Icons.tune_rounded : Icons.add_circle_outline_rounded,
                    hasAudio ? 'Retoucher le son (découpe, effets)' : 'Ajouter un son',
                    () {
                      close();
                      _openEditor(editing: s, startOnSound: true);
                    },
                    color: hasAudio ? null : StikioColors.violet,
                  ),
                  tile(Icons.emoji_emotions_outlined, 'Choisir les emojis', () {
                    close();
                    _editEmojis(s);
                  }),
                  if (!isTray)
                    tile(Icons.workspace_premium_outlined, "Utiliser comme icône du pack", () async {
                      close();
                      await store.setTraySticker(pack, s);
                      _snack('Icône du pack mise à jour', isSuccess: true);
                    }),
                  tile(Icons.drive_file_move_outline, 'Déplacer vers un autre pack', () {
                    close();
                    _transfer(s, move: true);
                  }),
                  tile(Icons.library_add_outlined, 'Copier vers un autre pack', () {
                    close();
                    _transfer(s, move: false);
                  }),
                  if (!pack.isFull)
                    tile(Icons.copy_outlined, 'Dupliquer', () async {
                      close();
                      await store.duplicateSticker(pack, s);
                      _snack('Sticker dupliqué', isSuccess: true);
                    }),
                  tile(Icons.image_outlined, 'Envoyer comme photo dans WhatsApp', () {
                    close();
                    sendStickerToChat(context,
                        store: store, pack: pack, sticker: s, snack: _snack);
                  }),
                  tile(Icons.ios_share_rounded, 'Partager vers une autre appli', () {
                    close();
                    SharePlus.instance.share(
                      ShareParams(files: [XFile(store.fileOf(pack, s).path)]),
                    );
                  }),
                  tile(Icons.delete_outline, 'Supprimer ce sticker', () async {
                    close();
                    if (_playingId == s.id) {
                      await _player.stop();
                      _playingId = null;
                    }
                    await store.removeSticker(pack, s);
                    _snack('Sticker supprimé');
                  }, color: StikioColors.erreur),
                ],
              ),
            ),
          ),
        );
      },
    ).whenComplete(() {
      if (_playingId == s.id) {
        _player.stop();
        if (mounted) setState(() => _playingId = null);
      }
    });
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const StikioMark(size: 76),
            const SizedBox(height: 18),
            Text('Pack vide', style: StikioTypography.title(context), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              'Crée ton premier sticker : il part dans WhatsApp dès l’enregistrement.',
              style: StikioTypography.body(context, color: StikioColors.encreDouce),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            StickerButton(
              label: 'Pack express : plusieurs photos',
              icon: Icons.auto_awesome_rounded,
              expanded: true,
              onPressed: _batchCreate,
            ),
            const SizedBox(height: 12),
            StickerButton(
              label: 'Créer dans le studio',
              icon: Icons.brush_outlined,
              variant: StickerButtonVariant.secondary,
              expanded: true,
              onPressed: () => _openEditor(),
            ),
            const SizedBox(height: 12),
            StickerButton(
              label: 'Sticker texte',
              icon: Icons.title_rounded,
              variant: StickerButtonVariant.accent,
              expanded: true,
              onPressed: () => _openEditor(startWithText: true),
            ),
            const SizedBox(height: 12),
            StickerButton(
              label: 'Sticker sonore',
              icon: Icons.volume_up_rounded,
              variant: StickerButtonVariant.secondary,
              expanded: true,
              onPressed: () => _openEditor(startOnSound: true),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusBadge(String text, Color fg, Color bg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(StikioRadius.pill)),
        child: Text(
          text,
          style: StikioTypography.caption(context, color: fg).copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _buildGrid(List<StickerItem> items) {
    // Vue « Tous » : case « + » en tête et cases vides jusqu'au minimum WhatsApp,
    // comme Sticker Maker / Stickify (on voit tout de suite ce qu'il manque).
    final slots = !_reorderMode && _filter == _Filter.all;
    final showAdd = slots && !pack.isFull;
    final lead = showAdd ? 1 : 0;
    final empty = slots ? (StickerPack.minStickers - items.length).clamp(0, StickerPack.minStickers) : 0;
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: lead + items.length + empty,
      itemBuilder: (context, cell) {
        if (showAdd && cell == 0) return _AddStickerTile(onTap: _showCreateSheet);
        final i = cell - lead;
        if (i >= items.length) {
          return EmptyStickerSlot(
            number: i + 1,
            caption: 'requis',
            onTap: _showCreateSheet,
          );
        }
        final s = items[i];
        final tile = StickerTile(
          file: store.fileOf(pack, s),
          animated: s.isTrulyAnimated,
          hasAudio: store.audioOf(pack, s) != null,
          isPlaying: _playingId == s.id,
          isTray: pack.traySticker?.id == s.id,
          onTap: _reorderMode ? null : () => _showActions(s),
          onLongPress: _reorderMode ? null : () => _showActions(s),
          onSoundTap: () => _togglePlay(s),
        );
        if (!_reorderMode) return tile;

        final index = pack.stickers.indexOf(s);
        return DragTarget<int>(
          onWillAcceptWithDetails: (d) => d.data != index,
          onAcceptWithDetails: (d) {
            HapticFeedback.selectionClick();
            store.reorderStickers(pack, d.data, index);
          },
          builder: (context, candidates, _) => LongPressDraggable<int>(
            data: index,
            delay: const Duration(milliseconds: 120),
            feedback: SizedBox(
              width: 96,
              height: 96,
              child: Material(
                color: Colors.transparent,
                child: Opacity(opacity: 0.9, child: tile),
              ),
            ),
            childWhenDragging: Opacity(opacity: 0.3, child: tile),
            child: AnimatedScale(
              duration: const Duration(milliseconds: 120),
              scale: candidates.isNotEmpty ? 0.9 : 1.0,
              child: tile,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.packById(pack.identifier) == null) {
          return const Scaffold(body: SizedBox.shrink());
        }
        final all = pack.stickers;
        final withSound = all.where((s) => store.audioOf(pack, s) != null).length;
        final animatedCount = all.where((s) => s.isTrulyAnimated).length;
        final filtered = switch (_filter) {
          _Filter.all => all,
          _Filter.withSound => all.where((s) => store.audioOf(pack, s) != null).toList(),
          _Filter.withoutSound => all.where((s) => store.audioOf(pack, s) == null).toList(),
          _Filter.animated => all.where((s) => s.isTrulyAnimated).toList(),
        };
        final canPublish = pack.isPublishable;
        final inWhatsApp = _status.addedSomewhere;

        final missing = StickerPack.minStickers - all.length;
        final publishLabel = !canPublish
            ? 'Encore $missing sticker${missing > 1 ? 's' : ''} (${all.length}/${StickerPack.minStickers})'
            : inWhatsApp
                ? 'Ouvrir WhatsApp'
                : 'Ajouter à WhatsApp (${all.length}/${StickerPack.maxStickers})';

        return Scaffold(
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 4),
                  child: Row(
                    children: [
                      StickerCircleButton(
                        icon: Icons.arrow_back_rounded,
                        tooltip: 'Mes packs',
                        onPressed: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          pack.name,
                          style: StikioTypography.title(context).copyWith(fontSize: 24),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      StickerCircleButton(
                        icon: Icons.edit_outlined,
                        tooltip: 'Modifier les infos du pack',
                        onPressed: _editInfo,
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert_rounded),
                        onSelected: (v) {
                          switch (v) {
                            case 'check':
                              _validate();
                            case 'addOther':
                              _publish();
                            case 'reorder':
                              setState(() {
                                _reorderMode = !_reorderMode;
                                _filter = _Filter.all;
                              });
                            case 'share':
                              _sharePackFiles();
                            case 'delete':
                              _deletePack();
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'check', child: Text('Vérifier pour WhatsApp')),
                          if (inWhatsApp && !_status.addedEverywhere && canPublish)
                            PopupMenuItem(
                              value: 'addOther',
                              child: Text('Ajouter aussi à ${_status.missingIn.first.label}'),
                            ),
                          PopupMenuItem(
                            value: 'reorder',
                            enabled: all.length > 1,
                            child: Text(_reorderMode ? 'Terminer le tri' : 'Réorganiser'),
                          ),
                          const PopupMenuItem(value: 'share', child: Text('Partager les images')),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Supprimer le pack',
                                style: TextStyle(color: StikioColors.erreur)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${pack.publisher} · ${all.length} sticker${all.length > 1 ? 's' : ''} · $withSound avec son',
                        style: StikioTypography.caption(context),
                      ),
                      if (pack.animated)
                        _statusBadge('ANIMÉ', StikioColors.encre, StikioColors.soleil),
                      for (final e in _status.addedIn.entries)
                        if (e.value)
                          _statusBadge(
                            e.key == WhatsAppTarget.business ? 'Business ✓' : 'WhatsApp ✓',
                            StikioColors.succes,
                            StikioColors.succesBg,
                          ),
                    ],
                  ),
                ),
                if (_reorderMode)
                  _InfoBanner(
                    icon: Icons.open_with_rounded,
                    text: 'Maintiens puis glisse un sticker sur un autre pour changer l’ordre.',
                    action: 'OK',
                    onAction: () => setState(() => _reorderMode = false),
                  )
                else if (withSound > 0)
                  const _InfoBanner(
                    icon: Icons.graphic_eq_rounded,
                    text: 'Touche un sticker avec son → « Sticker sonore WhatsApp » : '
                        'Stikio prépare la vidéo et ouvre WhatsApp, son inclus.',
                  ),
                if (all.isNotEmpty && !_reorderMode)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          StickerChip(
                            label: 'Tous (${all.length})',
                            selected: _filter == _Filter.all,
                            onTap: () => setState(() => _filter = _Filter.all),
                          ),
                          const SizedBox(width: 8),
                          StickerChip(
                            label: 'Avec son ($withSound)',
                            selected: _filter == _Filter.withSound,
                            onTap: () => setState(() => _filter = _Filter.withSound),
                          ),
                          const SizedBox(width: 8),
                          StickerChip(
                            label: 'Sans son (${all.length - withSound})',
                            selected: _filter == _Filter.withoutSound,
                            onTap: () => setState(() => _filter = _Filter.withoutSound),
                          ),
                          if (animatedCount > 0) ...[
                            const SizedBox(width: 8),
                            StickerChip(
                              label: 'Animés ($animatedCount)',
                              selected: _filter == _Filter.animated,
                              onTap: () => setState(() => _filter = _Filter.animated),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: all.isEmpty
                      ? _buildEmptyState()
                      : filtered.isEmpty
                          ? Center(
                              child: Text(
                                'Aucun sticker dans cette catégorie.',
                                style: StikioTypography.caption(context),
                              ),
                            )
                          : _buildGrid(filtered),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: StickerButton(
                          height: 56,
                          expanded: true,
                          loading: _publishing,
                          variant: StickerButtonVariant.primary,
                          icon: !canPublish
                              ? Icons.add_rounded
                              : inWhatsApp
                                  ? Icons.open_in_new_rounded
                                  : Icons.send_rounded,
                          label: publishLabel,
                          onPressed: _publishing
                              ? null
                              : !canPublish
                                  ? (pack.isFull ? null : _showCreateSheet)
                                  : inWhatsApp
                                      ? _openInWhatsApp
                                      : _publish,
                        ),
                      ),
                      const SizedBox(width: 10),
                      StickerCircleButton(
                        size: 52,
                        icon: Icons.auto_awesome_rounded,
                        tooltip: 'Pack express (plusieurs photos)',
                        backgroundColor: StikioColors.lavande,
                        iconColor: StikioColors.violet,
                        onPressed: pack.isFull ? null : _batchCreate,
                      ),
                      const SizedBox(width: 10),
                      StickerCircleButton(
                        size: 56,
                        icon: Icons.add_rounded,
                        tooltip: 'Nouveau sticker',
                        backgroundColor: StikioColors.soleil,
                        iconColor: StikioColors.encre,
                        reliefColor: StikioColors.soleilDark,
                        onPressed: pack.isFull ? null : _showCreateSheet,
                      ),
                    ],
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

/// Case « + » en tête de grille.
class _AddStickerTile extends StatelessWidget {
  const _AddStickerTile({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: StikioColors.lavande,
      borderRadius: BorderRadius.circular(StikioRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(StikioRadius.lg),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.add_rounded, size: 40, color: StikioColors.violet),
            Text(
              'Nouveau',
              style: StikioTypography.caption(context, color: StikioColors.violet)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.icon, required this.text, this.action, this.onAction});
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: StikioColors.lavande,
        borderRadius: BorderRadius.circular(StikioRadius.lg),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: StikioColors.violet),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: StikioTypography.caption(context, color: StikioColors.encre)),
          ),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

/// Tuile de sticker réutilisable (grille d'un pack).
class StickerTile extends StatelessWidget {
  const StickerTile({
    super.key,
    required this.file,
    required this.animated,
    required this.hasAudio,
    required this.isPlaying,
    this.isTray = false,
    this.onTap,
    this.onLongPress,
    this.onSoundTap,
  });

  final File file;
  final bool animated;
  final bool hasAudio;
  final bool isPlaying;
  final bool isTray;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSoundTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: StikioColors.lavande,
        borderRadius: BorderRadius.circular(StikioRadius.lg),
        border: Border.all(
          color: isPlaying ? StikioColors.violet : Colors.transparent,
          width: 2.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: Image.file(
                  file,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.broken_image_outlined,
                    color: StikioColors.encreDouce,
                  ),
                ),
              ),
              if (animated)
                Positioned(
                  left: 6,
                  top: 6,
                  child: _Badge(text: 'ANIM', color: StikioColors.soleil),
                ),
              if (isTray)
                const Positioned(
                  right: 6,
                  top: 6,
                  child: Icon(Icons.workspace_premium_rounded, size: 18, color: StikioColors.violet),
                ),
              if (hasAudio)
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: GestureDetector(
                    onTap: onSoundTap,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: isPlaying ? StikioColors.violet : StikioColors.encre,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: SoundWaveIcon(
                        size: 18,
                        color: isPlaying ? StikioColors.soleil : StikioColors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(StikioRadius.sm),
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: StikioColors.encre,
            letterSpacing: 0.6,
          ),
        ),
      );
}

/// Aperçu de l'icône d'un pack (icône générée ou 1er sticker).
class PackTrayThumb extends StatelessWidget {
  const PackTrayThumb({super.key, required this.store, required this.pack});
  final PackStore store;
  final StickerPack pack;

  @override
  Widget build(BuildContext context) {
    final s = pack.traySticker;
    return Container(
      decoration: BoxDecoration(
        color: StikioColors.lavande,
        borderRadius: BorderRadius.circular(StikioRadius.md),
      ),
      padding: const EdgeInsets.all(4),
      child: s == null
          ? const Center(child: StikioMark(size: 24))
          : Image.file(
              store.fileOf(pack, s),
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
    );
  }
}

/// Options du « Pack express » avant de choisir les photos.
Future<BatchOptions?> showBatchOptionsSheet(BuildContext context, {required int remaining}) {
  var ai = true;
  var outline = true;
  var shadow = true;
  return showModalBottomSheet<BatchOptions>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded, color: StikioColors.violet),
                  const SizedBox(width: 8),
                  Text('Pack express', style: StikioTypography.subtitle(ctx)),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Choisis jusqu’à $remaining photos : chacune devient un sticker prêt pour WhatsApp.',
                style: StikioTypography.caption(ctx),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: ai,
                activeThumbColor: StikioColors.violet,
                title: const Text('Détourage IA automatique'),
                subtitle: const Text('Garde la personne, l’animal ou l’objet principal'),
                onChanged: (v) => setSheet(() => ai = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: outline,
                activeThumbColor: StikioColors.violet,
                title: const Text('Contour blanc autocollant'),
                onChanged: (v) => setSheet(() => outline = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: shadow,
                activeThumbColor: StikioColors.violet,
                title: const Text('Ombre douce'),
                onChanged: (v) => setSheet(() => shadow = v),
              ),
              const SizedBox(height: 8),
              StickerButton(
                label: 'Choisir les photos',
                icon: Icons.photo_library_outlined,
                expanded: true,
                onPressed: () => Navigator.pop(
                  ctx,
                  BatchOptions(aiCutout: ai, outline: outline, shadow: shadow),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Lance le Pack express avec une boîte de progression bloquante.
Future<BatchResult?> runBatchWithProgress(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
  required List<XFile> files,
  required BatchOptions options,
}) async {
  final progress = ValueNotifier<int>(0);
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: ValueListenableBuilder<int>(
          valueListenable: progress,
          builder: (_, done, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const StikioMark(size: 48),
              const SizedBox(height: 16),
              Text('Création des stickers…', style: StikioTypography.bodyBold(ctx)),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: files.isEmpty ? null : done / files.length,
                color: StikioColors.violet,
                backgroundColor: StikioColors.lavande,
              ),
              const SizedBox(height: 8),
              Text('$done / ${files.length}', style: StikioTypography.caption(ctx)),
            ],
          ),
        ),
      ),
    ),
  ));
  try {
    return await BatchCreator.createFromImages(
      store: store,
      pack: pack,
      sources: [for (final f in files) f.readAsBytes],
      options: options,
      onProgress: (d, _) => progress.value = d,
    );
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    progress.dispose();
  }
}
