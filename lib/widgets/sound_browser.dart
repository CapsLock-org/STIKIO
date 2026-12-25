import '../l10n/locale_controller.dart';

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../onboarding/showcase_plan.dart';
import '../onboarding/stikio_showcase.dart';
import '../services/sound_engine.dart';
import '../services/sound_fx.dart';
import '../services/sound_library.dart';
import '../services/sound_waveform.dart';
import '../theme/stikio_theme.dart';
import 'sound_sheet.dart';
import 'stikio_widgets.dart';
import 'tool_ui.dart';

IconData soundKindIcon(SoundKind kind) => switch (kind) {
  SoundKind.voice => Icons.mic_rounded,
  SoundKind.file => Icons.audio_file_rounded,
  SoundKind.video => Icons.movie_rounded,
  SoundKind.fx => Icons.celebration_rounded,
};

/// « 3,2 s » ou « 1:05 ».
String formatSoundMs(int ms) {
  final s = ms / 1000;
  if (s < 60) {
    return '${s.toStringAsFixed(1).replaceAll('.', tr.localeName == 'fr' ? ',' : '.')} s';
  }
  final t = s.round();
  return '${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';
}

/// Durée maximale d'un enregistrement au micro.
const int kMaxRecordSeconds = 30;

/// « Mes sons / Bruitages » en feuille : renvoie le son choisi.
Future<PickedSound?> showSoundPicker(
  BuildContext context, {
  required SoundLibrary library,
  int initialTab = 0,
}) {
  return showModalBottomSheet<PickedSound>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.7,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: StikioColors.lavande,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: SoundBrowser(
                library: library,
                initialTab: initialTab,
                onUse: (p) => Navigator.pop(ctx, p),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Liste « Mes sons » + grille des bruitages. Toucher un son le joue et le
/// sélectionne ; la barre du bas propose alors de l'utiliser.
class SoundBrowser extends StatefulWidget {
  const SoundBrowser({
    super.key,
    required this.library,
    required this.onUse,
    this.manage = false,
    this.initialTab = 0,
    this.actionLabel,
    this.actionIcon = Icons.check_rounded,
  });

  final SoundLibrary library;
  final ValueChanged<PickedSound> onUse;

  /// Onglet « Sons » de l'accueil : enregistrer, importer, renommer, supprimer.
  final bool manage;
  final int initialTab;
  final String? actionLabel;
  final IconData actionIcon;

  @override
  State<SoundBrowser> createState() => _SoundBrowserState();
}

class _SoundBrowserState extends State<SoundBrowser> {
  final AudioPlayer _player = AudioPlayer();
  final AudioRecorder _recorder = AudioRecorder();
  StreamSubscription<void>? _completeSub;

  late int _tab = widget.initialTab;

  /// Clé du son : id de « Mes sons » ou « fx:nom » pour un bruitage.
  String? _selected;
  String? _playing;

  bool _recording = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  bool _busy = false;

  SoundLibrary get library => widget.library;

  @override
  void initState() {
    super.initState();
    _completeSub = _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = null);
    });
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _completeSub?.cancel();
    _player.dispose();
    _recorder.dispose();
    super.dispose();
  }

  void _message(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: error ? StikioColors.erreur : StikioColors.encre,
          content: Text(text),
        ),
      );
  }

  // ---------------------------------------------------------------- lecture

  Future<void> _play(String key, Future<String> Function() path) async {
    if (_playing == key) {
      await _player.stop();
      if (mounted) setState(() => _playing = null);
      return;
    }
    setState(() {
      _selected = key;
      _playing = key;
    });
    try {
      await _player.stop();
      final p = await path();
      if (!mounted || _playing != key) return;
      await _player.play(DeviceFileSource(p));
    } catch (e) {
      debugPrint('Lecture du son impossible : $e');
      if (!mounted || _playing != key) return;
      setState(() => _playing = null);
      _message(tr.soundUnreadable, error: true);
    }
  }

  Future<void> _stop() async {
    if (_playing == null) return;
    await _player.stop();
    if (mounted) setState(() => _playing = null);
  }

  String? _labelOf(String? key) {
    if (key == null) return null;
    if (key.startsWith('fx:')) {
      final fx = SoundFx.values.byName(key.substring(3));
      return fx.label;
    }
    return library.byId(key)?.name;
  }

  Future<void> _use() async {
    final key = _selected;
    if (key == null) return;
    await _stop();
    final PickedSound? picked;
    if (key.startsWith('fx:')) {
      final fx = SoundFx.values.byName(key.substring(3));
      final f = await SoundFxLibrary.file(fx);
      picked = PickedSound(path: f.path, label: fx.label, kind: SoundKind.fx);
    } else {
      final s = library.byId(key);
      picked = s == null ? null : PickedSound.saved(library, s);
    }
    if (picked != null) widget.onUse(picked);
  }

  // ------------------------------------------------- enregistrer / importer

  Future<void> _toggleRecord() async {
    if (_recording) return _stopRecord();
    try {
      if (!await _recorder.hasPermission()) {
        _message(tr.allowMic, error: true);
        return;
      }
      await _stop();
      final tmp = await getTemporaryDirectory();
      final path =
          '${tmp.path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      _recordSeconds = 0;
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _recordSeconds++);
        if (_recordSeconds >= kMaxRecordSeconds) _stopRecord();
      });
      setState(() => _recording = true);
    } catch (e) {
      _message(tr.recordFailed('$e'), error: true);
    }
  }

  Future<void> _stopRecord() async {
    _recordTimer?.cancel();
    if (!_recording) return;
    final path = await _recorder.stop();
    if (!mounted) return;
    setState(() => _recording = false);
    if (path != null) {
      await _keep(
        path,
        kind: SoundKind.voice,
        fallbackMs: _recordSeconds * 1000,
      );
    }
  }

  Future<void> _import() async {
    if (_busy) return;
    await _stop();
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      _onSheet(
        await importSound(
          context,
          library: library,
          actionLabel: widget.actionLabel,
          actionIcon: widget.actionIcon,
        ),
      );
    } catch (e) {
      _message(tr.soundKeepFailed('$e'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Rouvre l'écran du son choisi, pour le couper avant de l'utiliser.
  Future<void> _cut(SavedSound s) async {
    await _stop();
    if (!mounted) return;
    _onSheet(
      await showSoundSheet(
        context,
        library: library,
        sound: s,
        actionLabel: widget.actionLabel,
        actionIcon: widget.actionIcon,
      ),
    );
  }

  void _onSheet(SoundSheetResult? r) {
    if (r == null || !mounted) return;
    final error = r.error;
    if (error != null) return _message(error, error: true);
    setState(() {
      _tab = 0;
      _selected = r.sound?.id ?? _selected;
    });
    final picked = r.picked;
    if (picked != null) widget.onUse(picked);
  }

  Future<void> _keep(
    String path, {
    required SoundKind kind,
    String? name,
    int fallbackMs = 0,
  }) async {
    setState(() => _busy = true);
    try {
      final info = await SoundWaveform.open(path);
      if (SoundEngine.supported && info == null) {
        _message(tr.soundUnreadable, error: true);
        return;
      }
      final s = await library.add(
        path,
        kind: kind,
        name: name,
        durationMs: info?.durationMs ?? fallbackMs,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _tab = 0;
        _selected = s.id;
      });
    } catch (e) {
      _message(tr.soundKeepFailed('$e'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rename(SavedSound s) async {
    final ctrl = TextEditingController(text: s.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l.rename, style: StikioTypography.title(ctx)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: SoundLibrary.maxNameLength,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.l.cancel),
          ),
          StickerButton(
            label: ctx.l.ok,
            height: 44,
            onPressed: () => Navigator.pop(ctx, ctrl.text),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null) await library.rename(s, name);
  }

  Future<void> _delete(SavedSound s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          ctx.l.deleteNamed(s.name),
          style: StikioTypography.subtitle(ctx),
        ),
        content: Text(ctx.l.deleteSoundNote, style: StikioTypography.body(ctx)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              ctx.l.delete,
              style: const TextStyle(color: StikioColors.erreur),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (_playing == s.id) await _stop();
    await library.remove(s);
  }

  // --------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final selectedLabel = _labelOf(_selected);
        // Bas de l'écran pris par d'autres (barre flottante de l'accueil,
        // barre de gestes) : la liste défile dessous, la barre d'action se
        // pose au-dessus.
        final bottom = MediaQuery.paddingOf(context).bottom;
        final listBottom = selectedLabel == null ? bottom : 0.0;
        return Column(
          children: [
            _guided(
              ShowcasePlan.soundsSegments,
              ShowcaseCopy.soundsSegments,
              SegmentTabs(
                labels: [context.l.tabMySounds, context.l.tabEffects],
                selected: _tab,
                onSelect: (i) => setState(() => _tab = i),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _tab == 0 ? _buildMine(listBottom) : _buildFx(listBottom),
            ),
            if (selectedLabel != null) _buildActionBar(selectedLabel, bottom),
          ],
        );
      },
    );
  }

  /// Bulle du guide de l'onglet Sons (pas dans le choix d'un son du studio).
  Widget _guided(
    GlobalKey key,
    ({String title, String body}) copy,
    Widget child, {
    String? next,
  }) {
    if (!widget.manage) return child;
    return StikioShowcase(
      showcaseKey: key,
      title: copy.title,
      description: copy.body,
      nextLabel: next ?? context.l.next,
      child: child,
    );
  }

  Widget _buildRecorder() => _guided(
    ShowcasePlan.soundsRecorder,
    ShowcaseCopy.soundsRecorder,
    _recorderCard(),
    next: context.l.gotIt,
  );

  Widget _recorderCard() {
    final mm = (_recordSeconds ~/ 60).toString();
    final ss = (_recordSeconds % 60).toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        color: StikioColors.white,
        borderRadius: BorderRadius.circular(StikioRadius.lg),
        border: Border.all(color: StikioColors.lavande, width: 1.5),
      ),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.all(6),
            child: RecordHaloButton(
              recording: _recording,
              onTap: _toggleRecord,
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Text(
              _recording ? '$mm:$ss' : context.l.record,
              style: _recording
                  ? StikioTypography.title(context, color: StikioColors.erreur)
                  : StikioTypography.subtitle(context),
            ),
          ),
          if (!_recording)
            StickerButton(
              label: context.l.import,
              icon: Icons.upload_file_rounded,
              variant: StickerButtonVariant.secondary,
              height: 44,
              loading: _busy,
              onPressed: _busy ? null : _import,
            ),
        ],
      ),
    );
  }

  Widget _buildMine(double bottom) {
    final sounds = library.sounds;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottom),
      children: [
        if (widget.manage) ...[_buildRecorder(), const SizedBox(height: 14)],
        if (sounds.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 28),
            child: Column(
              children: [
                const Icon(
                  Icons.graphic_eq_rounded,
                  size: 44,
                  color: StikioColors.lavande,
                ),
                const SizedBox(height: 6),
                Text(
                  context.l.noSound,
                  style: StikioTypography.caption(context),
                ),
              ],
            ),
          ),
        for (final s in sounds) _soundRow(s),
      ],
    );
  }

  Widget _soundRow(SavedSound s) {
    final selected = _selected == s.id;
    final playing = _playing == s.id;
    final meta = [
      if (s.durationMs > 0) formatSoundMs(s.durationMs),
      s.kind.defaultName,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? StikioColors.lavande : StikioColors.white,
        borderRadius: BorderRadius.circular(StikioRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(StikioRadius.lg),
          onTap: () => _play(s.id, () async => library.fileOf(s).path),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 2, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(StikioRadius.lg),
              border: Border.all(
                color: selected ? StikioColors.violet : StikioColors.lavande,
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                _PlayDot(playing: playing),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: StikioTypography.bodyBold(context)
                            .copyWith(fontSize: 15),
                      ),
                      Text(meta, style: StikioTypography.caption(context)),
                    ],
                  ),
                ),
                if (widget.manage)
                  PopupMenuButton<String>(
                    tooltip: context.l.more,
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: StikioColors.encreDouce,
                    ),
                    onSelected: (v) => v == 'rename' ? _rename(s) : _delete(s),
                    itemBuilder: (ctx) => [
                      PopupMenuItem(value: 'rename', child: Text(ctx.l.rename)),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          ctx.l.delete,
                          style: const TextStyle(color: StikioColors.erreur),
                        ),
                      ),
                    ],
                  )
                else
                  const SizedBox(width: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFx(double bottom) {
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottom),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 96,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 0.95,
      ),
      itemCount: SoundFx.values.length,
      itemBuilder: (context, i) {
        final fx = SoundFx.values[i];
        final key = 'fx:${fx.name}';
        final selected = _selected == key;
        final playing = _playing == key;
        return Semantics(
          button: true,
          selected: selected,
          label: fx.label,
          child: GestureDetector(
            onTap: () =>
                _play(key, () async => (await SoundFxLibrary.file(fx)).path),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                color: selected ? StikioColors.lavande : StikioColors.white,
                borderRadius: BorderRadius.circular(StikioRadius.lg),
                border: Border.all(
                  color: selected ? StikioColors.violet : StikioColors.lavande,
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedScale(
                    duration: const Duration(milliseconds: 200),
                    scale: playing ? 1.18 : 1,
                    child: Text(fx.emoji, style: const TextStyle(fontSize: 28)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    fx.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: StikioTypography.caption(
                      context,
                      color: StikioColors.encre,
                    ).copyWith(fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Carte du son choisi, posée au-dessus de [bottom] (barre flottante de
  /// l'accueil ou barre de gestes).
  Widget _buildActionBar(String label, double bottom) {
    return Container(
      margin: EdgeInsets.fromLTRB(12, 4, 12, 8 + bottom),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: StikioColors.white,
        borderRadius: BorderRadius.circular(StikioRadius.lg),
        border: Border.all(color: StikioColors.lavande, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A1B1033),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.graphic_eq_rounded, color: StikioColors.violet),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: StikioTypography.bodyBold(context),
            ),
          ),
          if (library.byId(_selected) case final s? when !_recording)
            IconButton(
              tooltip: context.l.cut,
              visualDensity: VisualDensity.compact,
              icon: const Icon(
                Icons.content_cut_rounded,
                color: StikioColors.violet,
              ),
              onPressed: () => _cut(s),
            )
          else
            const SizedBox(width: 8),
          StickerButton(
            label: widget.actionLabel ?? context.l.use,
            icon: widget.actionIcon,
            height: 46,
            onPressed: _recording ? null : _use,
          ),
        ],
      ),
    );
  }
}

class _PlayDot extends StatelessWidget {
  const _PlayDot({required this.playing});
  final bool playing;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: playing ? StikioColors.violet : StikioColors.lavande,
        shape: BoxShape.circle,
      ),
      child: Icon(
        playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
        color: playing ? StikioColors.white : StikioColors.violet,
        semanticLabel: playing ? tr.stop : tr.listen,
      ),
    );
  }
}
