import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../l10n/app_localizations.dart';
import '../l10n/locale_controller.dart';
import '../models/sticker_models.dart';
import '../services/pack_store.dart';
import '../services/sound_library.dart';
import '../services/wa_stickers.dart';
import '../services/whatsapp_service.dart';
import '../theme/stikio_theme.dart';
import '../widgets/create_flow.dart';
import '../widgets/pack_picker.dart';
import '../widgets/progress_dialog.dart';
import '../widgets/stikio_widgets.dart';
import '../widgets/whatsapp_flow.dart';
import 'editor_screen.dart';

/// Ce que l'utilisateur a fait de ses stickers WhatsApp.
class WaStickersOutcome {
  const WaStickersOutcome({
    required this.pack,
    this.savedId,
    this.added = 1,
    this.failed = 0,
    this.silent = 0,
  });

  /// Pack qui les a reçus (le premier s'il en a fallu plusieurs).
  final StickerPack pack;

  /// Sticker passé par le studio, ou null pour un ajout simple.
  final String? savedId;
  final int added;
  final int failed;

  /// Stickers qui avaient un son dans WhatsApp.
  final int silent;

  String get message => [
    tr.batchAdded(added),
    if (silent > 0) tr.waSoundsLeft(silent),
    if (failed > 0) tr.batchFailed(failed),
  ].join(' · ');
}

enum _Phase { loading, noApp, unlinked, ready }

/// Onglets de la page.
enum _View { recent, packs, created }

/// Les stickers déjà dans WhatsApp : la première fois, l'utilisateur ouvre le
/// dossier de WhatsApp à Stikio ; ensuite ils s'affichent tout de suite.
/// Ceux que WhatsApp propose lui-même ne sont pas montrés.
///
/// Récents : par date. Packs : regroupés par pack d'origine. Créés : faits avec
/// WhatsApp. Au-delà de [perPage] stickers, l'onglet est coupé en pages.
///
/// Un sticker choisi : Son, Modifier ou Ajouter. Plusieurs : Ajouter.
/// [pack] : ils vont dans ce pack ; sinon l'utilisateur choisit. [sound] : un
/// son attend son sticker, le toucher suffit.
class WaStickersScreen extends StatefulWidget {
  const WaStickersScreen({
    super.key,
    required this.store,
    required this.sounds,
    this.pack,
    this.sound,
  });

  final PackStore store;
  final SoundLibrary sounds;
  final StickerPack? pack;
  final PickedSound? sound;

  static const int perPage = 60;

  @override
  State<WaStickersScreen> createState() => _WaStickersScreenState();
}

class _WaStickersScreenState extends State<WaStickersScreen>
    with WidgetsBindingObserver {
  final ScrollController _scroll = ScrollController();
  _Phase _phase = _Phase.loading;
  List<WhatsAppTarget> _apps = const [];
  Map<WhatsAppTarget, Uint8List> _logos = const {};
  WhatsAppTarget _app = WhatsAppTarget.consumer;
  WaThumbLoader _thumbs = WaThumbLoader(WhatsAppTarget.consumer);
  List<WaSticker> _items = const [];
  WaKinds _kinds = const WaKinds();

  _View _view = _View.recent;
  int _page = 0;

  /// Tous sauf ceux de WhatsApp, puis les mêmes par onglet.
  List<WaSticker> _own = const [];
  List<WaSticker> _created = const [];
  List<WaPackGroup> _packs = const [];

  /// Les packs de chaque page : un pack n'est jamais coupé en deux.
  List<List<WaPackGroup>> _packPages = const [];

  /// Dans l'ordre des touches : c'est aussi l'ordre dans le pack.
  final List<WaSticker> _selected = [];
  bool _refreshing = false;

  /// Un sticker s'ouvre ou s'ajoute : on n'en lance pas un autre.
  bool _busy = false;

  /// Lecture en cours : une réponse arrivée après un changement d'appli est ignorée.
  int _reading = 0;

  PackStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  /// Retour de WhatsApp : les stickers reçus entre-temps apparaissent.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _phase == _Phase.ready &&
        !_busy) {
      _read();
    }
  }

  void _snack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: isError ? StikioColors.erreur : StikioColors.encre,
          content: Text(message),
        ),
      );
  }

  void _sort() {
    _own = [
      for (final s in _items)
        if (!_kinds.official.contains(s.name)) s,
    ];
    _created = [
      for (final s in _own)
        if (_kinds.created.contains(s.name)) s,
    ];
    _packs = WaPackGroup.of(_own, _kinds);
    _packPages = [];
    var room = 0;
    for (final g in _packs) {
      if (_packPages.isEmpty || g.stickers.length > room) {
        _packPages.add([]);
        room = WaStickersScreen.perPage;
      }
      _packPages.last.add(g);
      room -= g.stickers.length;
    }
    if (!_views.contains(_view)) {
      _view = _View.recent;
      _page = 0;
    }
    if (_page >= _pageCount) _page = _pageCount - 1;
  }

  /// Stickers de l'onglet ouvert (hors Packs).
  List<WaSticker> get _flat => _view == _View.created ? _created : _own;

  int get _pageCount {
    final n = _view == _View.packs
        ? _packPages.length
        : (_flat.length / WaStickersScreen.perPage).ceil();
    return n < 1 ? 1 : n;
  }

  void _goTo(int page) {
    if (page == _page || page < 0 || page >= _pageCount) return;
    HapticFeedback.selectionClick();
    setState(() => _page = page);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Un onglet vide n'est pas montré.
  List<_View> get _views => [
    _View.recent,
    if (_packs.isNotEmpty) _View.packs,
    if (_created.isNotEmpty) _View.created,
  ];

  // ---------------------------------------------------------------------------
  // Lecture
  // ---------------------------------------------------------------------------

  Future<void> _start() async {
    final apps = await WhatsAppService.installedApps();
    if (!mounted) return;
    if (apps.isEmpty) {
      setState(() => _phase = _Phase.noApp);
      return;
    }
    // Celui déjà ouvert à Stikio d'abord, sinon celui choisi d'habitude.
    final linked = <WhatsAppTarget>[];
    for (final a in apps) {
      if (await _isLinked(a)) linked.add(a);
    }
    if (!mounted) return;
    final preferred = store.preferredWhatsApp;
    final candidates = linked.isEmpty ? apps : linked;
    _apps = apps;
    unawaited(
      _open(candidates.contains(preferred) ? preferred! : candidates.first),
    );
    if (apps.length > 1) {
      final px = (22 * MediaQuery.devicePixelRatioOf(context)).round();
      final logos = await WhatsAppService.appIcons(apps, size: px);
      if (mounted) setState(() => _logos = logos);
    }
  }

  Future<bool> _isLinked(WhatsAppTarget app) async {
    try {
      return await WaStickers.isLinked(app);
    } catch (_) {
      return false;
    }
  }

  /// Affiche les stickers de [app].
  Future<void> _open(WhatsAppTarget app) async {
    setState(() {
      _app = app;
      _thumbs = WaThumbLoader(app);
      _items = const [];
      _kinds = const WaKinds();
      _view = _View.recent;
      _page = 0;
      _sort();
      _selected.clear();
      _phase = _Phase.loading;
    });
    final linked = await _isLinked(app);
    if (!mounted || _app != app) return;
    if (!linked) {
      setState(() => _phase = _Phase.unlinked);
      return;
    }
    await _read();
  }

  Future<void> _read() async {
    final app = _app;
    final turn = ++_reading;
    bool stale() => !mounted || turn != _reading || app != _app;
    setState(() => _refreshing = true);
    try {
      final items = await WaStickers.list(app);
      if (stale()) return;
      final ids = {for (final s in items) s.id};
      setState(() {
        _items = items;
        _sort();
        _selected.removeWhere((s) => !ids.contains(s.id));
        _phase = _Phase.ready;
      });
      // La grille n'attend pas ce tri, plus long la première fois : les plus
      // récents d'abord, puis tous.
      try {
        for (final newest in const [300, null]) {
          final kinds = await WaStickers.kinds(app, newest: newest);
          if (stale()) return;
          setState(() {
            _kinds = kinds;
            _sort();
            _selected.removeWhere((s) => kinds.official.contains(s.name));
          });
          if (items.length <= 300) break;
        }
      } on PlatformException catch (e) {
        debugPrint('Tri des stickers WhatsApp impossible : $e');
      }
    } on WaAccessLost {
      if (!stale()) _askAgain();
    } catch (e) {
      if (stale()) return;
      setState(() => _phase = _Phase.ready);
      _snack(tr.waSyncFailed('$e'), isError: true);
    } finally {
      if (mounted && turn == _reading) setState(() => _refreshing = false);
    }
  }

  /// L'accès au dossier a été retiré : retour à « Synchroniser ».
  void _askAgain() => setState(() {
    _items = const [];
    _sort();
    _selected.clear();
    _phase = _Phase.unlinked;
  });

  /// Explique l'accord avant l'écran d'Android, que Stikio ne peut ni remplacer
  /// ni accepter à la place de l'utilisateur.
  Future<void> _askConsent() async {
    if (_busy) return;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        void allow() => Navigator.pop(ctx, true);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  ctx.l.waSyncWhy,
                  textAlign: TextAlign.center,
                  style: StikioTypography.subtitle(ctx),
                ),
                const SizedBox(height: 28),
                Center(child: _ConsentPicture(onTap: allow)),
                const SizedBox(height: 18),
                Text(
                  ctx.l.waSyncHow,
                  textAlign: TextAlign.center,
                  style: StikioTypography.body(ctx),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 18,
                      color: StikioColors.succes,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        ctx.l.waSyncPrivacy,
                        style: StikioTypography.caption(ctx)
                            .copyWith(color: StikioColors.encreDouce),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                StickerButton(
                  expanded: true,
                  label: ctx.l.waSyncAllow,
                  icon: Icons.folder_open_rounded,
                  onPressed: allow,
                ),
              ],
            ),
          ),
        );
      },
    );
    if (ok == true && mounted) await _link();
  }

  Future<void> _link() async {
    if (_busy) return;
    _busy = true;
    try {
      final r = await WaStickers.link(_app);
      if (!mounted) return;
      switch (r) {
        case WaLinkResult.ok:
          await _open(_app);
        case WaLinkResult.empty:
          _snack(tr.waSyncWrongFolder, isError: true);
        case WaLinkResult.unavailable:
          _snack(tr.waSyncUnavailable, isError: true);
        case WaLinkResult.cancelled:
          // Souvent sorti du bon dossier avec « retour » : plus haut, Android
          // répond « Impossible d'utiliser ce dossier ».
          _snack(tr.waSyncCancelled);
      }
    } catch (e) {
      _snack(tr.waSyncFailed('$e'), isError: true);
    } finally {
      _busy = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Choix
  // ---------------------------------------------------------------------------

  void _tap(WaSticker s) {
    if (_busy) return;
    HapticFeedback.selectionClick();
    if (widget.sound != null) {
      _studio(s, tool: EditorTool.sound);
      return;
    }
    final i = _selected.indexWhere((x) => x.id == s.id);
    final pack = widget.pack;
    if (i == -1 &&
        pack != null &&
        pack.stickers.length + _selected.length >= StickerPack.maxStickers) {
      _snack(tr.packFullMax(StickerPack.maxStickers));
      return;
    }
    setState(() => i == -1 ? _selected.add(s) : _selected.removeAt(i));
  }

  /// « Tout » d'un pack : le choisit en entier, ou l'enlève s'il l'est déjà.
  void _tapAll(WaPackGroup g) {
    if (_busy) return;
    HapticFeedback.selectionClick();
    final chosen = {for (final s in _selected) s.id};
    final missing = [
      for (final s in g.stickers)
        if (!chosen.contains(s.id)) s,
    ];
    final pack = widget.pack;
    final room = pack == null
        ? missing.length
        : StickerPack.maxStickers - pack.stickers.length - _selected.length;
    if (missing.length > room) {
      _snack(tr.packFullMax(StickerPack.maxStickers));
    }
    setState(() {
      if (missing.isEmpty) {
        final ids = {for (final s in g.stickers) s.id};
        _selected.removeWhere((s) => ids.contains(s.id));
      } else {
        _selected.addAll(missing.take(room));
      }
    });
  }

  /// Nom du nouveau pack : celui d'origine si tout vient du même.
  String _newPackName(List<WaSticker> chosen) {
    final names = {for (final s in chosen) _kinds.packs[s.name]?.toLowerCase()};
    final from = names.length == 1 ? _kinds.packs[chosen.first.name] : null;
    final known = _packs.any((g) => g.name.toLowerCase() == names.first);
    return WaStickerImport.nextPackName(
      store,
      from == null || !known ? null : from.characters.take(50).string.trim(),
    );
  }

  /// Ouvre [s] dans le studio. Il n'entre dans le pack que s'il est enregistré.
  Future<void> _studio(WaSticker s, {EditorTool? tool}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final ready = await WaStickerImport.prepare(
        await WaStickers.read(_app, s),
      );
      final before = store.packs.length;
      final target = widget.pack ?? await store.packForNewSticker();
      final created = store.packs.length > before;
      final savedId = mounted
          ? await openExistingSticker(
              context,
              store: store,
              sounds: widget.sounds,
              pack: target,
              sticker: ready,
              origin: s.name,
              sound: widget.sound,
              startTool: tool,
            )
          : null;
      if (savedId == null) {
        if (created && target.stickers.isEmpty) await store.deletePack(target);
        return;
      }
      if (mounted) {
        Navigator.pop(
          context,
          WaStickersOutcome(pack: target, savedId: savedId),
        );
      }
    } on WaAccessLost {
      if (mounted) _askAgain();
    } catch (e) {
      debugPrint('Sticker WhatsApp illisible : $e');
      _snack(tr.stickerUnreadable, isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    if (_busy || _selected.isEmpty) return;
    final chosen = List<WaSticker>.from(_selected);
    setState(() => _busy = true);
    try {
      final before = store.packs.length;
      final newName = _newPackName(chosen);
      var target = widget.pack;
      if (target == null && store.packs.isNotEmpty) {
        target = await showPackPicker(
          context,
          store: store,
          title: tr.waAddTo,
          newPackName: newName,
        );
        if (target == null) return;
      }
      target ??= await store.createPack(name: newName);
      if (!mounted) return;
      final created = store.packs.length > before;

      final fixed = target.stickers.where((s) => !s.isTrulyAnimated).length;
      if (fixed > 0 &&
          fixed == target.stickers.length &&
          chosen.any((s) => _thumbs.cached(s)?.animated ?? false) &&
          !await confirmAnimatedPack(
            context,
            staticCount: fixed,
            packName: target.name,
          )) {
        return;
      }
      if (!mounted) return;

      final app = _app;
      final into = target;
      var stop = false;
      final r = await runWithProgress(
        context,
        label: tr.waImporting,
        total: chosen.length,
        onCancel: () => stop = true,
        task: (progress) => WaStickerImport.run(
          store: store,
          pack: into,
          stickers: chosen,
          read: (s) => WaStickers.read(app, s),
          overflow: widget.pack == null,
          onProgress: (done) => progress.value = done,
          cancelled: () => stop,
        ),
      );
      if (r.added == 0) {
        if (created && target.stickers.isEmpty) await store.deletePack(target);
        if (r.failed > 0) _snack(tr.stickerUnreadable, isError: true);
        return;
      }
      if (mounted) {
        Navigator.pop(
          context,
          WaStickersOutcome(
            pack: r.packs.first,
            added: r.added,
            failed: r.failed,
            silent: r.silent,
          ),
        );
      }
    } on WaAccessLost {
      if (mounted) _askAgain();
    } catch (e) {
      _snack(tr.waSyncFailed('$e'), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(),
            if (_apps.length > 1) _buildApps(),
            if (_phase == _Phase.ready && _views.length > 1) _buildViews(),
            Expanded(child: _buildBody()),
            if (_phase == _Phase.ready && _pageCount > 1)
              _Pager(page: _page, count: _pageCount, onPage: _goTo),
            if (_selected.isNotEmpty) _buildActions(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final ready = _phase == _Phase.ready;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
      child: Row(
        children: [
          StickerCircleButton(
            icon: Icons.arrow_back_rounded,
            tooltip: context.l.backTip,
            onPressed: () => Navigator.maybePop(context),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l.waStickersTitle,
                  style: StikioTypography.title(context).copyWith(fontSize: 22),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (ready && _own.isNotEmpty)
                  Text(
                    context.l.stickerCount(_own.length),
                    style: StikioTypography.caption(context),
                  ),
              ],
            ),
          ),
          if (ready)
            _refreshing
                ? const SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      ),
                    ),
                  )
                : IconButton(
                    tooltip: context.l.waSync,
                    icon: const Icon(
                      Icons.sync_rounded,
                      color: StikioColors.encre,
                    ),
                    onPressed: _busy ? null : _read,
                  ),
        ],
      ),
    );
  }

  Widget _buildChips(List<Widget> chips) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
    child: Row(
      children: [
        for (final (i, chip) in chips.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          chip,
        ],
      ],
    ),
  );

  /// WhatsApp et Business installés : l'un ou l'autre.
  Widget _buildApps() => _buildChips([
    for (final a in _apps)
      Semantics(
        button: true,
        selected: a == _app,
        child: StickerChip(
          label: a.shortLabel,
          selected: a == _app,
          leading: _logos[a] == null
              ? Icon(whatsAppIcon(a), size: 20)
              : Image.memory(_logos[a]!, width: 22, height: 22),
          onTap: () {
            if (a != _app && !_busy) _open(a);
          },
        ),
      ),
  ]);

  Widget _buildViews() => _buildChips([
    for (final v in _views)
      Semantics(
        button: true,
        selected: v == _view,
        child: StickerChip(
          label: switch (v) {
            _View.recent => context.l.waTabRecent,
            _View.packs => context.l.waTabPacks,
            _View.created => context.l.waCreated,
          },
          selected: v == _view,
          onTap: () {
            if (v == _view) return;
            setState(() {
              _view = v;
              _page = 0;
            });
            if (_scroll.hasClients) _scroll.jumpTo(0);
          },
        ),
      ),
  ]);

  Widget _buildBody() => switch (_phase) {
    _Phase.loading => const Center(child: CircularProgressIndicator()),
    _Phase.noApp => _Message(text: context.l.ssNoWhatsapp),
    _Phase.unlinked => _Message(
      text: context.l.waSyncIntro,
      action: context.l.waSync,
      onAction: _askConsent,
      other: context.l.waShareOne,
      onOther: _showShareGuide,
    ),
    _Phase.ready when _own.isEmpty => _Message(
      text: context.l.waSyncNone,
      action: context.l.waSync,
      onAction: _askConsent,
    ),
    _Phase.ready => _buildGrid(),
  };

  /// Sans rien synchroniser : partager un sticker depuis WhatsApp.
  void _showShareGuide() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: _ShareGuide(app: _app, title: ctx.l.waShareTitle),
        ),
      ),
    );
  }

  Widget _buildGrid() {
    final here = store.importedOrigins;
    final ranks = {for (final (i, s) in _selected.indexed) s.id: i + 1};
    final from = _page * WaStickersScreen.perPage;
    // Glisser à gauche ou à droite change de page, comme les flèches.
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() > 300) _goTo(_page + (v < 0 ? 1 : -1));
      },
      child: Scrollbar(
        controller: _scroll,
        interactive: true,
        thickness: 8,
        radius: const Radius.circular(4),
        child: CustomScrollView(
          controller: _scroll,
          slivers: [
            if (_view == _View.packs)
              for (final g in _packPages[_page]) ...[
                SliverToBoxAdapter(child: _buildPackHeader(g, ranks)),
                _buildTiles(g.stickers, here, ranks),
              ]
            else
              _buildTiles(
                _flat.skip(from).take(WaStickersScreen.perPage).toList(),
                here,
                ranks,
                from: from,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPackHeader(WaPackGroup g, Map<String, int> ranks) {
    final all = g.stickers.every((s) => ranks.containsKey(s.id));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${g.name} · ${g.stickers.length}',
              style: StikioTypography.bodyBold(context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Un son attend un seul sticker : pas de choix en bloc.
          if (widget.sound == null)
            Semantics(
              button: true,
              selected: all,
              label: '${context.l.waSelectAll}, ${g.name}',
              onTap: () => _tapAll(g),
              excludeSemantics: true,
              child: TextButton.icon(
                onPressed: () => _tapAll(g),
                icon: Icon(
                  all
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 20,
                ),
                label: Text(context.l.waSelectAll),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTiles(
    List<WaSticker> stickers,
    Set<String> here,
    Map<String, int> ranks, {
    int from = 0,
  }) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 100,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
        ),
        itemCount: stickers.length,
        itemBuilder: (_, i) {
          final s = stickers[i];
          return _StickerTile(
            key: ValueKey('${_app.name}/${s.id}'),
            sticker: s,
            loader: _thumbs,
            label: tr.pvSticker(from + i + 1),
            rank: ranks[s.id],
            alreadyHere: here.contains(s.name),
            onTap: () => _tap(s),
          );
        },
      ),
    );
  }

  Widget _buildActions() {
    final busy = _busy;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: StikioColors.white,
        border: Border(top: BorderSide(color: StikioColors.lavande)),
      ),
      child: _selected.length == 1
          ? Row(
              children: [
                _ActionTile(
                  icon: Icons.graphic_eq_rounded,
                  label: context.l.toolSound,
                  primary: true,
                  onTap: busy
                      ? null
                      : () => _studio(_selected.single, tool: EditorTool.sound),
                ),
                const SizedBox(width: 10),
                _ActionTile(
                  icon: Icons.edit_outlined,
                  label: context.l.edit,
                  onTap: busy ? null : () => _studio(_selected.single),
                ),
                const SizedBox(width: 10),
                _ActionTile(
                  icon: Icons.add_rounded,
                  label: context.l.add,
                  onTap: busy ? null : _add,
                ),
              ],
            )
          : Row(
              children: [
                IconButton(
                  tooltip: context.l.waClearSelection,
                  icon: const Icon(
                    Icons.close_rounded,
                    color: StikioColors.encre,
                  ),
                  onPressed: busy ? null : () => setState(_selected.clear),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: StickerButton(
                    expanded: true,
                    icon: Icons.add_rounded,
                    label: context.l.waAddCount(_selected.length),
                    onPressed: busy ? null : _add,
                  ),
                ),
              ],
            ),
    );
  }
}

/// Pages de l'onglet : flèches, première, dernière et voisines de la page
/// ouverte. « … » saute au milieu des pages cachées.
class _Pager extends StatelessWidget {
  const _Pager({required this.page, required this.count, required this.onPage});

  final int page;
  final int count;
  final ValueChanged<int> onPage;

  static const double _arrow = 44;
  static const double _slot = 40;

  /// Pages montrées dans [slots] cases (impair, 5 au moins).
  List<({int page, bool gap})> _slots(int slots) {
    if (count <= slots) {
      return [for (var i = 0; i < count; i++) (page: i, gap: false)];
    }
    final inner = slots - 2;
    final first = (page - inner ~/ 2).clamp(1, count - 1 - inner);
    final last = first + inner - 1;
    return [
      (page: 0, gap: false),
      for (var i = first; i <= last; i++)
        if (i == first && i > 1)
          (page: (i + 1) ~/ 2, gap: true)
        else if (i == last && i < count - 2)
          (page: (i + count - 2) ~/ 2, gap: true)
        else
          (page: i, gap: false),
      (page: count - 1, gap: false),
    ];
  }

  Widget _step(BuildContext context, IconData icon, String tip, int to) =>
      SizedBox(
        width: _arrow,
        height: 48,
        child: IconButton(
          tooltip: tip,
          padding: EdgeInsets.zero,
          icon: Icon(icon, size: 28),
          color: StikioColors.violet,
          disabledColor: StikioColors.textDisabled,
          onPressed: to < 0 || to >= count ? null : () => onPage(to),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: const BoxDecoration(
        color: StikioColors.white,
        border: Border(top: BorderSide(color: StikioColors.lavande)),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          var slots = ((c.maxWidth - 2 * _arrow) / _slot).floor().clamp(5, 9);
          if (slots.isEven) slots--;
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _step(
                context,
                Icons.chevron_left_rounded,
                context.l.waPagePrevious,
                page - 1,
              ),
              for (final s in _slots(slots))
                _PageNumber(
                  page: s.page,
                  gap: s.gap,
                  selected: !s.gap && s.page == page,
                  onTap: () => onPage(s.page),
                ),
              _step(
                context,
                Icons.chevron_right_rounded,
                context.l.waPageNext,
                page + 1,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PageNumber extends StatelessWidget {
  const _PageNumber({
    required this.page,
    required this.gap,
    required this.selected,
    required this.onTap,
  });

  final int page;
  final bool gap;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: context.l.waPage(page + 1),
    onTap: onTap,
    excludeSemantics: true,
    child: InkResponse(
      onTap: onTap,
      radius: 24,
      child: SizedBox(
        width: _Pager._slot,
        height: 48,
        child: Center(
          child: Container(
            width: 36,
            height: 36,
            padding: const EdgeInsets.all(6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? StikioColors.violet : null,
              shape: BoxShape.circle,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                gap ? '…' : '${page + 1}',
                style: GoogleFonts.dmSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: selected ? StikioColors.white : StikioColors.encre,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Un état de la page : une phrase et au besoin des boutons.
class _Message extends StatelessWidget {
  const _Message({
    required this.text,
    this.action,
    this.onAction,
    this.other,
    this.onOther,
  });

  final String text;
  final String? action;
  final VoidCallback? onAction;

  /// Autre chemin, sous le bouton.
  final String? other;
  final VoidCallback? onOther;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const StikioMark(size: 72),
            const SizedBox(height: 20),
            Text(
              text,
              textAlign: TextAlign.center,
              style: StikioTypography.subtitle(context),
            ),
            if (action != null) ...[
              const SizedBox(height: 20),
              StickerButton(
                label: action!,
                icon: Icons.sync_rounded,
                onPressed: onAction,
              ),
            ],
            if (other != null) ...[
              const SizedBox(height: 12),
              StickerButton(
                label: other!,
                icon: Icons.share_outlined,
                variant: StickerButtonVariant.secondary,
                onPressed: onOther,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Comment envoyer un sticker de WhatsApp à Stikio sans rien synchroniser.
class _ShareGuide extends StatelessWidget {
  const _ShareGuide({required this.app, this.title});

  final WhatsAppTarget app;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final steps = [
      (
        const Icon(Icons.touch_app_outlined, color: StikioColors.violet),
        context.l.waShareStep1,
      ),
      (
        const Icon(Icons.more_vert_rounded, color: StikioColors.violet),
        context.l.waShareStep2,
      ),
      (const StikioMark(size: 28), context.l.waShareStep3),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          Text(title!, style: StikioTypography.subtitle(context)),
          const SizedBox(height: 14),
        ],
        for (final (i, (icon, text)) in steps.indexed)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            decoration: BoxDecoration(
              color: StikioColors.white,
              borderRadius: BorderRadius.circular(StikioRadius.lg),
              border: Border.all(color: StikioColors.lavande, width: 2),
            ),
            child: Row(
              children: [
                _StepNumber(i + 1),
                const SizedBox(width: 12),
                SizedBox(width: 28, child: Center(child: icon)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(text, style: StikioTypography.bodyBold(context)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        StickerButton(
          expanded: true,
          label: context.l.openApp(app.shortLabel),
          icon: Icons.open_in_new_rounded,
          onPressed: () => WhatsAppService.openApp(app),
        ),
      ],
    );
  }
}

class _StepNumber extends StatelessWidget {
  const _StepNumber(this.step);
  final int step;

  @override
  Widget build(BuildContext context) => Container(
    width: 28,
    height: 28,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: StikioColors.soleil,
      shape: BoxShape.circle,
    ),
    child: Text(
      '$step',
      textScaler: TextScaler.noScaling,
      style: GoogleFonts.dmSans(
        fontSize: 15,
        height: 1,
        fontWeight: FontWeight.w800,
        color: StikioColors.encre,
      ),
    ),
  );
}

/// Les deux boutons qu'Android va montrer, dans l'ordre et dans la langue du
/// téléphone : l'utilisateur les reconnaît quand il quitte Stikio.
class _ConsentPicture extends StatelessWidget {
  const _ConsentPicture({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final phone = WidgetsBinding.instance.platformDispatcher.locale;
    final l = AppLocalizations.delegate.isSupported(phone)
        ? lookupAppLocalizations(phone)
        : context.l;
    return Semantics(
      label: '1. ${l.waSyncUseFolder}. 2. ${l.waSyncAllow}.',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Row(
            children: [
              Expanded(
                child: _MiniScreen(
                  step: 1,
                  button: l.waSyncUseFolder,
                  child: const Column(
                    children: [
                      _MiniFile(),
                      SizedBox(height: 8),
                      _MiniFile(),
                      SizedBox(height: 8),
                      _MiniFile(),
                    ],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 20,
                  color: StikioColors.encreDouce,
                ),
              ),
              Expanded(
                child: _MiniScreen(
                  step: 2,
                  button: l.waSyncAllow,
                  child: const Center(
                    child: Icon(
                      Icons.folder_open_rounded,
                      size: 44,
                      color: StikioColors.encreDouce,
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

/// Un écran d'Android en petit, avec le bouton à toucher en bas.
class _MiniScreen extends StatelessWidget {
  const _MiniScreen({
    required this.step,
    required this.button,
    required this.child,
  });

  final int step;
  final String button;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          height: 156,
          padding: const EdgeInsets.fromLTRB(10, 22, 10, 10),
          decoration: BoxDecoration(
            color: StikioColors.white,
            borderRadius: BorderRadius.circular(StikioRadius.lg),
            border: Border.all(color: StikioColors.lavande, width: 2),
          ),
          child: Column(
            children: [
              Expanded(child: child),
              const SizedBox(height: 8),
              Container(
                height: 34,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: StikioColors.violet,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    button,
                    style: GoogleFonts.dmSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: StikioColors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Positioned(top: -10, left: -6, child: _StepNumber(step)),
      ],
    );
  }
}

/// Une ligne de fichier : on reconnaît une liste sans rien lire.
class _MiniFile extends StatelessWidget {
  const _MiniFile();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: StikioColors.lavande,
          borderRadius: BorderRadius.circular(5),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Container(
          height: 7,
          decoration: BoxDecoration(
            color: StikioColors.lavandeDisabled,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    ],
  );
}

/// Case de la grille : vignette, rang si elle est choisie, « animé » en bas à
/// gauche et logo Stikio si le sticker est déjà dans un pack.
class _StickerTile extends StatefulWidget {
  const _StickerTile({
    super.key,
    required this.sticker,
    required this.loader,
    required this.label,
    required this.rank,
    required this.alreadyHere,
    required this.onTap,
  });

  final WaSticker sticker;
  final WaThumbLoader loader;
  final String label;
  final int? rank;
  final bool alreadyHere;
  final VoidCallback onTap;

  @override
  State<_StickerTile> createState() => _StickerTileState();
}

class _StickerTileState extends State<_StickerTile> {
  WaThumb? _thumb;
  bool _unreadable = false;

  @override
  void initState() {
    super.initState();
    _thumb = widget.loader.cached(widget.sticker);
    if (_thumb == null) _load();
  }

  Future<void> _load() async {
    final t = await widget.loader.load(widget.sticker);
    if (!mounted) return;
    setState(() {
      _thumb = t;
      _unreadable = t == null;
    });
  }

  @override
  void dispose() {
    if (_thumb == null) widget.loader.cancel(widget.sticker);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final thumb = _thumb;
    final rank = widget.rank;
    final animated = thumb?.animated ?? false;
    return Semantics(
      button: true,
      selected: rank != null,
      label: [
        widget.label,
        if (animated) context.l.stickerAnimated,
        if (widget.alreadyHere) context.l.waAlreadyHere,
      ].join(', '),
      onTap: _unreadable ? null : widget.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _unreadable ? null : widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: rank == null
                ? StikioColors.lavandeDisabled
                : StikioColors.lavande,
            borderRadius: BorderRadius.circular(StikioRadius.md),
            border: Border.all(
              color: rank == null ? StikioColors.lavande : StikioColors.violet,
              width: rank == null ? 1.5 : 2.5,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (thumb != null)
                Image.memory(
                  thumb.bytes,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const _Broken(),
                )
              else if (_unreadable)
                const _Broken(),
              if (animated)
                const Align(
                  alignment: Alignment.bottomLeft,
                  child: _Badge(
                    color: StikioColors.encre,
                    child: Icon(
                      Icons.gif_rounded,
                      size: 20,
                      color: StikioColors.white,
                    ),
                  ),
                ),
              if (widget.alreadyHere)
                const Align(
                  alignment: Alignment.bottomRight,
                  child: _Badge(
                    color: StikioColors.white,
                    child: Padding(
                      padding: EdgeInsets.all(2),
                      child: StikioMark(size: 16),
                    ),
                  ),
                ),
              if (rank != null)
                Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    height: 24,
                    constraints: const BoxConstraints(minWidth: 24),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: StikioColors.violet,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        '$rank',
                        style: GoogleFonts.dmSans(
                          fontSize: 13,
                          height: 1,
                          fontWeight: FontWeight.w800,
                          color: StikioColors.white,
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

class _Broken extends StatelessWidget {
  const _Broken();

  @override
  Widget build(BuildContext context) => const Center(
    child: Icon(Icons.broken_image_outlined, color: StikioColors.textDisabled),
  );
}

class _Badge extends StatelessWidget {
  const _Badge({required this.color, required this.child});
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(6),
    ),
    child: child,
  );
}

/// Action sur le sticker choisi : grande icône, un mot.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? StikioColors.white : StikioColors.encre;
    return Expanded(
      child: Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: Opacity(
          opacity: onTap == null ? 0.5 : 1,
          child: Material(
            color: primary ? StikioColors.violet : StikioColors.lavande,
            borderRadius: BorderRadius.circular(StikioRadius.lg),
            child: InkWell(
              borderRadius: BorderRadius.circular(StikioRadius.lg),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 10,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 24, color: fg),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.dmSans(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
