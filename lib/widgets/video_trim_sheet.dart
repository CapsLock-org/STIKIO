import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/sticker_renderer.dart';
import '../services/whatsapp_service.dart';
import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';

class VideoTrimResult {
  const VideoTrimResult({
    required this.frames,
    required this.frameDurationMs,
    required this.animated,
    this.audioPath,
  });

  final List<ui.Image> frames;
  final int frameDurationMs;
  final bool animated;
  final String? audioPath;
}

/// Modal pour couper une vidéo et en faire un sticker animé ou extraire une image fixe.
class VideoTrimDialog extends StatefulWidget {
  const VideoTrimDialog({super.key, required this.videoPath});
  final String videoPath;

  @override
  State<VideoTrimDialog> createState() => _VideoTrimDialogState();
}

class _VideoTrimDialogState extends State<VideoTrimDialog> {
  static const int _maxAnimatedMs = 10000; // 10 s : durée max d'une animation WhatsApp

  int _durationMs = 0;
  double _startMs = 0;
  double _endMs = 3000;
  int _fps = 10;
  bool _keepAudio = true;

  List<Uint8List> _thumbBytes = [];
  List<Uint8List> _previewBytes = [];
  int _playIdx = 0;
  Timer? _playTimer;
  bool _loading = true;
  bool _extracting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  @override
  void dispose() {
    _playTimer?.cancel();
    super.dispose();
  }

  Future<void> _initVideo() async {
    try {
      final info = await WhatsAppService.getVideoInfo(widget.videoPath);
      final dur = info.durationMs.clamp(500, 600000);
      final initialEnd = dur.clamp(500, 3000).toDouble();

      final thumbs = await WhatsAppService.extractVideoFrames(
        path: widget.videoPath,
        startMs: 0,
        endMs: dur,
        count: 8,
        maxSize: 160,
      );

      if (!mounted) return;
      setState(() {
        _durationMs = dur;
        _startMs = 0;
        _endMs = initialEnd;
        _thumbBytes = thumbs;
        _loading = false;
      });
      await _refreshPreviewFrames();
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Impossible de lire la vidéo : $e';
        });
      }
    }
  }

  Future<void> _refreshPreviewFrames() async {
    setState(() => _extracting = true);
    try {
      final span = (_endMs - _startMs).round().clamp(300, _maxAnimatedMs);
      final frameCount = ((span / 1000.0) * _fps).round().clamp(4, 24);
      final bytes = await WhatsAppService.extractVideoFrames(
        path: widget.videoPath,
        startMs: _startMs.round(),
        endMs: _endMs.round(),
        count: frameCount,
        maxSize: 512,
      );
      if (!mounted) return;
      _playTimer?.cancel();
      setState(() {
        _previewBytes = bytes;
        _playIdx = 0;
        _extracting = false;
      });
      if (_previewBytes.isNotEmpty) {
        final intervalMs = (1000 ~/ _fps).clamp(40, 250);
        _playTimer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
          if (mounted && _previewBytes.isNotEmpty) {
            setState(() => _playIdx = (_playIdx + 1) % _previewBytes.length);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _extracting = false;
          _error = 'Erreur extraction : $e';
        });
      }
    }
  }

  Future<void> _confirm({required bool animated}) async {
    if (_previewBytes.isEmpty) return;
    setState(() => _extracting = true);
    try {
      String? extractedAudio;
      if (_keepAudio) {
        extractedAudio = await WhatsAppService.extractVideoAudio(
          path: widget.videoPath,
          startMs: _startMs.round(),
          endMs: _endMs.round(),
        );
      }

      if (animated) {
        final images = <ui.Image>[];
        for (final b in _previewBytes) {
          images.add(await StickerRenderer.decode(b));
        }
        final span = (_endMs - _startMs).round().clamp(300, _maxAnimatedMs);
        final durPerFrame = (span ~/ images.length).clamp(35, 300);
        if (mounted) {
          Navigator.pop(
            context,
            VideoTrimResult(
              frames: images,
              frameDurationMs: durPerFrame,
              animated: true,
              audioPath: extractedAudio,
            ),
          );
        }
      } else {
        final frameBytes = _previewBytes[_playIdx % _previewBytes.length];
        final img = await StickerRenderer.decode(frameBytes);
        if (mounted) {
          Navigator.pop(
            context,
            VideoTrimResult(
              frames: [img],
              frameDurationMs: 0,
              animated: false,
              audioPath: extractedAudio,
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  String _fmt(double ms) {
    final s = ms / 1000.0;
    return '${s.toStringAsFixed(1)}s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 60,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Center(
            child: StickerCircleButton(
              icon: Icons.close_rounded,
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ),
        title: const Text('Couper la vidéo'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: StikioColors.violet))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!, textAlign: TextAlign.center),
                  ),
                )
              : Column(
                  children: [
                    const SizedBox(height: 8),
                    Expanded(
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 24),
                            decoration: BoxDecoration(
                              color: StikioColors.encre,
                              borderRadius: BorderRadius.circular(StikioRadius.lg),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (_previewBytes.isNotEmpty)
                                  Image.memory(
                                    _previewBytes[_playIdx % _previewBytes.length],
                                    gaplessPlayback: true,
                                    fit: BoxFit.contain,
                                  ),
                                if (_extracting)
                                  Container(
                                    color: StikioColors.encre.withValues(alpha: 0.45),
                                    child: const Center(
                                      child: CircularProgressIndicator(
                                        color: StikioColors.soleil,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Frise de vignettes
                    if (_thumbBytes.isNotEmpty)
                      Container(
                        height: 52,
                        margin: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(StikioRadius.md),
                          border: Border.all(color: StikioColors.violet, width: 2),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Row(
                          children: [
                            for (final t in _thumbBytes)
                              Expanded(
                                child: Image.memory(
                                  t,
                                  fit: BoxFit.cover,
                                  height: 52,
                                ),
                              ),
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: RangeSlider(
                        values: RangeValues(_startMs, _endMs),
                        min: 0,
                        max: _durationMs.toDouble(),
                        activeColor: StikioColors.violet,
                        onChanged: (v) {
                          var s = v.start;
                          var e = v.end;
                          if (e - s < 300) {
                            e = (s + 300).clamp(300, _durationMs.toDouble());
                          }
                          if (e - s > _maxAnimatedMs) {
                            if ((s - _startMs).abs() > 1) {
                              e = s + _maxAnimatedMs;
                            } else {
                              s = e - _maxAnimatedMs;
                            }
                          }
                          setState(() {
                            _startMs = s;
                            _endMs = e;
                          });
                        },
                        onChangeEnd: (_) => _refreshPreviewFrames(),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Début : ${_fmt(_startMs)}',
                            style: StikioTypography.caption(context),
                          ),
                          Text(
                            'Durée : ${_fmt(_endMs - _startMs)} (max 10 s)',
                            style: StikioTypography.bodyBold(context).copyWith(
                              fontSize: 13,
                              color: StikioColors.violet,
                            ),
                          ),
                          Text(
                            'Fin : ${_fmt(_endMs)}',
                            style: StikioTypography.caption(context),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final fps in const [8, 12, 15]) ...[
                          StickerChip(
                            label: '$fps fps',
                            selected: _fps == fps,
                            onTap: () {
                              setState(() => _fps = fps);
                              _refreshPreviewFrames();
                            },
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Importer aussi le son de la vidéo',
                          style: StikioTypography.bodyBold(context).copyWith(fontSize: 14),
                        ),
                        value: _keepAudio,
                        activeThumbColor: StikioColors.violet,
                        onChanged: (v) => setState(() => _keepAudio = v),
                      ),
                    ),
                    const SizedBox(height: 6),
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                        child: Row(
                          children: [
                            Expanded(
                              child: StickerButton(
                                label: 'Image fixe',
                                icon: Icons.image_outlined,
                                variant: StickerButtonVariant.secondary,
                                onPressed: _extracting
                                    ? null
                                    : () => _confirm(animated: false),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: StickerButton(
                                label: 'Sticker animé',
                                icon: Icons.movie_creation_outlined,
                                loading: _extracting,
                                onPressed: _extracting
                                    ? null
                                    : () => _confirm(animated: true),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
