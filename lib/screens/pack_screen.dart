import '../l10n/locale_controller.dart';

import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../onboarding/onboarding.dart';
import '../onboarding/showcase_plan.dart';
import '../onboarding/stikio_showcase.dart';
import '../models/sticker_models.dart';
import '../services/batch_creator.dart';
import '../services/pack_store.dart';
import '../services/pack_validator.dart';
import '../services/ios_whatsapp.dart';
import '../services/sound_library.dart';
import '../services/whatsapp_service.dart';
import '../theme/stikio_theme.dart';
import '../widgets/create_flow.dart';
import '../widgets/emoji_picker_sheet.dart';
import '../widgets/sound_sticker_flow.dart';
import '../widgets/stikio_widgets.dart';
import '../widgets/tool_ui.dart';
import '../widgets/whatsapp_flow.dart';
import 'editor_screen.dart';

enum _PackMenu { rename, reorder, addOther, share, check, delete }

/// Actions de la fiche d'un sticker, de la plus utile à la moins utile.
enum _StickerAction {
  send,
  soundVersion,
  addSound,
  edit,
  share,
  emojis,
  editSound,
  tray,
  duplicate,
  move,
  copy,
  delete,
}

class PackScreen extends StatefulWidget {
  const PackScreen({
    super.key,
    required this.store,
    required this.sounds,
    required this.pack,
    this.justSavedId,
    this.syncOnOpen = false,
  });
  final PackStore store;
  final SoundLibrary sounds;
  final StickerPack pack;

  /// Sticker qui vient d'être enregistré (depuis l'accueil) : le pack est
  /// synchronisé avec WhatsApp, puis la version sonore est proposée s'il a un son.
  final String? justSavedId;

  /// Des stickers viennent d'être ajoutés (« Plusieurs ») : synchroniser.
  final bool syncOnOpen;

  @override
  State<PackScreen> createState() => _PackScreenState();
}

class _PackScreenState extends State<PackScreen> with WidgetsBindingObserver {
  final AudioPlayer _player = AudioPlayer();
  final ImagePicker _picker = ImagePicker();
  String? _playingId;
  bool _publishing = false;
  bool _reorderMode = false;
  PackWhatsAppStatus _status = PackWhatsAppStatus.empty;
  Map<WhatsAppTarget, WhatsAppSoundInfo> _soundInfo = const {};

  PackStore get store => widget.store;
  StickerPack get pack => widget.pack;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    store.markUsed(pack);
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingId = null);
    });
    _refreshStatus();
    final savedId = widget.justSavedId;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (savedId != null || widget.syncOnOpen) {
        await _afterSave(savedId, quiet: widget.syncOnOpen);
      }
      _startGuide();
    });
  }

  /// Première ouverture d'un pack (souvent juste après le premier sticker) :
  /// encore des stickers, puis Ajouter à WhatsApp. Pas par-dessus une fenêtre.
  void _startGuide() {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    Onboarding.start(Guide.pack, ShowcasePlan.pack());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _player.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Retour du Play Store : WhatsApp a peut-être été mis à jour.
    if (state == AppLifecycleState.resumed) _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    final s = await WhatsAppService.packStatus(pack.identifier);
    final sounds = await WhatsAppService.soundInfo();
    if (mounted) {
      setState(() {
        _status = s;
        _soundInfo = sounds;
      });
    }
  }

  /// Le WhatsApp qui coupera le son de ce pack (celui où il est, sinon celui
  /// choisi d'habitude), ou null si le son passe.
  WhatsAppSoundInfo? get _mutingApp {
    final added = _status.addedIn.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();
    final preferred = store.preferredWhatsApp;
    final targets = added.isNotEmpty
        ? added
        : (preferred != null && _soundInfo.containsKey(preferred)
              ? [preferred]
              : _soundInfo.keys.toList());
    for (final t in targets) {
      final i = _soundInfo[t];
      if (i != null && !i.playsPackSounds) return i;
    }
    return null;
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

  Future<void> _stopSound() async {
    if (_playingId == null) return;
    await _player.stop();
    if (mounted) setState(() => _playingId = null);
  }

  // ---------------------------------------------------------------------------
  // Créer, modifier
  // ---------------------------------------------------------------------------

  /// Case « Créer » de la grille : même feuille que sur l'accueil.
  Future<void> _create() async {
    if (pack.isFull) {
      _snack(tr.packFullMax(StickerPack.maxStickers));
      return;
    }
    await _stopSound();
    if (!mounted) return;
    final source = await showCreateSheet(context);
    if (source == null || !mounted) return;
    if (source == CreateSource.express) {
      await _batchCreate();
      return;
    }
    final savedId = await createSticker(
      context,
      store: store,
      sounds: widget.sounds,
      pack: pack,
      source: source,
    );
    if (savedId == null || !mounted) return;
    await _afterSave(savedId);
  }

  Future<void> _edit(StickerItem s, {EditorTool? tool}) async {
    await _stopSound();
    if (!mounted) return;
    final audioBefore = s.audio;
    final savedId = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => EditorScreen(
          store: store,
          sounds: widget.sounds,
          pack: pack,
          editingSticker: s,
          startTool: tool,
        ),
      ),
    );
    if (savedId == null || !mounted) return;
    final i = pack.stickers.indexWhere((x) => x.id == savedId);
    final audioAfter = i == -1 ? null : pack.stickers[i].audio;
    // La version sonore n'est reproposée que si le son a changé.
    await _afterSave(
      audioAfter != null && audioAfter != audioBefore ? savedId : null,
    );
  }

  /// Après un enregistrement : le pack part dans WhatsApp, puis la version
  /// sonore est proposée si [savedId] a un son.
  Future<void> _afterSave(String? savedId, {bool quiet = false}) async {
    await syncPackAfterSave(
      context,
      store: store,
      pack: pack,
      snack: _snack,
      onDone: _refreshStatus,
      quietIfSynced: quiet,
    );
    if (!mounted || savedId == null) return;
    await offerSoundSticker(
      context,
      store: store,
      pack: pack,
      stickerId: savedId,
      snack: _snack,
    );
  }

  Future<void> _batchCreate() async {
    final remaining = StickerPack.maxStickers - pack.stickers.length;
    if (remaining <= 0) {
      _snack(tr.packFull);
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
    final result = await runBatchWithProgress(
      context,
      store: store,
      pack: pack,
      files: files.take(remaining).toList(),
      options: opts,
    );
    if (result == null) return;
    final n = result.created;
    final parts = <String>[tr.batchAdded(n)];
    if (opts.aiCutout && result.aiCut < n) {
      parts.add(tr.batchNoCutout(n - result.aiCut));
    }
    if (result.skippedFull > 0) parts.add(tr.batchExtra(result.skippedFull));
    if (result.failed > 0) parts.add(tr.batchFailed(result.failed));
    _snack(parts.join(' · '), isSuccess: n > 0);
    if (n > 0 && mounted) await _afterSave(null, quiet: true);
  }

  // ---------------------------------------------------------------------------
  // WhatsApp
  // ---------------------------------------------------------------------------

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

  Future<void> _openInWhatsApp() =>
      openPackInWhatsApp(context, store: store, status: _status, snack: _snack);

  /// Bandeau « Version sonore » : choisit le sticker à transformer.
  Future<void> _pickSoundSticker() async {
    final withSound = pack.stickers
        .where((s) => store.audioOf(pack, s) != null)
        .toList();
    if (withSound.isEmpty) return;
    var chosen = withSound.length == 1 ? withSound.first : null;
    chosen ??= await showModalBottomSheet<StickerItem>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  ctx.l.whichSticker,
                  style: StikioTypography.subtitle(ctx),
                ),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: GridView.count(
                  shrinkWrap: true,
                  crossAxisCount: 4,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  children: [
                    for (final s in withSound)
                      InkWell(
                        borderRadius: BorderRadius.circular(StikioRadius.lg),
                        onTap: () => Navigator.pop(ctx, s),
                        child: Ink(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: StikioColors.lavande,
                            borderRadius: BorderRadius.circular(
                              StikioRadius.lg,
                            ),
                          ),
                          child: Image.file(
                            store.fileOf(pack, s),
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    await showSoundStickerSheet(
      context,
      store: store,
      pack: pack,
      sticker: chosen,
      snack: _snack,
    );
  }

  // ---------------------------------------------------------------------------
  // Pack
  // ---------------------------------------------------------------------------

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
        title: Text(ctx.l.renamePack, style: StikioTypography.title(ctx)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              maxLength: 50,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: ctx.l.name),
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
            label: ctx.l.save,
            height: 44,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (ok == true &&
        name.text.trim().isNotEmpty &&
        publisher.text.trim().isNotEmpty) {
      await store.updatePackInfo(pack, name.text, publisher.text);
    }
  }

  Future<void> _deletePack() async {
    final n = pack.stickers.length;
    final ok = await _confirm(
      title: tr.deletePackNamed(pack.name),
      text: n == 0
          ? null
          : (_status.addedSomewhere
                ? tr.deletePackDetailWa(n)
                : '${tr.deletePackDetail(n)}.'),
    );
    if (!ok) return;
    await _player.stop();
    await store.deletePack(pack);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _sharePackFiles() async {
    final files = [
      for (final s in pack.stickers)
        if (store.fileOf(pack, s).existsSync())
          XFile(store.fileOf(pack, s).path),
    ];
    if (files.isEmpty) return;
    await SharePlus.instance.share(ShareParams(files: files, text: pack.name));
  }

  Future<bool> _confirm({
    required String title,
    String? text,
    String? action,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: StikioTypography.subtitle(ctx)),
        content: text == null
            ? null
            : Text(text, style: StikioTypography.body(ctx)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              action ?? ctx.l.delete,
              style: const TextStyle(color: StikioColors.erreur),
            ),
          ),
        ],
      ),
    );
    return ok == true;
  }

  // ---------------------------------------------------------------------------
  // Sticker
  // ---------------------------------------------------------------------------

  Future<void> _togglePlay(StickerItem s) async {
    if (_playingId == s.id) {
      await _stopSound();
      return;
    }
    final f = store.audioOf(pack, s);
    if (f == null) return;
    HapticFeedback.selectionClick();
    await _player.stop();
    if (!mounted) return;
    setState(() => _playingId = s.id);
    try {
      await _player.play(DeviceFileSource(f.path));
    } catch (e) {
      debugPrint('Lecture du son impossible : $e');
      // Écran fermé ou autre son lancé entre-temps : rien à signaler.
      if (!mounted || _playingId != s.id) return;
      setState(() => _playingId = null);
      _snack(tr.soundUnreadable, isError: true);
    }
  }

  Future<void> _showActions(StickerItem s) async {
    HapticFeedback.mediumImpact();
    final hasAudio = store.audioOf(pack, s) != null;
    // On entend le sticker sonore dès l'ouverture de sa fiche.
    if (hasAudio && _playingId != s.id) unawaited(_togglePlay(s));
    final action = await showModalBottomSheet<_StickerAction>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _StickerSheet(
        file: store.fileOf(pack, s),
        label: s.label.isNotEmpty
            ? s.label
            : (s.isTrulyAnimated ? tr.stickerAnimated : tr.sticker),
        emojis: s.emojis,
        hasAudio: hasAudio,
        isTray: pack.traySticker?.id == s.id,
        canDuplicate: !pack.isFull,
      ),
    );
    await _stopSound();
    if (action == null || !mounted) return;
    switch (action) {
      case _StickerAction.send:
        await useStickerInWhatsApp(
          context,
          store: store,
          pack: pack,
          sticker: s,
          snack: _snack,
          onDone: _refreshStatus,
        );
      case _StickerAction.soundVersion:
        await showSoundStickerSheet(
          context,
          store: store,
          pack: pack,
          sticker: s,
          snack: _snack,
        );
      case _StickerAction.addSound:
      case _StickerAction.editSound:
        await _edit(s, tool: EditorTool.sound);
      case _StickerAction.edit:
        await _edit(s);
      case _StickerAction.share:
        await SharePlus.instance.share(
          ShareParams(files: [XFile(store.fileOf(pack, s).path)]),
        );
      case _StickerAction.emojis:
        final next = await showEmojiPicker(context, initial: s.emojis);
        if (next != null) await store.setEmojis(pack, s, next);
      case _StickerAction.tray:
        await store.setTraySticker(pack, s);
        _snack(tr.trayUpdated, isSuccess: true);
      case _StickerAction.duplicate:
        await store.duplicateSticker(pack, s);
        _snack(tr.duplicated, isSuccess: true);
      case _StickerAction.move:
        await _transfer(s, move: true);
      case _StickerAction.copy:
        await _transfer(s, move: false);
      case _StickerAction.delete:
        if (!await _confirm(title: tr.deleteThisSticker)) return;
        await store.removeSticker(pack, s);
        _snack(tr.stickerDeleted);
    }
  }

  Future<void> _transfer(StickerItem s, {required bool move}) async {
    final target = await _pickOtherPack(title: move ? tr.moveTo : tr.copyTo);
    if (target == null) return;
    final ok = move
        ? await store.moveSticker(s, from: pack, to: target)
        : await store.copySticker(s, from: pack, to: target);
    _snack(
      ok
          ? (move ? tr.movedTo(target.name) : tr.copiedTo(target.name))
          : tr.packIsFull(target.name),
      isSuccess: ok,
      isError: !ok,
    );
  }

  Future<StickerPack?> _pickOtherPack({required String title}) {
    final others = store.packs
        .where((p) => p.identifier != pack.identifier)
        .toList();
    return showModalBottomSheet<StickerPack>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.6,
          ),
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
                      leading: const Icon(
                        Icons.create_new_folder_outlined,
                        color: StikioColors.violet,
                      ),
                      title: Text(context.l.newPack),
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
                        title: Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          p.isFull
                              ? tr.full
                              : '${p.stickers.length}/${StickerPack.maxStickers}',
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

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.packById(pack.identifier) == null) {
          return const Scaffold(body: SizedBox.shrink());
        }
        final all = pack.stickers;
        final hasSound = all.any((s) => store.audioOf(pack, s) != null);
        final muting = hasSound ? _mutingApp : null;
        return Scaffold(
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(),
                if (_reorderMode)
                  _Banner(
                    text: context.l.reorderHint,
                    action: 'OK',
                    onAction: () => setState(() => _reorderMode = false),
                  )
                else if (muting != null && muting.blocked)
                  _Banner(
                    text: context.l.soundRefusedBy(muting.target.label),
                    action: context.l.soundVersion,
                    onAction: _pickSoundSticker,
                  )
                else if (muting != null)
                  _Banner(
                    text: context.l.soundMutedOld(muting.target.label),
                    action: context.l.update,
                    onAction: () => WhatsAppService.openStore(muting.target),
                  ),
                Expanded(
                  child: all.isEmpty ? _buildEmptyState() : _buildGrid(all),
                ),
                if (all.isNotEmpty && !_reorderMode) _buildGuidedBottomBar(),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader() {
    final n = pack.stickers.length;
    final details =
        (pack.animated ? tr.headerAnimated(n) : tr.stickerCount(n)) +
        (pack.isFull ? tr.headerFullSuffix : '');
    final canAddOther =
        _status.addedSomewhere &&
        !_status.addedEverywhere &&
        pack.isPublishable;

    PopupMenuItem<_PackMenu> item(
      _PackMenu value,
      IconData icon,
      String label, {
      Color? color,
    }) => PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 20, color: color ?? StikioColors.encre),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(color: color)),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
      child: Row(
        children: [
          StickerCircleButton(
            icon: Icons.arrow_back_rounded,
            tooltip: context.l.backTip,
            onPressed: () => Navigator.maybePop(context),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              button: true,
              hint: context.l.rename,
              child: InkWell(
                borderRadius: BorderRadius.circular(StikioRadius.md),
                onTap: _editInfo,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pack.name,
                        style: StikioTypography.title(context)
                            .copyWith(fontSize: 22),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              details,
                              style: StikioTypography.caption(context),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          for (final e in _status.addedIn.entries)
                            if (e.value) ...[
                              const SizedBox(width: 6),
                              _WhatsAppPill(
                                business: e.key == WhatsAppTarget.business,
                              ),
                            ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          PopupMenuButton<_PackMenu>(
            tooltip: context.l.more,
            icon: const Icon(
              Icons.more_vert_rounded,
              color: StikioColors.encre,
            ),
            onSelected: (v) {
              switch (v) {
                case _PackMenu.rename:
                  _editInfo();
                case _PackMenu.reorder:
                  setState(() => _reorderMode = !_reorderMode);
                case _PackMenu.addOther:
                  _publish();
                case _PackMenu.share:
                  _sharePackFiles();
                case _PackMenu.check:
                  _validate();
                case _PackMenu.delete:
                  _deletePack();
              }
            },
            itemBuilder: (_) => [
              item(_PackMenu.rename, Icons.edit_outlined, tr.rename),
              if (n > 1)
                item(
                  _PackMenu.reorder,
                  _reorderMode ? Icons.check_rounded : Icons.swap_vert_rounded,
                  _reorderMode ? tr.finishReorder : tr.reorder,
                ),
              if (canAddOther)
                item(
                  _PackMenu.addOther,
                  Icons.add_circle_outline_rounded,
                  tr.addToApp(_status.missingIn.first.label),
                ),
              if (n > 0)
                item(_PackMenu.share, Icons.ios_share_rounded, tr.shareImages),
              if (n > 0)
                item(
                  _PackMenu.check,
                  Icons.fact_check_outlined,
                  tr.checkForWhatsApp,
                ),
              item(
                _PackMenu.delete,
                Icons.delete_outline_rounded,
                tr.deletePack,
                color: StikioColors.erreur,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const StikioMark(size: 72),
            const SizedBox(height: 16),
            Text(
              context.l.emptyPack,
              style: StikioTypography.subtitle(context),
            ),
            const SizedBox(height: 20),
            StickerButton(
              label: context.l.createSticker,
              icon: Icons.add_rounded,
              onPressed: _create,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGrid(List<StickerItem> items) {
    // Case « Créer » en tête, comme dans le panneau de stickers de WhatsApp.
    final showAdd = !_reorderMode && !pack.isFull;
    final lead = showAdd ? 1 : 0;
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 110,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
      ),
      itemCount: lead + items.length,
      itemBuilder: (context, cell) {
        if (showAdd && cell == 0) {
          return StikioShowcase(
            showcaseKey: ShowcasePlan.packAdd,
            title: ShowcaseCopy.packAdd.title,
            description: ShowcaseCopy.packAdd.body,
            onTargetTap: _create,
            child: _CreateTile(onTap: _create),
          );
        }
        final index = cell - lead;
        final s = items[index];
        final tile = StickerTile(
          file: store.fileOf(pack, s),
          hasAudio: store.audioOf(pack, s) != null,
          isPlaying: _playingId == s.id,
          onTap: _reorderMode ? null : () => _showActions(s),
          onLongPress: _reorderMode ? null : () => _showActions(s),
          onSoundTap: () => _togglePlay(s),
        );
        if (!_reorderMode) return tile;

        return DragTarget<int>(
          onWillAcceptWithDetails: (d) => d.data != index,
          onAcceptWithDetails: (d) {
            HapticFeedback.selectionClick();
            store.reorderStickers(pack, d.data, index);
          },
          builder: (context, candidates, _) => LayoutBuilder(
            builder: (context, box) => LongPressDraggable<int>(
              data: index,
              delay: const Duration(milliseconds: 120),
              feedback: SizedBox(
                width: box.maxWidth,
                height: box.maxHeight,
                child: Material(
                  color: Colors.transparent,
                  child: Transform.scale(scale: 1.08, child: tile),
                ),
              ),
              childWhenDragging: Opacity(opacity: 0.3, child: tile),
              child: AnimatedScale(
                duration: const Duration(milliseconds: 120),
                scale: candidates.isNotEmpty ? 0.9 : 1.0,
                child: tile,
              ),
            ),
          ),
        );
      },
    );
  }

  /// Barre du bas, avec la bulle « Ajouter à WhatsApp » du guide.
  Widget _buildGuidedBottomBar() {
    final inWhatsApp = _status.addedIn.values.any((v) => v);
    return StikioShowcase(
      showcaseKey: ShowcasePlan.packWhatsApp,
      title: inWhatsApp ? 'WhatsApp' : ShowcaseCopy.packWhatsApp.title,
      description: inWhatsApp
          ? context.l.openPackHint
          : ShowcaseCopy.packWhatsApp.body,
      nextLabel: context.l.gotIt,
      targetPadding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
      child: _buildBottomBar(),
    );
  }

  Widget _buildBottomBar() {
    final present = [
      for (final e in _status.addedIn.entries)
        if (e.value) e.key,
    ];
    final inWhatsApp = present.isNotEmpty;
    final missing = _status.missingIn;
    // Deux WhatsApp, le pack dans un seul : l'ouvrir, ou l'ajouter à l'autre.
    if (inWhatsApp && missing.isNotEmpty && pack.isPublishable) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
        child: Row(
          children: [
            StickerButton(
              height: 54,
              variant: StickerButtonVariant.secondary,
              icon: Icons.open_in_new_rounded,
              label: context.l.open,
              onPressed: _publishing ? null : _openInWhatsApp,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StickerButton(
                expanded: true,
                height: 54,
                loading: _publishing,
                icon: Icons.add_circle_outline_rounded,
                label: context.l.addToApp(missing.first.shortLabel),
                onPressed: _publishing ? null : _publish,
              ),
            ),
          ],
        ),
      );
    }
    // Un seul WhatsApp contient le pack : on le nomme (ex. « WhatsApp Business »).
    final openLabel = present.length == 1 ? present.first.label : 'WhatsApp';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: StickerButton(
        expanded: true,
        height: 54,
        loading: _publishing,
        variant: inWhatsApp
            ? StickerButtonVariant.secondary
            : StickerButtonVariant.primary,
        icon: inWhatsApp
            ? Icons.open_in_new_rounded
            : Icons.add_circle_outline_rounded,
        label: inWhatsApp
            ? context.l.openApp(openLabel)
            : context.l.addToWhatsApp,
        onPressed: _publishing
            ? null
            : (inWhatsApp ? _openInWhatsApp : _publish),
      ),
    );
  }
}

/// Fiche d'un sticker : aperçu, quatre actions principales, puis le reste.
class _StickerSheet extends StatelessWidget {
  const _StickerSheet({
    required this.file,
    required this.label,
    required this.emojis,
    required this.hasAudio,
    required this.isTray,
    required this.canDuplicate,
  });

  final File file;
  final String label;
  final List<String> emojis;
  final bool hasAudio;
  final bool isTray;
  final bool canDuplicate;

  @override
  Widget build(BuildContext context) {
    void pick(_StickerAction a) => Navigator.pop(context, a);

    Widget row(
      IconData icon,
      String text,
      _StickerAction a, {
      Color color = StikioColors.encre,
    }) => ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(StikioRadius.md),
      ),
      leading: Icon(icon, size: 22, color: color),
      title: Text(text, style: StikioTypography.body(context, color: color)),
      onTap: () => pick(a),
    );

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
              Row(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: StikioColors.lavande,
                      borderRadius: BorderRadius.circular(StikioRadius.lg),
                    ),
                    child: Image.file(
                      file,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: StikioTypography.subtitle(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Semantics(
                          button: true,
                          label: context.l.emojisLabel(emojis.join(' ')),
                          hint: context.l.edit,
                          onTap: () => pick(_StickerAction.emojis),
                          excludeSemantics: true,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                              StikioRadius.sm,
                            ),
                            onTap: () => pick(_StickerAction.emojis),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      emojis.join(' '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 20),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                    color: StikioColors.violet,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  ToolTile(
                    label: context.l.send,
                    icon: Icons.send_rounded,
                    tone: ToolTone.accent,
                    onTap: () => pick(_StickerAction.send),
                  ),
                  // iPhone : le son part dans le pack, le bouton sert à le régler.
                  if (hasAudio && !IosWhatsApp.supported)
                    ToolTile(
                      label: context.l.soundShort,
                      icon: Icons.volume_up_rounded,
                      onTap: () => pick(_StickerAction.soundVersion),
                    )
                  else
                    ToolTile(
                      label: context.l.soundWord,
                      icon: Icons.graphic_eq_rounded,
                      onTap: () => pick(
                        hasAudio
                            ? _StickerAction.editSound
                            : _StickerAction.addSound,
                      ),
                    ),
                  ToolTile(
                    label: context.l.edit,
                    icon: Icons.edit_outlined,
                    onTap: () => pick(_StickerAction.edit),
                  ),
                  ToolTile(
                    label: context.l.share,
                    icon: Icons.ios_share_rounded,
                    onTap: () => pick(_StickerAction.share),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: StikioColors.lavande),
              const SizedBox(height: 6),
              if (hasAudio)
                row(
                  Icons.tune_rounded,
                  context.l.editSound,
                  _StickerAction.editSound,
                ),
              if (!isTray)
                row(
                  Icons.workspace_premium_outlined,
                  context.l.packIcon,
                  _StickerAction.tray,
                ),
              if (canDuplicate)
                row(
                  Icons.copy_outlined,
                  context.l.duplicate,
                  _StickerAction.duplicate,
                ),
              row(
                Icons.drive_file_move_outline,
                context.l.moveTo,
                _StickerAction.move,
              ),
              row(
                Icons.library_add_outlined,
                context.l.copyTo,
                _StickerAction.copy,
              ),
              row(
                Icons.delete_outline_rounded,
                context.l.delete,
                _StickerAction.delete,
                color: StikioColors.erreur,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Case « Créer » en tête de grille.
class _CreateTile extends StatelessWidget {
  const _CreateTile({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    void tap() {
      HapticFeedback.selectionClick();
      onTap();
    }

    return Semantics(
      button: true,
      label: context.l.createSticker,
      onTap: tap,
      excludeSemantics: true,
      child: Material(
        color: StikioColors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StikioRadius.lg),
          side: BorderSide(
            color: StikioColors.violet.withValues(alpha: 0.35),
            width: 2,
          ),
        ),
        child: InkWell(
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(StikioRadius.lg),
          ),
          onTap: tap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.add_rounded,
                size: 34,
                color: StikioColors.violet,
              ),
              Text(
                context.l.create,
                style: StikioTypography.caption(
                  context,
                  color: StikioColors.violet,
                ).copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bandeau d'une ligne avec une action (son coupé, tri en cours).
class _Banner extends StatelessWidget {
  const _Banner({
    required this.text,
    required this.action,
    required this.onAction,
  });
  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.fromLTRB(14, 2, 2, 2),
      decoration: BoxDecoration(
        color: StikioColors.lavande,
        borderRadius: BorderRadius.circular(StikioRadius.md),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: StikioTypography.caption(
                context,
                color: StikioColors.encre,
              ),
            ),
          ),
          TextButton(onPressed: onAction, child: Text(action)),
        ],
      ),
    );
  }
}

/// « WhatsApp » / « Business » (en vert) dans l'en-tête du pack : il y est.
class _WhatsAppPill extends StatelessWidget {
  const _WhatsAppPill({required this.business});
  final bool business;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: StikioColors.succesBg,
        borderRadius: BorderRadius.circular(StikioRadius.pill),
      ),
      child: Text(
        business ? 'Business' : 'WhatsApp',
        style: StikioTypography.caption(
          context,
          color: StikioColors.succes,
        ).copyWith(fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Tuile de sticker (grille d'un pack). Un sticker animé s'anime de lui-même.
class StickerTile extends StatelessWidget {
  const StickerTile({
    super.key,
    required this.file,
    required this.hasAudio,
    required this.isPlaying,
    this.onTap,
    this.onLongPress,
    this.onSoundTap,
  });

  final File file;
  final bool hasAudio;
  final bool isPlaying;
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
                padding: const EdgeInsets.all(6),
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
              if (hasAudio)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Semantics(
                    button: true,
                    label: isPlaying ? context.l.stopSound : context.l.listen,
                    onTap: onSoundTap,
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onSoundTap,
                      // Zone de toucher plus large que la pastille.
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: isPlaying
                                ? StikioColors.violet
                                : StikioColors.encre,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: SoundWaveIcon(
                            size: 15,
                            color: isPlaying
                                ? StikioColors.soleil
                                : StikioColors.white,
                          ),
                        ),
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

/// Options de « Plusieurs photos » avant de les choisir.
Future<BatchOptions?> showBatchOptionsSheet(
  BuildContext context, {
  required int remaining,
}) {
  var ai = true;
  var outline = true;
  var shadow = true;
  return showModalBottomSheet<BatchOptions>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        Widget toggle(
          String label,
          bool value,
          void Function(bool) onChanged,
        ) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: value,
          activeThumbColor: StikioColors.violet,
          title: Text(label, style: StikioTypography.body(ctx)),
          onChanged: (v) => setSheet(() => onChanged(v)),
        );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        ctx.l.severalPhotos,
                        style: StikioTypography.subtitle(ctx),
                      ),
                    ),
                    Text(
                      ctx.l.maxRemaining(remaining),
                      style: StikioTypography.caption(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                toggle(ctx.l.autoCutout, ai, (v) => ai = v),
                toggle(ctx.l.whiteOutline, outline, (v) => outline = v),
                toggle(ctx.l.shadow, shadow, (v) => shadow = v),
                const SizedBox(height: 12),
                StickerButton(
                  label: ctx.l.choosePhotos,
                  icon: Icons.photo_library_rounded,
                  expanded: true,
                  onPressed: () => Navigator.pop(
                    ctx,
                    BatchOptions(
                      aiCutout: ai,
                      outline: outline,
                      shadow: shadow,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Crée les stickers de « Plusieurs photos » avec une boîte de progression.
Future<BatchResult?> runBatchWithProgress(
  BuildContext context, {
  required PackStore store,
  required StickerPack pack,
  required List<XFile> files,
  required BatchOptions options,
}) async {
  final progress = ValueNotifier<int>(0);
  unawaited(
    showDialog<void>(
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
                Text(
                  ctx.l.creatingStickers,
                  style: StikioTypography.bodyBold(ctx),
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: files.isEmpty ? null : done / files.length,
                  color: StikioColors.violet,
                  backgroundColor: StikioColors.lavande,
                ),
                const SizedBox(height: 8),
                Text(
                  '$done / ${files.length}',
                  style: StikioTypography.caption(ctx),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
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
