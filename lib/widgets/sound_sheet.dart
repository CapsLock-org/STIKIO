import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/locale_controller.dart';
import '../services/sound_engine.dart';
import '../services/sound_library.dart';
import '../services/sound_waveform.dart';
import '../theme/stikio_theme.dart';
import 'audio_trimmer.dart';
import 'sound_browser.dart' show formatSoundMs;
import 'sound_loading.dart';
import 'stikio_widgets.dart';

/// Fin de l'écran d'un son.
class SoundSheetResult {
  const SoundSheetResult({this.sound, this.picked, this.error});

  /// Son désormais dans « Mes sons ».
  final SavedSound? sound;

  /// « Utiliser » : le son et le passage choisi. Null : « Plus tard ».
  final PickedSound? picked;
  final String? error;
}

/// Choisit un fichier son, puis montre l'import et, dès qu'il a marché, l'écran
/// du son. Null si l'utilisateur n'a rien choisi ou a annulé.
Future<SoundSheetResult?> importSound(
  BuildContext context, {
  required SoundLibrary library,
  String? actionLabel,
  IconData? actionIcon,
}) async {
  final picked = Completer<String?>();
  SavedSound? saved;
  Future<SoundSheetResult?>? sheet;
  void open() {
    if (sheet != null || !context.mounted) return;
    sheet = _show(
      context,
      _SoundSheet(
        library: library,
        importing: picked.future,
        onSaved: (s) => saved = s,
        actionLabel: actionLabel,
        actionIcon: actionIcon,
      ),
    );
  }

  String? path;
  try {
    final file = await FilePicker.pickFile(
      type: FileType.audio,
      // Fichier choisi, copie en cours (longue s'il vient de Drive).
      onFileLoading: (s) {
        if (s == FilePickerStatus.picking) open();
      },
    );
    path = file?.path;
  } finally {
    if (path != null) open();
    picked.complete(path);
  }
  final result = await sheet;
  // Feuille fermée en la glissant : le son importé est gardé quand même.
  return result ?? (saved == null ? null : SoundSheetResult(sound: saved));
}

/// Rouvre l'écran d'un son de « Mes sons ».
Future<SoundSheetResult?> showSoundSheet(
  BuildContext context, {
  required SoundLibrary library,
  required SavedSound sound,
  String? actionLabel,
  IconData? actionIcon,
}) => _show(
  context,
  _SoundSheet(
    library: library,
    sound: sound,
    actionLabel: actionLabel,
    actionIcon: actionIcon,
  ),
);

Future<SoundSheetResult?> _show(BuildContext context, Widget sheet) =>
    showModalBottomSheet<SoundSheetResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => sheet,
    );

/// Son importé (ou rouvert) : l'écouter, le couper, puis l'utiliser ou le
/// laisser dans « Mes sons ».
class _SoundSheet extends StatefulWidget {
  const _SoundSheet({
    required this.library,
    this.sound,
    this.importing,
    this.onSaved,
    this.actionLabel,
    this.actionIcon,
  });

  final SoundLibrary library;
  final SavedSound? sound;
  final ValueChanged<SavedSound>? onSaved;

  /// Fichier en cours de copie (null à l'arrivée : rien n'a été choisi).
  final Future<String?>? importing;
  final String? actionLabel;
  final IconData? actionIcon;

  @override
  State<_SoundSheet> createState() => _SoundSheetState();
}

class _SoundSheetState extends State<_SoundSheet> {
  final AudioPlayer _player = AudioPlayer();
  final List<StreamSubscription<void>> _subs = [];

  late SavedSound? _sound = widget.sound;
  SoundWaveform? _wave;
  int _startMs = 0;
  int _durMs = SoundEngine.recommendedSoundMs;
  bool _playing = false;
  int _posMs = 0;

  @override
  void initState() {
    super.initState();
    _subs.add(
      _player.onPositionChanged.listen((p) {
        if (!mounted || !_playing) return;
        final ms = p.inMilliseconds;
        if (ms >= _startMs + _durMs) {
          unawaited(_stop());
        } else {
          setState(() => _posMs = math.max(0, ms - _startMs));
        }
      }),
    );
    _subs.add(
      _player.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _playing = false);
      }),
    );
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _wave?.removeListener(_onWave);
    unawaited(_player.dispose());
    super.dispose();
  }

  void _close([SoundSheetResult? result]) {
    if (mounted) Navigator.pop(context, result);
  }

  Future<void> _load() async {
    try {
      final importing = widget.importing;
      if (importing != null) {
        final path = await importing;
        if (!mounted) return;
        if (path == null) return _close();
        final wave = await SoundWaveform.open(path);
        if (!mounted) return;
        if (wave == null && SoundEngine.supported) {
          return _close(SoundSheetResult(error: tr.soundUnreadable));
        }
        final s = await widget.library.add(
          path,
          kind: SoundKind.file,
          name: SoundLibrary.nameFromPath(path),
          durationMs: wave?.durationMs ?? 0,
        );
        widget.onSaved?.call(s);
        if (!mounted) return;
        unawaited(HapticFeedback.mediumImpact());
        _sound = s;
        _ready(wave);
      } else {
        final wave = await SoundWaveform.open(
          widget.library.fileOf(_sound!).path,
        );
        if (!mounted) return;
        if (wave == null && SoundEngine.supported) {
          return _close(SoundSheetResult(error: tr.soundUnreadable));
        }
        _ready(wave);
      }
    } catch (e) {
      _close(SoundSheetResult(error: tr.soundKeepFailed('$e')));
    }
  }

  void _ready(SoundWaveform? wave) {
    wave?.addListener(_onWave);
    setState(() {
      _wave = wave;
      if (wave != null) _durMs = math.min(_durMs, wave.durationMs);
    });
  }

  /// La forme d'onde arrive par morceaux ; la durée peut se préciser.
  void _onWave() {
    final total = _wave!.durationMs;
    setState(() {
      _durMs = math.min(_durMs, total);
      _startMs = math.min(_startMs, total - _durMs);
    });
  }

  Future<void> _play() async {
    final s = _sound;
    if (s == null) return;
    try {
      await _player.stop();
      if (!mounted) return;
      setState(() {
        _playing = true;
        _posMs = 0;
      });
      await _player.play(
        DeviceFileSource(widget.library.fileOf(s).path),
        position: Duration(milliseconds: _startMs),
      );
    } catch (e) {
      debugPrint('Lecture du son impossible : $e');
      if (mounted) setState(() => _playing = false);
    }
  }

  Future<void> _stop() async {
    setState(() {
      _playing = false;
      _posMs = 0;
    });
    await _player.stop();
  }

  void _onTrim(int start, int dur) {
    if (_playing) unawaited(_stop());
    setState(() {
      _startMs = start;
      _durMs = dur;
    });
  }

  void _use() {
    final s = _sound!;
    _close(
      SoundSheetResult(
        sound: s,
        picked: PickedSound.saved(
          widget.library,
          s,
          startMs: _wave == null ? null : _startMs,
          durationMs: _wave == null ? null : _durMs,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = _sound != null && (_wave != null || !SoundEngine.supported);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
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
            const SizedBox(height: 16),
            ...ready ? _content(context) : _loading(context),
          ],
        ),
      ),
    );
  }

  List<Widget> _loading(BuildContext context) {
    final label = widget.importing != null
        ? context.l.soundImporting
        : context.l.soundLoading;
    return [
      Text(label, style: StikioTypography.subtitle(context)),
      const SizedBox(height: 14),
      SoundLoading(label: label, height: 76),
      const SizedBox(height: 14),
      Align(
        child: TextButton(onPressed: _close, child: Text(context.l.cancel)),
      ),
    ];
  }

  List<Widget> _content(BuildContext context) {
    final wave = _wave;
    final sound = _sound!;
    final imported = widget.importing != null;
    return [
      Row(
        children: [
          Icon(
            imported ? Icons.check_circle_rounded : Icons.graphic_eq_rounded,
            color: StikioColors.violet,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  imported ? context.l.soundImported : sound.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: StikioTypography.subtitle(context),
                ),
                Text(
                  imported
                      ? '${sound.name} · ${context.l.soundKeptNote}'
                      : context.l.soundKeptNote,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: StikioTypography.caption(context),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      if (wave != null) ...[
        AudioTrimmer(
          peaks: wave.peaks,
          totalMs: wave.durationMs,
          startMs: _startMs,
          durationMs: _durMs,
          minMs: SoundEngine.minSoundMs,
          maxMs: SoundEngine.maxSoundMs,
          progress: _playing ? _posMs / _durMs : null,
          onView: wave.focus,
          onChanged: _onTrim,
          // On écoute tout de suite le passage choisi.
          onChangeEnd: (_, _) => unawaited(_play()),
        ),
        const SizedBox(height: 10),
      ],
      Row(
        children: [
          StickerCircleButton(
            icon: _playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
            tooltip: _playing ? context.l.stop : context.l.listen,
            backgroundColor: StikioColors.violet,
            iconColor: StikioColors.white,
            onPressed: _playing ? _stop : _play,
          ),
          const SizedBox(width: 12),
          if (wave != null) ...[
            Text(
              formatSoundMs(_durMs),
              style: StikioTypography.bodyBold(context),
            ),
            Text(
              ' / ${formatSoundMs(wave.durationMs)}',
              style: StikioTypography.caption(context),
            ),
          ],
        ],
      ),
      const SizedBox(height: 18),
      Row(
        children: [
          Expanded(
            child: StickerButton(
              label: context.l.later,
              variant: StickerButtonVariant.secondary,
              expanded: true,
              onPressed: () => _close(SoundSheetResult(sound: sound)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: StickerButton(
              label: widget.actionLabel ?? context.l.use,
              icon: widget.actionIcon,
              expanded: true,
              onPressed: _use,
            ),
          ),
        ],
      ),
    ];
  }
}
