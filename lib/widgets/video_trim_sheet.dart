import '../l10n/locale_controller.dart';

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../services/sticker_renderer.dart';
import '../services/whatsapp_service.dart';
import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';
import 'trim_timeline.dart';

class VideoTrimResult {
  const VideoTrimResult({
    required this.frames,
    required this.frameDurationMs,
    required this.startMs,
    required this.endMs,
    this.audioPath,
  });

  final List<ui.Image> frames;
  final int frameDurationMs;

  /// Passage gardé, pour pouvoir le recouper depuis le studio.
  final int startMs;
  final int endMs;
  final String? audioPath;

  bool get animated => frames.length > 1;
}

/// Écran « Couper » (comme WhatsApp) : la vidéo se lit tout de suite, avec son
/// son, en boucle sur le passage gardé (5 s au plus). Les images du sticker ne
/// sont décodées qu'une fois, sur « Terminé ».
class VideoTrimDialog extends StatefulWidget {
  const VideoTrimDialog({
    super.key,
    required this.videoPath,
    this.initialStartMs,
    this.initialEndMs,
  });

  final String videoPath;

  /// Passage déjà choisi (recoupe depuis le studio).
  final int? initialStartMs;
  final int? initialEndMs;

  /// Comme l'éditeur de WhatsApp : 5 s au plus, assez court pour rester net
  /// sous la limite de 500 Ko d'un sticker animé.
  static const int maxLengthMs = 5000;
  static const int minLengthMs = 300;

  @override
  State<VideoTrimDialog> createState() => _VideoTrimDialogState();
}

class _VideoTrimDialogState extends State<VideoTrimDialog> {
  static const int _defaultLengthMs = 3000;
  static const int _fps = 12;
  static const int _thumbCount = 10;

  /// Au-delà, les vignettes viennent des images clés (instantané, approximatif).
  static const int _exactThumbsUpToMs = 20000;

  VideoPlayerController? _ctrl;
  VideoInfo? _info;
  int _durationMs = 0;
  int _startMs = 0;
  int _endMs = 0;
  int _posMs = 0;
  List<Uint8List> _thumbs = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  /// Lecture voulue (la vidéo se met en pause pendant un réglage).
  bool _wantPlay = true;
  TrimEdge? _editing;
  Timer? _ticker;
  bool _tickBusy = false;
  DateTime _loopAt = DateTime.fromMillisecondsSinceEpoch(0);
  int? _pendingSeek;
  bool _seeking = false;

  int get _minLength => math.min(VideoTrimDialog.minLengthMs, _durationMs);
  int get _maxLength => math.min(VideoTrimDialog.maxLengthMs, _durationMs);

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _ctrl?.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final ctrl = VideoPlayerController.file(File(widget.videoPath));
    VideoInfo? info;
    var playerOk = false;
    Future<void> loadInfo() async {
      try {
        info = await WhatsAppService.getVideoInfo(widget.videoPath);
      } catch (_) {}
    }

    Future<void> loadPlayer() async {
      try {
        await ctrl.initialize();
        playerOk = true;
      } catch (_) {}
    }

    await Future.wait([loadInfo(), loadPlayer()]);
    if (!mounted) {
      unawaited(ctrl.dispose());
      return;
    }
    var dur = info?.durationMs ?? 0;
    if (dur <= 0 && playerOk) dur = ctrl.value.duration.inMilliseconds;
    if (!playerOk) unawaited(ctrl.dispose());
    if (dur <= 0) {
      setState(() {
        _loading = false;
        _error = tr.videoUnreadable;
      });
      return;
    }

    final minLen = math.min(VideoTrimDialog.minLengthMs, dur);
    final maxLen = math.min(VideoTrimDialog.maxLengthMs, dur);
    final int start = math.min(
      math.max(widget.initialStartMs ?? 0, 0),
      dur - minLen,
    );
    final int wantedEnd =
        widget.initialEndMs ?? start + math.min(_defaultLengthMs, maxLen);
    final int end = math.min(
      math.max(wantedEnd, start + minLen),
      math.min(dur, start + maxLen),
    );
    setState(() {
      _info = info;
      _ctrl = playerOk ? ctrl : null;
      _durationMs = dur;
      _startMs = start;
      _endMs = end;
      _posMs = start;
      _loading = false;
    });
    unawaited(_loadThumbs());
    if (!playerOk) return;
    await ctrl.seekTo(Duration(milliseconds: start));
    if (!mounted) return;
    await ctrl.play();
    if (!mounted) return;
    _ticker = Timer.periodic(const Duration(milliseconds: 33), (_) => _tick());
  }

  Future<void> _loadThumbs() async {
    final dur = _durationMs;
    final times = [
      for (var i = 0; i < _thumbCount; i++)
        ((i + 0.5) * dur / _thumbCount).round(),
    ];
    try {
      final thumbs = await WhatsAppService.extractVideoFrames(
        path: widget.videoPath,
        timesMs: times,
        maxSize: 240,
        quality: 80,
        keyframes: dur > _exactThumbsUpToMs,
      );
      if (mounted && thumbs.isNotEmpty) setState(() => _thumbs = thumbs);
    } catch (_) {
      // Frise facultative : la découpe marche sans vignettes.
    }
  }

  /// Boucle sur le passage et suit la tête de lecture (~30 fois par seconde).
  Future<void> _tick() async {
    final c = _ctrl;
    if (c == null || _tickBusy || !_wantPlay || _editing != null || _busy) {
      return;
    }
    _tickBusy = true;
    try {
      final p = (await c.position)?.inMilliseconds;
      if (p == null || !mounted) return;
      final settling = DateTime.now().difference(_loopAt).inMilliseconds < 250;
      if (settling) return;
      if (p >= _endMs || p < _startMs - 40 || c.value.isCompleted) {
        _loopAt = DateTime.now();
        await c.seekTo(Duration(milliseconds: _startMs));
        if (!c.value.isPlaying) await c.play();
        if (mounted) setState(() => _posMs = _startMs);
      } else if (p != _posMs) {
        setState(() => _posMs = p);
      }
    } finally {
      _tickBusy = false;
    }
  }

  /// Seek regroupés : on ne garde que la dernière position demandée.
  void _seek(int ms) {
    _posMs = ms;
    _pendingSeek = ms;
    if (!_seeking) unawaited(_drainSeeks());
  }

  Future<void> _drainSeeks() async {
    _seeking = true;
    try {
      while (_pendingSeek != null) {
        final t = _pendingSeek!;
        _pendingSeek = null;
        await _ctrl?.seekTo(Duration(milliseconds: t));
      }
    } finally {
      _seeking = false;
    }
  }

  void _onEditStart(TrimEdge edge, bool fine) {
    _editing = edge;
    if (edge == TrimEdge.playhead) _wantPlay = false;
    unawaited(_ctrl?.pause());
    setState(() {});
  }

  void _onChanged(int start, int end, TrimEdge edge) {
    setState(() {
      _startMs = start;
      _endMs = end;
    });
    // Image du bord réglé ; pour la fin, la dernière image gardée.
    _seek(edge == TrimEdge.end ? math.max(start, end - 40) : start);
  }

  void _onEditEnd(TrimEdge edge) {
    _editing = null;
    if (edge != TrimEdge.playhead) {
      // On rejoue le résultat ; après la fin, on écoute surtout la coupe.
      _wantPlay = true;
      _loopAt = DateTime.now();
      _seek(
        edge == TrimEdge.end ? math.max(_startMs, _endMs - 1500) : _startMs,
      );
      unawaited(_ctrl?.play());
    }
    setState(() {});
  }

  void _onSeek(int ms) {
    if (_editing == null) {
      // Simple toucher : on montre l'image, en pause.
      _wantPlay = false;
      unawaited(_ctrl?.pause());
    }
    _seek(ms);
    setState(() {});
  }

  Future<void> _togglePlay() async {
    final c = _ctrl;
    if (c == null || _busy) return;
    if (_wantPlay) {
      _wantPlay = false;
      await c.pause();
    } else {
      _wantPlay = true;
      if (_posMs < _startMs || _posMs >= _endMs - 20) {
        _loopAt = DateTime.now();
        _seek(_startMs);
      }
      await c.play();
    }
    if (mounted) setState(() {});
  }

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() => _busy = true);
    _wantPlay = false;
    await _ctrl?.pause();
    try {
      final span = _endMs - _startMs;
      final count = ((span / 1000.0) * _fps).round().clamp(4, 36);
      final step = span / count;
      final times = [
        for (var i = 0; i < count; i++) _startMs + (i * step).round(),
      ];
      final results = await Future.wait<Object?>([
        WhatsAppService.extractVideoFrames(
          path: widget.videoPath,
          timesMs: times,
          maxSize: 512,
          quality: 92,
        ),
        // Le son du passage est toujours gardé ; le studio permet de le retirer.
        WhatsAppService.extractVideoAudio(
          path: widget.videoPath,
          startMs: _startMs,
          endMs: _endMs,
        ),
      ]);
      final bytes = results[0]! as List<Uint8List>;
      final audio = results[1] as String?;
      if (bytes.isEmpty) throw StateError('aucune image');
      final images = await Future.wait(bytes.map(StickerRenderer.decode));
      if (!mounted) return;
      Navigator.pop(
        context,
        VideoTrimResult(
          frames: images,
          frameDurationMs: (span ~/ images.length).clamp(35, 300),
          startMs: _startMs,
          endMs: _endMs,
          audioPath: audio,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: StikioColors.erreur,
            content: Text(tr.cutFailed('$e')),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: context.l.close,
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(context.l.cut),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: StikioColors.violet),
            )
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: StikioTypography.body(context),
                ),
              ),
            )
          : SafeArea(
              top: false,
              child: Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                      child: Center(child: _buildPreview()),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Padding(
                    // Poignées hors de la zone du geste « retour » d'Android :
                    // sinon tirer le début depuis le bord ferme l'écran.
                    padding: EdgeInsets.only(
                      left: math.max(
                        16.0,
                        MediaQuery.systemGestureInsetsOf(context).left + 8,
                      ),
                      right: math.max(
                        16.0,
                        MediaQuery.systemGestureInsetsOf(context).right + 8,
                      ),
                    ),
                    child: TrimTimeline(
                      durationMs: _durationMs,
                      startMs: _startMs,
                      endMs: _endMs,
                      positionMs: _ctrl == null ? null : _posMs,
                      thumbnails: _thumbs,
                      minLengthMs: _minLength,
                      maxLengthMs: _maxLength,
                      onChanged: _onChanged,
                      onEditStart: _onEditStart,
                      onEditEnd: _onEditEnd,
                      onSeek: _onSeek,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                    child: StickerButton(
                      label: context.l.done,
                      icon: Icons.check_rounded,
                      expanded: true,
                      loading: _busy,
                      onPressed: _busy ? null : _confirm,
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildPreview() {
    final c = _ctrl;
    final ready = c != null && c.value.isInitialized;
    final aspect = ready ? c.value.aspectRatio : (_info?.displayAspect ?? 1);
    final Widget picture;
    if (ready) {
      picture = VideoPlayer(c);
    } else if (_thumbs.isNotEmpty) {
      // Lecteur indisponible : vignette la plus proche du début.
      final i = (_startMs / _durationMs * _thumbs.length).floor().clamp(
        0,
        _thumbs.length - 1,
      );
      picture = Image.memory(
        _thumbs[i],
        fit: BoxFit.cover,
        gaplessPlayback: true,
      );
    } else {
      picture = const SizedBox.shrink();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(StikioRadius.lg),
      child: ColoredBox(
        color: StikioColors.encre,
        child: AspectRatio(
          aspectRatio: aspect,
          child: Stack(
            fit: StackFit.expand,
            children: [
              picture,
              if (ready)
                Semantics(
                  button: true,
                  label: _wantPlay ? context.l.pause : context.l.play,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _togglePlay,
                  ),
                ),
              if (ready && !_wantPlay)
                IgnorePointer(
                  child: Center(
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: StikioColors.encre.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        size: 40,
                        color: StikioColors.white,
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
