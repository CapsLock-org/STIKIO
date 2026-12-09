import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../models/sticker_draft.dart';
import '../models/sticker_models.dart';
import '../services/pack_store.dart';
import '../services/sound_engine.dart';
import '../services/sound_fx.dart';
import '../services/sticker_renderer.dart';
import '../services/webp_animator.dart';
import '../services/whatsapp_service.dart';
import '../theme/stikio_theme.dart';
import '../widgets/audio_trimmer.dart';
import '../widgets/crop_cut_dialog.dart';
import '../widgets/emoji_picker_sheet.dart';
import '../widgets/stikio_widgets.dart';
import '../widgets/video_trim_sheet.dart';

enum _StudioTab { source, style, text, draw, motion, audio, emoji }

/// Outil actif sur le canvas.
enum _Brush { none, erase, restore, draw }

class _EditorSnapshot {
  _EditorSnapshot({
    required this.scale,
    required this.offset,
    required this.rotation,
    required this.flipH,
    required this.flipV,
    required this.shape,
    required this.backgroundColor,
    required this.outlineWidth,
    required this.outlineColor,
    required this.hasShadow,
    required this.filter,
    required this.brightness,
    required this.contrast,
    required this.eraserStrokes,
    required this.doodleStrokes,
    required this.stamps,
    required this.textLayers,
    required this.motion,
  });

  final double scale;
  final Offset offset;
  final double rotation;
  final bool flipH;
  final bool flipV;
  final StickerShape shape;
  final Color? backgroundColor;
  final double outlineWidth;
  final Color outlineColor;
  final bool hasShadow;
  final StickerFilter filter;
  final double brightness;
  final double contrast;
  final List<DoodleStroke> eraserStrokes;
  final List<DoodleStroke> doodleStrokes;
  final List<EmojiStamp> stamps;
  final List<StickerTextLayer> textLayers;
  final StickerMotion motion;
}

class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    required this.store,
    required this.pack,
    this.editingSticker,
    this.startWithTextMode = false,
    this.startOnSoundTab = false,
  });

  final PackStore store;

  /// Pack de destination du sticker.
  final StickerPack pack;
  final StickerItem? editingSticker;
  final bool startWithTextMode;

  /// Ouvre directement l'onglet « Son » (parcours sticker sonore).
  final bool startOnSoundTab;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen>
    with SingleTickerProviderStateMixin {
  static const List<Color> _paletteColors = [
    StikioColors.white,
    StikioColors.encre,
    StikioColors.violet,
    StikioColors.soleil,
    StikioColors.lavande,
    StikioColors.erreur,
    StikioColors.succes,
    Color(0xFF00B4D8),
  ];

  static const List<String> _quickTypoPresets = [
    'WOW', 'MDR', 'OUI', 'NON', 'GG', 'BRAVO', 'CHUT', 'TOP !',
  ];

  final ImagePicker _picker = ImagePicker();
  final TextEditingController _textCtrl = TextEditingController();
  final AudioPlayer _player = AudioPlayer();
  final AudioRecorder _recorder = AudioRecorder();

  ui.Image? _originalImage;
  ui.Image? _image;

  // Vidéo / GIF animé
  List<ui.Image> _videoFrames = [];
  List<ui.Image> _videoFramesOriginal = [];
  int _videoFrameIndex = 0;
  int _videoFrameDurationMs = 100;
  Timer? _videoTimer;

  // Transform
  double _scale = 1.0;
  double _startScale = 1.0;
  Offset _offset = Offset.zero;
  double _rotation = 0.0;
  double _startRotation = 0.0;
  bool _flipH = false;
  bool _flipV = false;
  bool _isDraggingCanvas = false;

  // Style & Cadre
  StickerShape _shape = StickerShape.none;
  Color? _backgroundColor;
  double _outlineWidth = 0.0;
  Color _outlineColor = StikioColors.white;
  bool _hasShadow = false;
  StickerFilter _filter = StickerFilter.none;
  double _brightness = 0.0;
  double _contrast = 1.0;

  // Détourage / Gomme / Dessin
  double _bgTolerance = 0.18;
  bool _bgRemoved = false;
  bool _aiCut = false;
  bool _processingBg = false;
  String? _processingLabel;
  _Brush _brush = _Brush.none;
  bool get _eraserMode => _brush == _Brush.erase || _brush == _Brush.restore;
  bool get _drawMode => _brush == _Brush.draw;
  double _brushWidth = 24.0;
  Color _brushColor = StikioColors.soleil;
  List<DoodleStroke> _eraserStrokes = [];
  List<DoodleStroke> _doodleStrokes = [];
  DoodleStroke? _activeStroke;

  // Tampons & Textes
  List<EmojiStamp> _stamps = [];
  List<StickerTextLayer> _textLayers = [];
  String? _selectedLayerId;

  // Animation (effets)
  StickerMotion _motion = StickerMotion.none;
  int _motionFrameMs = 70;
  static const int _motionFrames = 16;
  late final AnimationController _motionCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1120),
  );

  // Métadonnées WhatsApp & Audio
  final List<String> _emojis = [];

  /// Son final (découpé + effets) enregistré avec le sticker.
  String? _audioPath;

  /// Son brut choisi (micro, fichier, vidéo, bruitage), avant traitement.
  String? _audioSrc;
  String _audioSrcLabel = '';
  AudioAnalysis? _audioInfo;
  int _trimStartMs = 0;
  int _trimDurMs = SoundEngine.recommendedSoundMs;
  VoiceEffect _voice = VoiceEffect.none;
  bool _boost = false;
  bool _fadeOut = true;

  /// Réglages modifiés depuis le dernier rendu de [_audioPath].
  bool _audioDirty = false;
  bool _processingAudio = false;
  int _playPosMs = 0;
  StreamSubscription<Duration>? _posSub;
  static const int _maxRecordSeconds = 30;

  bool _recording = false;
  bool _playingAudio = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;

  // Historique Undo / Redo
  final List<_EditorSnapshot> _undoStack = [];
  final List<_EditorSnapshot> _redoStack = [];

  _StudioTab _tab = _StudioTab.source;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _playingAudio = false;
          _playPosMs = 0;
        });
      }
    });
    _posSub = _player.onPositionChanged.listen((p) {
      if (mounted && _playingAudio) setState(() => _playPosMs = p.inMilliseconds);
    });
    if (widget.startOnSoundTab) _tab = _StudioTab.audio;
    _initFromExistingOrPreset();
  }

  Future<void> _initFromExistingOrPreset() async {
    final existing = widget.editingSticker;
    if (existing != null) {
      _emojis.addAll(existing.emojis);
      final existingAudio = widget.store.audioOf(widget.pack, existing)?.path;
      if (existingAudio != null) _loadExistingAudio(existingAudio);
      final file = widget.store.fileOf(widget.pack, existing);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        // Un sticker animé garde toutes ses images (sinon l'édition le figerait).
        final decoded = await StickerRenderer.decodeFrames(bytes, maxFrames: 60);
        if (!mounted || decoded.frames.isEmpty) return;
        final keepAnimation = existing.isTrulyAnimated && decoded.frames.length > 1;
        setState(() {
          _originalImage = decoded.frames.first;
          _image = decoded.frames.first;
          if (keepAnimation) {
            _videoFrames = decoded.frames;
            _videoFramesOriginal = decoded.frames;
            _videoFrameDurationMs = decoded.frameDurationMs;
          }
        });
        if (keepAnimation) _startVideoLoop();
      }
      return;
    }

    if (widget.startWithTextMode) {
      _activateTypoMode('WOW', bg: StikioColors.violet, textCol: StikioColors.white);
      _tab = _StudioTab.text;
    }
  }

  @override
  void dispose() {
    _motionCtrl.dispose();
    _videoTimer?.cancel();
    _recordTimer?.cancel();
    _posSub?.cancel();
    _textCtrl.dispose();
    _player.dispose();
    _recorder.dispose();
    super.dispose();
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

  // ---------- Undo / Redo ----------

  _EditorSnapshot _captureSnapshot() => _EditorSnapshot(
        scale: _scale,
        offset: _offset,
        rotation: _rotation,
        flipH: _flipH,
        flipV: _flipV,
        shape: _shape,
        backgroundColor: _backgroundColor,
        outlineWidth: _outlineWidth,
        outlineColor: _outlineColor,
        hasShadow: _hasShadow,
        filter: _filter,
        brightness: _brightness,
        contrast: _contrast,
        eraserStrokes: _eraserStrokes.map((e) => e.copy()).toList(),
        doodleStrokes: _doodleStrokes.map((e) => e.copy()).toList(),
        stamps: _stamps.map((e) => e.copy()).toList(),
        textLayers: _textLayers.map((e) => e.copy()).toList(),
        motion: _motion,
      );

  void _pushHistory() {
    _undoStack.add(_captureSnapshot());
    if (_undoStack.length > 25) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _restoreSnapshot(_EditorSnapshot s) {
    setState(() {
      _scale = s.scale;
      _offset = s.offset;
      _rotation = s.rotation;
      _flipH = s.flipH;
      _flipV = s.flipV;
      _shape = s.shape;
      _backgroundColor = s.backgroundColor;
      _outlineWidth = s.outlineWidth;
      _outlineColor = s.outlineColor;
      _hasShadow = s.hasShadow;
      _filter = s.filter;
      _brightness = s.brightness;
      _contrast = s.contrast;
      _eraserStrokes = s.eraserStrokes.map((e) => e.copy()).toList();
      _doodleStrokes = s.doodleStrokes.map((e) => e.copy()).toList();
      _stamps = s.stamps.map((e) => e.copy()).toList();
      _textLayers = s.textLayers.map((e) => e.copy()).toList();
      _syncTextController();
    });
    _setMotion(s.motion, record: false);
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_captureSnapshot());
    _restoreSnapshot(_undoStack.removeLast());
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_captureSnapshot());
    _restoreSnapshot(_redoStack.removeLast());
  }

  StickerPainter _painter({
    bool forExport = false,
    ui.Image? overrideImage,
    double? motionT,
  }) =>
      StickerPainter(
        image: overrideImage ?? _image,
        restoreImage: _videoFrames.length > 1 ? null : _originalImage,
        motion: _motion,
        motionT: motionT ?? _motionCtrl.value,
        scale: _scale,
        offset: _offset,
        rotation: _rotation,
        flipH: _flipH,
        flipV: _flipV,
        shape: _shape,
        backgroundColor: _backgroundColor,
        outlineWidth: _outlineWidth,
        outlineColor: _outlineColor,
        hasShadow: _hasShadow,
        filter: _filter,
        brightness: _brightness,
        contrast: _contrast,
        eraserStrokes: _eraserStrokes,
        doodleStrokes: _doodleStrokes,
        stamps: _stamps,
        textLayers: _textLayers,
        selectedLayerId: forExport ? null : _selectedLayerId,
        showGuides: !forExport && _isDraggingCanvas,
      );

  // ---------- Image & Détourage ----------

  void _stopVideoLoop() {
    _videoTimer?.cancel();
    _videoTimer = null;
  }

  void _startVideoLoop() {
    _stopVideoLoop();
    if (_videoFrames.length <= 1) return;
    _videoTimer = Timer.periodic(
      Duration(milliseconds: _videoFrameDurationMs.clamp(35, 300)),
      (_) {
        if (!mounted || _videoFrames.isEmpty) return;
        setState(() {
          _videoFrameIndex = (_videoFrameIndex + 1) % _videoFrames.length;
          _image = _videoFrames[_videoFrameIndex];
        });
      },
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final x = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (x == null) return;
      final img = await StickerRenderer.decode(await x.readAsBytes());
      _pushHistory();
      _stopVideoLoop();
      setState(() {
        _videoFrames = [];
        _originalImage = img;
        _image = img;
        _bgRemoved = false;
        _scale = 1.0;
        _offset = Offset.zero;
        _rotation = 0.0;
        _flipH = false;
        _flipV = false;
        _eraserStrokes = [];
        _aiCut = false;
        _videoFramesOriginal = [];
      });
    } catch (e) {
      _snack("Impossible de charger l'image : $e", isError: true);
    }
  }

  /// Import d'un GIF ou WebP animé (ou d'une image fixe de ces formats).
  Future<void> _pickAnimatedFile() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['gif', 'webp', 'png', 'jpg', 'jpeg'],
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final decoded = await StickerRenderer.decodeFrames(bytes);
      if (decoded.frames.isEmpty || !mounted) return;
      _pushHistory();
      _stopVideoLoop();
      final animated = decoded.frames.length > 1;
      setState(() {
        _videoFrames = animated ? decoded.frames : [];
        _videoFramesOriginal = _videoFrames;
        _videoFrameDurationMs = animated ? decoded.frameDurationMs : 100;
        _videoFrameIndex = 0;
        _originalImage = decoded.frames.first;
        _image = decoded.frames.first;
        _bgRemoved = false;
        _aiCut = false;
        _scale = 1.0;
        _offset = Offset.zero;
        _rotation = 0.0;
        _flipH = false;
        _flipV = false;
        _eraserStrokes = [];
      });
      if (animated) {
        _startVideoLoop();
        _snack('${decoded.frames.length} images importées · sticker animé');
      }
    } catch (e) {
      _snack('Fichier illisible : $e', isError: true);
    }
  }

  Future<void> _pickVideo() async {
    if (!WhatsAppService.supported) {
      _snack("L'import vidéo est disponible sur Android.");
      return;
    }
    try {
      final x = await _picker.pickVideo(source: ImageSource.gallery);
      if (x == null || !mounted) return;
      final res = await Navigator.of(context).push<VideoTrimResult>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => VideoTrimDialog(videoPath: x.path),
        ),
      );
      if (res == null || res.frames.isEmpty || !mounted) return;
      _pushHistory();
      _stopVideoLoop();
      setState(() {
        _videoFrames = res.animated ? res.frames : [];
        _videoFramesOriginal = _videoFrames;
        _aiCut = false;
        _videoFrameDurationMs = res.frameDurationMs;
        _videoFrameIndex = 0;
        _originalImage = res.frames.first;
        _image = res.frames.first;
        _bgRemoved = false;
        _scale = 1.0;
        _offset = Offset.zero;
        _rotation = 0.0;
        _flipH = false;
        _flipV = false;
        _eraserStrokes = [];
      });
      if (res.animated) _startVideoLoop();
      final videoAudio = res.audioPath;
      if (videoAudio != null) {
        await _setAudioSource(videoAudio, label: '🎬 Son de la vidéo', keepAll: true);
      }
    } catch (e) {
      _snack("Impossible d'importer la vidéo : $e", isError: true);
    }
  }

  Future<void> _openCropCut() async {
    final current = _image;
    if (current == null) return;
    _stopVideoLoop();
    final cropped = await Navigator.of(context).push<ui.Image>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => CropCutDialog(image: current),
      ),
    );
    if (cropped != null && mounted) {
      _pushHistory();
      setState(() {
        _videoFrames = [];
        _videoFramesOriginal = [];
        _aiCut = false;
        _originalImage = cropped;
        _image = cropped;
        _bgRemoved = false;
        _scale = 1.0;
        _offset = Offset.zero;
        _rotation = 0.0;
        _eraserStrokes = [];
        if (_outlineWidth == 0) {
          _outlineWidth = 10;
          _outlineColor = StikioColors.white;
          _hasShadow = true;
        }
      });
    } else if (_videoFrames.length > 1) {
      _startVideoLoop();
    }
  }

  void _applyStickerLookIfNeeded() {
    if (_outlineWidth == 0) {
      _outlineWidth = 10;
      _outlineColor = StikioColors.white;
      _hasShadow = true;
    }
  }

  /// Zoome et centre sur le sujet détouré pour qu'il remplisse le sticker.
  Future<void> _autoFitToSubject(ui.Image cut) async {
    if (_rotation != 0 || _flipH || _flipV) return;
    final data = await cut.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return;
    final px = data.buffer.asUint8List();
    final w = cut.width;
    final h = cut.height;
    var minX = w, minY = h, maxX = -1, maxY = -1;
    for (var y = 0; y < h; y += 2) {
      for (var x = 0; x < w; x += 2) {
        if (px[(y * w + x) * 4 + 3] > 16) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < 0) return;
    final big = math.max(w, h).toDouble();
    final box = math.max(maxX - minX, maxY - minY).toDouble().clamp(1.0, big);
    final k = (0.86 * big / box).clamp(1.0, 5.0);
    final cx = (minX + maxX) / 2 - w / 2;
    final cy = (minY + maxY) / 2 - h / 2;
    if (!mounted) return;
    setState(() {
      _scale = k;
      _offset = Offset(-cx * k / big, -cy * k / big);
    });
  }

  /// Détourage IA (ML Kit) : sujet principal, y compris pour chaque image
  /// d'une vidéo / d'un GIF.
  Future<void> _toggleAiCutout() async {
    final orig = _originalImage;
    if (orig == null || _processingBg) return;
    _stopVideoLoop();
    if (_aiCut) {
      _pushHistory();
      setState(() {
        _aiCut = false;
        _image = orig;
        _videoFrames = _videoFramesOriginal;
      });
      if (_videoFrames.length > 1) _startVideoLoop();
      return;
    }
    _pushHistory();
    setState(() {
      _processingBg = true;
      _processingLabel = 'Détourage IA…';
      _brush = _Brush.none;
    });
    try {
      if (_videoFramesOriginal.length > 1) {
        final out = <ui.Image>[];
        for (var i = 0; i < _videoFramesOriginal.length; i++) {
          if (mounted) {
            setState(() => _processingLabel = 'Détourage IA ${i + 1}/${_videoFramesOriginal.length}');
          }
          final c = await StickerRenderer.removeBackgroundAI(
            _videoFramesOriginal[i],
            crop: false,
          );
          if (c == null) throw const _AiUnavailable();
          out.add(c);
        }
        if (!mounted) return;
        setState(() {
          _videoFrames = out;
          _image = out[_videoFrameIndex % out.length];
          _aiCut = true;
          _bgRemoved = false;
          _applyStickerLookIfNeeded();
        });
        await _autoFitToSubject(out.first);
      } else {
        final cut = await StickerRenderer.removeBackgroundAI(orig, crop: false);
        if (cut == null) throw const _AiUnavailable();
        if (!mounted) return;
        setState(() {
          _image = cut;
          _aiCut = true;
          _bgRemoved = false;
          _eraserStrokes = [];
          _applyStickerLookIfNeeded();
        });
        await _autoFitToSubject(cut);
      }
    } on _AiUnavailable {
      _snack(
        "Détourage IA indisponible (module Google en cours de téléchargement ou "
        "appareil non compatible). Essaie « Fond uni » ou la gomme.",
        isError: true,
      );
    } catch (e) {
      _snack('Détourage impossible : $e', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _processingBg = false;
          _processingLabel = null;
        });
        if (_videoFrames.length > 1) _startVideoLoop();
      }
    }
  }

  Future<void> _toggleMagicBgRemoval() async {
    final orig = _originalImage;
    if (orig == null) return;
    if (_bgRemoved) {
      setState(() {
        _image = orig;
        _bgRemoved = false;
      });
      return;
    }
    setState(() {
      _processingBg = true;
      _aiCut = false;
    });
    try {
      final cut = await StickerRenderer.removeBackgroundFloodFill(
        orig,
        tolerance: _bgTolerance,
      );
      if (mounted) {
        setState(() {
          _image = cut;
          _bgRemoved = true;
          if (_outlineWidth == 0) {
            _outlineWidth = 10;
            _outlineColor = StikioColors.white;
            _hasShadow = true;
          }
        });
      }
    } catch (e) {
      _snack('Détourage impossible : $e', isError: true);
    } finally {
      if (mounted) setState(() => _processingBg = false);
    }
  }

  void _activateTypoMode(
    String word, {
    Color bg = StikioColors.violet,
    Color textCol = StikioColors.white,
  }) {
    _pushHistory();
    final layer = StickerTextLayer(
      id: 'txt_${DateTime.now().millisecondsSinceEpoch}',
      text: word,
      offset: Offset.zero,
      scale: 1.55,
      color: textCol,
      accentColor: StikioColors.encre,
      font: StickerFontOption.bricolage,
      styleType: StickerTextStyleType.plain,
    );
    setState(() {
      _shape = StickerShape.stikioFold;
      _backgroundColor = bg;
      _textLayers = [layer];
      _selectedLayerId = layer.id;
      _textCtrl.text = word;
    });
  }

  // ---------- Textes & Tampons ----------

  StickerTextLayer? get _activeTextLayer {
    for (final l in _textLayers) {
      if (l.id == _selectedLayerId) return l;
    }
    return _textLayers.isNotEmpty ? _textLayers.last : null;
  }

  void _syncTextController() {
    final active = _activeTextLayer;
    final next = active?.text ?? '';
    if (_textCtrl.text != next) {
      _textCtrl.text = next;
      _textCtrl.selection = TextSelection.collapsed(offset: next.length);
    }
  }

  void _addTextLayer([String initial = '']) {
    _pushHistory();
    final id = 'txt_${DateTime.now().millisecondsSinceEpoch}';
    final layer = StickerTextLayer(
      id: id,
      text: initial.isEmpty ? 'STIKIO !' : initial,
      offset: _textLayers.isEmpty ? const Offset(0, 0.28) : Offset.zero,
    );
    setState(() {
      _textLayers.add(layer);
      _selectedLayerId = id;
      _brush = _Brush.none;
      _syncTextController();
    });
  }

  void _addStamp(String emoji) {
    _pushHistory();
    final id = 'stp_${DateTime.now().millisecondsSinceEpoch}';
    final stamp = EmojiStamp(
      id: id,
      emoji: emoji,
      offset: Offset.zero,
      scale: 1.1,
    );
    setState(() {
      _stamps.add(stamp);
      _selectedLayerId = id;
      _brush = _Brush.none;
    });
  }

  // ---------- Animation ----------

  void _setMotion(StickerMotion m, {bool record = true}) {
    if (record && m != _motion) _pushHistory();
    setState(() => _motion = m);
    _restartMotionPreview();
  }

  void _restartMotionPreview() {
    if (_motion == StickerMotion.none) {
      _motionCtrl
        ..stop()
        ..value = 0;
      return;
    }
    final frames = _videoFrames.length > 1 ? _videoFrames.length : _motionFrames;
    final frameMs = _videoFrames.length > 1 ? _videoFrameDurationMs : _motionFrameMs;
    _motionCtrl
      ..duration = Duration(milliseconds: (frames * frameMs).clamp(300, 10000))
      ..repeat();
  }

  // ---------- Son ----------

  Future<void> _startRecording() async {
    try {
      if (!await _recorder.hasPermission()) {
        _snack('Autorise le micro pour enregistrer un son.', isError: true);
        return;
      }
      if (_playingAudio) {
        await _player.stop();
        _playingAudio = false;
      }
      final tmp = await getTemporaryDirectory();
      final path = '${tmp.path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      _recordSeconds = 0;
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _recordSeconds++);
        if (_recordSeconds >= _maxRecordSeconds) _stopRecording();
      });
      setState(() => _recording = true);
    } catch (e) {
      _snack('Enregistrement impossible : $e', isError: true);
    }
  }

  Future<void> _stopRecording() async {
    _recordTimer?.cancel();
    if (!_recording) return;
    final path = await _recorder.stop();
    if (!mounted) return;
    setState(() => _recording = false);
    if (path != null) await _setAudioSource(path, label: '🎙️ Ta voix', keepAll: true);
  }

  Future<void> _pickAudioFile() async {
    final file = await FilePicker.pickFile(type: FileType.audio);
    final path = file?.path;
    if (path == null) return;
    await _setAudioSource(path, label: path.split(RegExp(r'[/\\]')).last);
  }

  Future<void> _stopPreview() async {
    if (!_playingAudio) return;
    await _player.stop();
    if (mounted) {
      setState(() {
        _playingAudio = false;
        _playPosMs = 0;
      });
    }
  }

  /// Nouveau son brut : on l'analyse et on propose une découpe par défaut
  /// ([keepAll] : tout garder jusqu'à 10 s, sinon les 5 premières secondes).
  Future<void> _setAudioSource(String path, {required String label, bool keepAll = false}) async {
    await _stopPreview();
    if (!mounted) return;
    setState(() {
      _audioSrc = path;
      _audioSrcLabel = label;
      _audioPath = path;
      _audioInfo = null;
      _trimStartMs = 0;
      _trimDurMs = keepAll ? SoundEngine.maxSoundMs : SoundEngine.recommendedSoundMs;
      _voice = VoiceEffect.none;
      _audioDirty = SoundEngine.supported;
    });
    final info = await SoundEngine.analyze(path);
    if (!mounted || _audioSrc != path) return;
    if (SoundEngine.supported && info == null) {
      setState(() {
        _audioSrc = null;
        _audioPath = null;
        _audioDirty = false;
      });
      _snack('Ce fichier audio est illisible sur cet appareil.', isError: true);
      return;
    }
    setState(() {
      _audioInfo = info;
      if (info != null && info.durationMs > 0) {
        final cap = keepAll ? SoundEngine.maxSoundMs : SoundEngine.recommendedSoundMs;
        _trimDurMs = math.min(info.durationMs, cap);
      }
    });
  }

  /// Son déjà enregistré avec le sticker modifié : rien à retraiter tant
  /// qu'on ne touche pas aux réglages.
  Future<void> _loadExistingAudio(String path) async {
    _audioSrc = path;
    _audioPath = path;
    _audioSrcLabel = '🔊 Son du sticker';
    final info = await SoundEngine.analyze(path);
    if (!mounted || _audioSrc != path || info == null) return;
    setState(() {
      _audioInfo = info;
      _trimDurMs = math.min(info.durationMs, SoundEngine.maxSoundMs);
    });
  }

  void _removeAudio() {
    _player.stop();
    setState(() {
      _audioSrc = null;
      _audioPath = null;
      _audioInfo = null;
      _audioDirty = false;
      _playingAudio = false;
      _playPosMs = 0;
      _voice = VoiceEffect.none;
    });
  }

  /// Modifie un réglage du son : le rendu sera refait au prochain play / enregistrement.
  void _changeAudio(VoidCallback change) {
    if (_playingAudio) {
      _player.stop();
      _playingAudio = false;
      _playPosMs = 0;
    }
    setState(() {
      change();
      _audioDirty = SoundEngine.supported && _audioSrc != null;
    });
  }

  /// Produit le son final (découpe + effet + volume + fondu) si nécessaire.
  Future<String?> _renderAudio() async {
    final src = _audioSrc;
    if (src == null) return null;
    if (!_audioDirty || !SoundEngine.supported) return _audioPath ?? src;
    setState(() => _processingAudio = true);
    try {
      final r = await SoundEngine.process(
        input: src,
        startMs: _trimStartMs,
        durationMs: _trimDurMs,
        effect: _voice,
        normalize: _boost,
        fadeOutMs: _fadeOut ? 180 : 15,
      );
      if (mounted) {
        setState(() {
          _audioPath = r.path;
          _audioDirty = false;
        });
      }
      return r.path;
    } on PlatformException catch (e) {
      _snack('Traitement du son impossible : ${e.message ?? e.code}', isError: true);
      return null;
    } finally {
      if (mounted) setState(() => _processingAudio = false);
    }
  }

  Future<void> _togglePreviewAudio() async {
    if (_playingAudio) {
      await _stopPreview();
      return;
    }
    final p = await _renderAudio();
    if (p == null || !mounted) return;
    await _player.stop();
    await _player.play(DeviceFileSource(p));
    setState(() {
      _playingAudio = true;
      _playPosMs = 0;
    });
  }

  Future<void> _openSfxLibrary() async {
    await _stopPreview();
    if (!mounted) return;
    final preview = AudioPlayer();
    var closed = false;
    SoundFx? playing;
    final picked = await showModalBottomSheet<SoundFx>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Bruitages Stikio', style: StikioTypography.subtitle(ctx)),
                const SizedBox(height: 4),
                Text(
                  'Touche pour écouter, puis « Utiliser ». Libres de droits, créés par Stikio.',
                  style: StikioTypography.caption(ctx),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final fx in SoundFx.values)
                      StickerChip(
                        label: fx.label,
                        selected: playing == fx,
                        leading: Text(fx.emoji, style: const TextStyle(fontSize: 18)),
                        onTap: () async {
                          setSheet(() => playing = fx);
                          final f = await SoundFxLibrary.file(fx);
                          if (closed) return;
                          await preview.stop();
                          await preview.play(DeviceFileSource(f.path));
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                StickerButton(
                  label: playing == null ? 'Choisis un bruitage' : 'Utiliser « ${playing!.label} »',
                  icon: Icons.check_rounded,
                  expanded: true,
                  onPressed: playing == null ? null : () => Navigator.pop(ctx, playing),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    closed = true;
    await preview.dispose();
    if (picked == null || !mounted) return;
    final f = await SoundFxLibrary.file(picked);
    await _setAudioSource(f.path, label: '${picked.emoji} ${picked.label}', keepAll: true);
  }

  // ---------- Sauvegarde ----------

  bool get _hasVisualContent =>
      _image != null ||
      _backgroundColor != null ||
      _doodleStrokes.isNotEmpty ||
      _stamps.isNotEmpty ||
      _textLayers.any((t) => t.text.trim().isNotEmpty);

  Future<void> _save() async {
    if (!_hasVisualContent) {
      _snack('Ajoute une image, une vidéo, un texte ou un dessin.');
      return;
    }
    if (_recording) await _stopRecording();

    final hasVideo = _videoFrames.length > 1;
    final isAnimated = hasVideo || _motion != StickerMotion.none;

    // WhatsApp refuse les packs mixtes : prévenir avant de convertir le pack.
    final staticOthers = widget.pack.stickers
        .where((s) => s.id != widget.editingSticker?.id && !s.isTrulyAnimated)
        .length;
    final othersAnimated = widget.pack.stickers
        .any((s) => s.id != widget.editingSticker?.id && s.isTrulyAnimated);
    if (isAnimated && staticOthers > 0 && !othersAnimated) {
      if (!mounted) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Pack animé', style: StikioTypography.title(ctx)),
          content: Text(
            'WhatsApp n’accepte pas les packs qui mélangent stickers fixes et animés. '
            'Stikio convertira les $staticOthers sticker(s) fixe(s) de « ${widget.pack.name} » '
            'au format animé (ils resteront immobiles). C’est réversible.',
            style: StikioTypography.body(ctx),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            StickerButton(
              label: 'Continuer',
              height: 44,
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      );
      if (go != true) return;
    }

    await _stopPreview();
    setState(() => _saving = true);
    _stopVideoLoop();
    try {
      // Son final : découpé, avec effets, ≤ 10 s (repli sur le son brut).
      final audioToSave = _audioSrc == null ? null : (await _renderAudio() ?? _audioSrc);

      late final Uint8List webp;

      if (isAnimated) {
        final frameCount = hasVideo ? _videoFrames.length : _motionFrames;
        final frameMs = hasVideo ? _videoFrameDurationMs : _motionFrameMs;
        final pngFrames = <Uint8List>[];
        for (var i = 0; i < frameCount; i++) {
          pngFrames.add(
            await StickerRenderer.renderPng(
              _painter(
                forExport: true,
                overrideImage: hasVideo ? _videoFrames[i] : null,
                motionT: i / frameCount,
              ),
            ),
          );
        }
        webp = await WebpAnimator.encodeAnimatedFromPngs(
          pngFrames,
          frameDurationMs: frameMs,
        );
      } else {
        webp = await StickerRenderer.renderWebp(_painter(forExport: true, motionT: 0));
      }

      final label = _textLayers
          .map((e) => e.text.trim())
          .where((e) => e.isNotEmpty)
          .join(' ');
      final emojisToSave = _emojis.isEmpty ? const ['✨'] : List<String>.from(_emojis);

      final existing = widget.editingSticker;
      final String savedId;
      if (existing != null) {
        await widget.store.updateSticker(
          widget.pack,
          existing,
          webp: webp,
          emojis: emojisToSave,
          label: label,
          audioSourcePath: audioToSave,
          removeAudio: audioToSave == null,
          animated: isAnimated,
        );
        savedId = existing.id;
      } else {
        final added = await widget.store.addSticker(
          widget.pack,
          webp: webp,
          emojis: emojisToSave,
          label: label,
          audioSourcePath: audioToSave,
          animated: isAnimated,
        );
        savedId = added.id;
      }
      // Renvoie l'id du sticker enregistré (null = annulé).
      if (mounted) Navigator.pop(context, savedId);
    } catch (e) {
      _snack('Erreur lors de la création : $e', isError: true);
      if (_videoFrames.length > 1) _startVideoLoop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------- Gestes Canvas ----------

  void _onCanvasScaleStart(ScaleStartDetails d, double side) {
    if (_eraserMode || _drawMode) {
      _pushHistory();
      final norm = Offset(
        (d.localFocalPoint.dx / side).clamp(0.0, 1.0),
        (d.localFocalPoint.dy / side).clamp(0.0, 1.0),
      );
      _activeStroke = DoodleStroke(
        points: [norm],
        color: _brushColor,
        width: _brushWidth,
        kind: switch (_brush) {
          _Brush.erase => StrokeKind.erase,
          _Brush.restore => StrokeKind.restore,
          _ => StrokeKind.paint,
        },
      );
      setState(() {
        if (_eraserMode) {
          _eraserStrokes.add(_activeStroke!);
        } else {
          _doodleStrokes.add(_activeStroke!);
        }
      });
      return;
    }

    _pushHistory();
    _startScale = _scale;
    _startRotation = _rotation;
    setState(() => _isDraggingCanvas = true);
  }

  void _onCanvasScaleUpdate(ScaleUpdateDetails d, double side) {
    if ((_eraserMode || _drawMode) && _activeStroke != null) {
      final norm = Offset(
        (d.localFocalPoint.dx / side).clamp(0.0, 1.0),
        (d.localFocalPoint.dy / side).clamp(0.0, 1.0),
      );
      setState(() => _activeStroke!.points.add(norm));
      return;
    }

    // Si on est sur l'onglet Texte ou Tampon et qu'un calque est sélectionné, on le déplace
    if (_tab == _StudioTab.text && _activeTextLayer != null && d.pointerCount == 1) {
      setState(() {
        _activeTextLayer!.offset += d.focalPointDelta / side;
      });
      return;
    }
    if (_tab == _StudioTab.draw && _selectedLayerId != null && d.pointerCount == 1) {
      final stamp = _stamps.where((s) => s.id == _selectedLayerId).firstOrNull;
      if (stamp != null) {
        setState(() => stamp.offset += d.focalPointDelta / side);
        return;
      }
    }

    setState(() {
      _scale = (_startScale * d.scale).clamp(0.2, 6.0).toDouble();
      if (d.pointerCount >= 2) {
        _rotation = _startRotation + d.rotation;
      }
      _offset += d.focalPointDelta / side;
    });
  }

  void _onCanvasScaleEnd(ScaleEndDetails _) {
    _activeStroke = null;
    if (_isDraggingCanvas) setState(() => _isDraggingCanvas = false);
  }

  // ---------- UI ----------

  Widget _buildCanvas() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 310, maxHeight: 310),
        child: AspectRatio(
          aspectRatio: 1,
          child: LayoutBuilder(
            builder: (context, c) {
              final side = c.maxWidth;
              return Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(StikioRadius.lg),
                  border: Border.all(color: StikioColors.lavande, width: 2),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(StikioRadius.lg - 2),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CustomPaint(painter: _CheckerPainter()),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onScaleStart: (d) => _onCanvasScaleStart(d, side),
                        onScaleUpdate: (d) => _onCanvasScaleUpdate(d, side),
                        onScaleEnd: _onCanvasScaleEnd,
                        child: AnimatedBuilder(
                          animation: _motionCtrl,
                          builder: (_, _) => CustomPaint(painter: _painter()),
                        ),
                      ),
                      if (_processingBg)
                        Container(
                          color: StikioColors.encre.withValues(alpha: 0.45),
                          alignment: Alignment.center,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const CircularProgressIndicator(color: StikioColors.soleil),
                              const SizedBox(height: 12),
                              Text(
                                _processingLabel ?? 'Traitement…',
                                style: StikioTypography.bodyBold(
                                  context,
                                  color: StikioColors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (!_hasVisualContent)
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Démarrer un sticker',
                                  style: StikioTypography.bodyBold(context),
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    _QuickSourceCard(
                                      icon: Icons.photo_library_outlined,
                                      label: 'Photo',
                                      onTap: () => _pickImage(ImageSource.gallery),
                                    ),
                                    _QuickSourceCard(
                                      icon: Icons.photo_camera_outlined,
                                      label: 'Caméra',
                                      onTap: () => _pickImage(ImageSource.camera),
                                    ),
                                    _QuickSourceCard(
                                      icon: Icons.video_library_outlined,
                                      label: 'Vidéo',
                                      accent: true,
                                      onTap: _pickVideo,
                                    ),
                                    _QuickSourceCard(
                                      icon: Icons.gif_box_outlined,
                                      label: 'GIF',
                                      onTap: _pickAnimatedFile,
                                    ),
                                    _QuickSourceCard(
                                      icon: Icons.title_rounded,
                                      label: 'Texte',
                                      onTap: () {
                                        _activateTypoMode('WOW');
                                        setState(() => _tab = _StudioTab.text);
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (_brush != _Brush.none)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: GestureDetector(
                            onTap: () => setState(() => _brush = _Brush.none),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: StikioColors.encre,
                                borderRadius: BorderRadius.circular(StikioRadius.pill),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    switch (_brush) {
                                      _Brush.erase => Icons.cleaning_services,
                                      _Brush.restore => Icons.healing_rounded,
                                      _ => Icons.brush,
                                    },
                                    size: 14,
                                    color: StikioColors.soleil,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    switch (_brush) {
                                      _Brush.erase => 'Gomme active · Terminer',
                                      _Brush.restore => 'Restauration · Terminer',
                                      _ => 'Dessin actif · Terminer',
                                    },
                                    style: const TextStyle(
                                      color: StikioColors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTabBar() {
    const items = [
      (_StudioTab.source, Icons.photo_library_outlined, 'Source'),
      (_StudioTab.style, Icons.auto_fix_high_outlined, 'Style'),
      (_StudioTab.text, Icons.title_rounded, 'Texte'),
      (_StudioTab.draw, Icons.brush_outlined, 'Déco'),
      (_StudioTab.motion, Icons.animation_rounded, 'Anim'),
      (_StudioTab.audio, Icons.graphic_eq_rounded, 'Son'),
      (_StudioTab.emoji, Icons.emoji_emotions_outlined, 'Emoji'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final item in items) ...[
            StickerChip(
              label: item.$1 == _StudioTab.audio && _audioSrc != null ? 'Son ✓' : item.$3,
              selected: _tab == item.$1,
              leading: Icon(
                item.$2,
                size: 18,
                color: _tab == item.$1 ? StikioColors.violet : StikioColors.encre,
              ),
              onTap: () => setState(() {
                _tab = item.$1;
                if (item.$1 != _StudioTab.source && _eraserMode) _brush = _Brush.none;
                if (item.$1 != _StudioTab.draw && _drawMode) _brush = _Brush.none;
              }),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildSourceTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: StickerButton(
                label: 'Galerie',
                icon: Icons.photo_library_outlined,
                variant: StickerButtonVariant.secondary,
                height: 48,
                onPressed: () => _pickImage(ImageSource.gallery),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StickerButton(
                label: 'Caméra',
                icon: Icons.photo_camera_outlined,
                variant: StickerButtonVariant.secondary,
                height: 48,
                onPressed: () => _pickImage(ImageSource.camera),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: StickerButton(
                label: 'Vidéo',
                icon: Icons.video_library_outlined,
                variant: StickerButtonVariant.accent,
                height: 48,
                onPressed: _pickVideo,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StickerButton(
                label: 'GIF / WebP',
                icon: Icons.gif_box_outlined,
                variant: StickerButtonVariant.accent,
                height: 48,
                onPressed: _pickAnimatedFile,
              ),
            ),
          ],
        ),
        if (_image != null) ...[
          const SizedBox(height: 16),
          Text('TRANSFORMATION & RECADRAGE', style: StikioTypography.kicker(context)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              StickerChip(
                label: 'Rogner / Ciseaux',
                selected: false,
                leading: const Icon(Icons.content_cut_rounded, size: 18),
                onTap: _openCropCut,
              ),
              StickerChip(
                label: 'Pivoter 90°',
                selected: false,
                leading: const Icon(Icons.rotate_right_rounded, size: 18),
                onTap: () {
                  _pushHistory();
                  setState(() => _rotation += math.pi / 2);
                },
              ),
              StickerChip(
                label: 'Miroir H',
                selected: _flipH,
                leading: const Icon(Icons.flip_rounded, size: 18),
                onTap: () {
                  _pushHistory();
                  setState(() => _flipH = !_flipH);
                },
              ),
              StickerChip(
                label: 'Miroir V',
                selected: _flipV,
                leading: const Icon(Icons.swap_vert_rounded, size: 18),
                onTap: () {
                  _pushHistory();
                  setState(() => _flipV = !_flipV);
                },
              ),
              StickerChip(
                label: 'Centrer',
                selected: false,
                leading: const Icon(Icons.center_focus_strong_outlined, size: 18),
                onTap: () {
                  _pushHistory();
                  setState(() {
                    _scale = 1.0;
                    _offset = Offset.zero;
                    _rotation = 0.0;
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('DÉTOURAGE', style: StikioTypography.kicker(context)),
          const SizedBox(height: 8),
          StickerButton(
            label: _aiCut
                ? 'Annuler le détourage IA'
                : (_videoFrames.length > 1
                    ? 'Détourage IA de l’animation'
                    : 'Détourage IA (sujet principal)'),
            icon: _aiCut ? Icons.undo_rounded : Icons.auto_awesome_rounded,
            variant: _aiCut ? StickerButtonVariant.secondary : StickerButtonVariant.primary,
            height: 48,
            expanded: true,
            loading: _processingBg && _processingLabel != null,
            onPressed: _processingBg ? null : _toggleAiCutout,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_videoFrames.length <= 1)
                StickerChip(
                  label: _processingBg && _processingLabel == null
                      ? 'Détourage…'
                      : (_bgRemoved ? 'Restaurer le fond' : 'Fond uni'),
                  selected: _bgRemoved,
                  leading: const Icon(Icons.format_color_reset_outlined, size: 18),
                  onTap: _processingBg ? () {} : _toggleMagicBgRemoval,
                ),
              if (_videoFrames.length <= 1) ...[
                StickerChip(
                  label: 'Gomme',
                  selected: _brush == _Brush.erase,
                  leading: const Icon(Icons.cleaning_services_outlined, size: 18),
                  onTap: () => setState(() {
                    _brush = _brush == _Brush.erase ? _Brush.none : _Brush.erase;
                  }),
                ),
                StickerChip(
                  label: 'Restaurer',
                  selected: _brush == _Brush.restore,
                  leading: const Icon(Icons.healing_rounded, size: 18),
                  onTap: () => setState(() {
                    _brush = _brush == _Brush.restore ? _Brush.none : _Brush.restore;
                  }),
                ),
              ],
              if (_eraserStrokes.isNotEmpty)
                StickerChip(
                  label: 'Effacer les retouches',
                  selected: false,
                  leading: const Icon(Icons.refresh_rounded, size: 18),
                  onTap: () {
                    _pushHistory();
                    setState(() => _eraserStrokes.clear());
                  },
                ),
            ],
          ),
          if (_brush == _Brush.restore)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Repasse au doigt sur les zones effacées par erreur pour les faire réapparaître.',
                style: StikioTypography.caption(context),
              ),
            ),
          if (_bgRemoved || _eraserMode) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  _eraserMode ? 'Taille du pinceau' : 'Tolérance fond',
                  style: StikioTypography.caption(context),
                ),
                Expanded(
                  child: Slider(
                    value: _eraserMode ? _brushWidth.clamp(8, 64) : _bgTolerance,
                    min: _eraserMode ? 8 : 0.06,
                    max: _eraserMode ? 64 : 0.42,
                    activeColor: StikioColors.violet,
                    onChanged: (v) => setState(() {
                      if (_eraserMode) {
                        _brushWidth = v;
                      } else {
                        _bgTolerance = v;
                      }
                    }),
                    onChangeEnd: (_) {
                      if (!_eraserMode && _bgRemoved) {
                        _bgRemoved = false;
                        _toggleMagicBgRemoval();
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
        const SizedBox(height: 16),
        Text('FORME DE DÉCOUPE', style: StikioTypography.kicker(context)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in StickerShape.values)
              StickerChip(
                label: s.label,
                selected: _shape == s,
                leading: Icon(
                  s.icon,
                  size: 18,
                  color: _shape == s ? StikioColors.violet : StikioColors.encre,
                ),
                onTap: () {
                  _pushHistory();
                  setState(() => _shape = s);
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text('MODÈLES STICKER TEXTE RAPIDES', style: StikioTypography.kicker(context)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < _quickTypoPresets.length; i++)
              StickerChip(
                label: _quickTypoPresets[i],
                selected: false,
                onTap: () {
                  final bg = i.isEven ? StikioColors.violet : StikioColors.soleil;
                  final fg = i.isEven ? StikioColors.white : StikioColors.encre;
                  _activateTypoMode(_quickTypoPresets[i], bg: bg, textCol: fg);
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildStyleTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('CONTOUR AUTOCOLLANT (DIE-CUT)', style: StikioTypography.kicker(context)),
        const SizedBox(height: 6),
        Row(
          children: [
            Text('Épaisseur', style: StikioTypography.caption(context)),
            Expanded(
              child: Slider(
                value: _outlineWidth,
                min: 0,
                max: 24,
                activeColor: StikioColors.violet,
                onChanged: (v) => setState(() => _outlineWidth = v),
              ),
            ),
            Text('${_outlineWidth.round()} px', style: StikioTypography.caption(context)),
          ],
        ),
        _buildColorRow(
          selected: _outlineColor,
          onSelect: (c) {
            _pushHistory();
            setState(() {
              _outlineColor = c!;
              if (_outlineWidth == 0) _outlineWidth = 10;
            });
          },
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Ombre portée douce', style: StikioTypography.bodyBold(context)),
          value: _hasShadow,
          activeThumbColor: StikioColors.violet,
          onChanged: (v) {
            _pushHistory();
            setState(() => _hasShadow = v);
          },
        ),
        const SizedBox(height: 12),
        Text('FOND DE LA TUILE', style: StikioTypography.kicker(context)),
        const SizedBox(height: 8),
        _buildColorRow(
          includeTransparent: true,
          selected: _backgroundColor,
          onSelect: (c) {
            _pushHistory();
            setState(() => _backgroundColor = c);
          },
        ),
        if (_image != null) ...[
          const SizedBox(height: 18),
          Text('FILTRES & LUMIÈRE', style: StikioTypography.kicker(context)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in StickerFilter.values)
                StickerChip(
                  label: f.label,
                  selected: _filter == f,
                  onTap: () {
                    _pushHistory();
                    setState(() => _filter = f);
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(
                width: 82,
                child: Text('Luminosité', style: StikioTypography.caption(context)),
              ),
              Expanded(
                child: Slider(
                  value: _brightness,
                  min: -0.35,
                  max: 0.35,
                  activeColor: StikioColors.violet,
                  onChanged: (v) => setState(() => _brightness = v),
                ),
              ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: 82,
                child: Text('Contraste', style: StikioTypography.caption(context)),
              ),
              Expanded(
                child: Slider(
                  value: _contrast,
                  min: 0.6,
                  max: 1.6,
                  activeColor: StikioColors.violet,
                  onChanged: (v) => setState(() => _contrast = v),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildTextTab() {
    final active = _activeTextLayer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('CALQUES TEXTE', style: StikioTypography.kicker(context)),
            ),
            StickerChip(
              label: '+ Nouveau texte',
              selected: false,
              onTap: () => _addTextLayer(),
            ),
          ],
        ),
        if (_textLayers.isNotEmpty) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < _textLayers.length; i++) ...[
                  StickerChip(
                    label: _textLayers[i].text.trim().isEmpty
                        ? 'Texte ${i + 1}'
                        : _textLayers[i].text.trim(),
                    selected: active?.id == _textLayers[i].id,
                    onTap: () => setState(() {
                      _selectedLayerId = _textLayers[i].id;
                      _syncTextController();
                    }),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _textCtrl,
          maxLength: 50,
          decoration: InputDecoration(
            hintText: 'Écris ton texte ici…',
            suffixIcon: active != null
                ? IconButton(
                    icon: const Icon(Icons.delete_outline, color: StikioColors.erreur),
                    onPressed: () {
                      _pushHistory();
                      setState(() {
                        _textLayers.removeWhere((l) => l.id == active.id);
                        _selectedLayerId =
                            _textLayers.isNotEmpty ? _textLayers.last.id : null;
                        _syncTextController();
                      });
                    },
                  )
                : null,
          ),
          onChanged: (val) {
            if (active == null) {
              _addTextLayer(val);
            } else {
              setState(() => active.text = val);
            }
          },
        ),
        if (active != null) ...[
          const SizedBox(height: 8),
          Text('STYLE & POLICE', style: StikioTypography.kicker(context)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final st in StickerTextStyleType.values)
                StickerChip(
                  label: st.label,
                  selected: active.styleType == st,
                  onTap: () {
                    _pushHistory();
                    setState(() => active.styleType = st);
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in StickerFontOption.values)
                StickerChip(
                  label: f.label,
                  selected: active.font == f,
                  onTap: () {
                    _pushHistory();
                    setState(() => active.font = f);
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Couleur du texte', style: StikioTypography.caption(context)),
          const SizedBox(height: 6),
          _buildColorRow(
            selected: active.color,
            onSelect: (c) {
              _pushHistory();
              setState(() => active.color = c!);
            },
          ),
          if (active.styleType != StickerTextStyleType.plain) ...[
            const SizedBox(height: 10),
            Text('Couleur du contour / fond', style: StikioTypography.caption(context)),
            const SizedBox(height: 6),
            _buildColorRow(
              selected: active.accentColor,
              onSelect: (c) {
                _pushHistory();
                setState(() => active.accentColor = c!);
              },
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(
                width: 64,
                child: Text('Taille', style: StikioTypography.caption(context)),
              ),
              Expanded(
                child: Slider(
                  value: active.scale,
                  min: 0.5,
                  max: 2.5,
                  activeColor: StikioColors.violet,
                  onChanged: (v) => setState(() => active.scale = v),
                ),
              ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: 64,
                child: Text('Angle', style: StikioTypography.caption(context)),
              ),
              Expanded(
                child: Slider(
                  value: active.rotation,
                  min: -math.pi / 2,
                  max: math.pi / 2,
                  activeColor: StikioColors.violet,
                  onChanged: (v) => setState(() => active.rotation = v),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildDrawTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('PINCEAU DE DESSIN', style: StikioTypography.kicker(context)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            StickerChip(
              label: _drawMode ? 'Arrêter dessin' : 'Dessiner sur le sticker',
              selected: _drawMode,
              leading: const Icon(Icons.brush_rounded, size: 18),
              onTap: () => setState(() {
                _brush = _drawMode ? _Brush.none : _Brush.draw;
              }),
            ),
            if (_doodleStrokes.isNotEmpty)
              StickerChip(
                label: 'Effacer dessins',
                selected: false,
                leading: const Icon(Icons.delete_sweep_outlined, size: 18),
                onTap: () {
                  _pushHistory();
                  setState(() => _doodleStrokes.clear());
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        _buildColorRow(
          selected: _brushColor,
          onSelect: (c) => setState(() {
            _brushColor = c!;
            _brush = _Brush.draw;
          }),
        ),
        Row(
          children: [
            Text('Épaisseur', style: StikioTypography.caption(context)),
            Expanded(
              child: Slider(
                value: _brushWidth,
                min: 6,
                max: 48,
                activeColor: StikioColors.violet,
                onChanged: (v) => setState(() => _brushWidth = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text('TAMPONS EMOJI (GLISSE SUR LE CANVAS)', style: StikioTypography.kicker(context)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in const ['🔥', '💥', '✨', '💯', '👑', '❤️', '😂', '🎵', '⚡', '👀'])
              GestureDetector(
                onTap: () => _addStamp(e),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: StikioColors.lavande,
                    borderRadius: BorderRadius.circular(StikioRadius.md),
                  ),
                  alignment: Alignment.center,
                  child: Text(e, style: const TextStyle(fontSize: 22)),
                ),
              ),
          ],
        ),
        if (_stamps.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final st in _stamps)
                StickerChip(
                  label: '${st.emoji} Supprimer',
                  selected: _selectedLayerId == st.id,
                  onTap: () {
                    _pushHistory();
                    setState(() => _stamps.removeWhere((x) => x.id == st.id));
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }

  static String _fmtMs(int ms) {
    final s = ms / 1000;
    if (s < 60) return '${s.toStringAsFixed(1).replaceAll('.', ',')} s';
    final m = s ~/ 60;
    final r = (s - m * 60).floor().toString().padLeft(2, '0');
    return '$m:$r';
  }

  Widget _buildAudioAndEmojiTab() {
    final mins = (_recordSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (_recordSeconds % 60).toString().padLeft(2, '0');
    final info = _audioInfo;
    final hasSound = _audioSrc != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('STICKER SONORE', style: StikioTypography.kicker(context)),
        const SizedBox(height: 4),
        Text(
          'Ta voix, un son importé, le son de la vidéo ou un bruitage : '
          'Stikio en fait un sticker sonore WhatsApp.',
          style: StikioTypography.caption(context),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: StikioColors.lavande,
            borderRadius: BorderRadius.circular(StikioRadius.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  RecordHaloButton(
                    recording: _recording,
                    onTap: _recording ? _stopRecording : _startRecording,
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _recording
                              ? 'Enregistrement… $mins:$secs'
                              : (hasSound ? 'Son prêt !' : 'Enregistre ta voix'),
                          style: StikioTypography.bodyBold(context),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _recording
                              ? 'Touche stop quand tu as fini ($_maxRecordSeconds s max).'
                              : (hasSound
                                  ? 'Réenregistre, ou choisis un autre son ci-dessous.'
                                  : 'Touche le micro rouge, importe un son ou prends un bruitage.'),
                          style: StikioTypography.caption(context),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: StickerButton(
                      label: 'Fichier',
                      icon: Icons.audio_file_outlined,
                      variant: StickerButtonVariant.secondary,
                      height: 48,
                      onPressed: _recording ? null : _pickAudioFile,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StickerButton(
                      label: 'Bruitages',
                      icon: Icons.library_music_outlined,
                      variant: StickerButtonVariant.accent,
                      height: 48,
                      onPressed: _recording ? null : _openSfxLibrary,
                    ),
                  ),
                ],
              ),
              if (hasSound) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 4, 12),
                  decoration: BoxDecoration(
                    color: StikioColors.white,
                    borderRadius: BorderRadius.circular(StikioRadius.md),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _processingAudio
                              ? const SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: Padding(
                                    padding: EdgeInsets.all(12),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.6,
                                      color: StikioColors.violet,
                                    ),
                                  ),
                                )
                              : StickerCircleButton(
                                  icon: _playingAudio ? Icons.stop_rounded : Icons.play_arrow_rounded,
                                  tooltip: 'Écouter le résultat',
                                  backgroundColor: StikioColors.violet,
                                  iconColor: StikioColors.white,
                                  onPressed: _togglePreviewAudio,
                                ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _audioSrcLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: StikioTypography.bodyBold(context),
                                ),
                                Text(
                                  info == null
                                      ? 'Analyse du son…'
                                      : 'Extrait de ${_fmtMs(_trimDurMs)} sur ${_fmtMs(info.durationMs)}',
                                  style: StikioTypography.caption(context),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Retirer le son',
                            icon: const Icon(Icons.close_rounded, color: StikioColors.erreur),
                            onPressed: _removeAudio,
                          ),
                        ],
                      ),
                      if (info != null && info.peaks.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: AudioTrimmer(
                            peaks: info.peaks,
                            totalMs: info.durationMs,
                            startMs: _trimStartMs,
                            durationMs: math.min(_trimDurMs, info.durationMs),
                            minMs: SoundEngine.minSoundMs,
                            maxMs: SoundEngine.maxSoundMs,
                            progress: _playingAudio && _trimDurMs > 0
                                ? _playPosMs / _trimDurMs
                                : null,
                            onChanged: (s, d) => _changeAudio(() {
                              _trimStartMs = s;
                              _trimDurMs = d;
                            }),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(_fmtMs(_trimStartMs), style: StikioTypography.caption(context)),
                              Text(
                                'Glisse la fenêtre ou ses bords',
                                style: StikioTypography.caption(context, color: StikioColors.textDisabled),
                              ),
                              Text(
                                _fmtMs(math.min(_trimStartMs + _trimDurMs, info.durationMs)),
                                style: StikioTypography.caption(context),
                              ),
                            ],
                          ),
                        ),
                        if (info.durationMs > 1500) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final d in const [2000, 3000, 5000, 10000])
                                if (d <= info.durationMs || d == 2000)
                                  StickerChip(
                                    label: '${d ~/ 1000} s',
                                    selected: _trimDurMs == math.min(d, info.durationMs),
                                    onTap: () => _changeAudio(() {
                                      _trimDurMs = math.min(d, info.durationMs);
                                      _trimStartMs = math.min(
                                        _trimStartMs,
                                        math.max(0, info.durationMs - _trimDurMs),
                                      );
                                    }),
                                  ),
                            ],
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (hasSound) ...[
          const SizedBox(height: 18),
          Text('VOIX & EFFETS', style: StikioTypography.kicker(context)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in VoiceEffect.values)
                StickerChip(
                  label: v.label,
                  selected: _voice == v,
                  leading: Text(v.emoji, style: const TextStyle(fontSize: 16)),
                  onTap: () => _changeAudio(() => _voice = v),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              StickerChip(
                label: 'Volume boosté',
                selected: _boost,
                leading: Icon(
                  Icons.volume_up_rounded,
                  size: 18,
                  color: _boost ? StikioColors.violet : StikioColors.encre,
                ),
                onTap: () => _changeAudio(() => _boost = !_boost),
              ),
              StickerChip(
                label: 'Fondu final',
                selected: _fadeOut,
                leading: Icon(
                  Icons.trending_down_rounded,
                  size: 18,
                  color: _fadeOut ? StikioColors.violet : StikioColors.encre,
                ),
                onTap: () => _changeAudio(() => _fadeOut = !_fadeOut),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: StikioColors.soleil.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(StikioRadius.md),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('💡', style: TextStyle(fontSize: 18)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Une fois le sticker ajouté, Stikio te propose d’en faire un sticker '
                    'sonore WhatsApp. Vise 2 à 5 s : c’est plus percutant, et WhatsApp le rejoue plusieurs fois.',
                    style: StikioTypography.caption(context, color: StikioColors.encre),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMotionTab() {
    final hasVideo = _videoFrames.length > 1;
    final hasText = _textLayers.any((t) => t.text.trim().isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('ANIMER LE STICKER', style: StikioTypography.kicker(context)),
        const SizedBox(height: 6),
        Text(
          'Transforme n’importe quelle photo ou texte en sticker animé WhatsApp.',
          style: StikioTypography.caption(context),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in StickerMotion.values)
              if (!m.textOnly || hasText || m == _motion)
                StickerChip(
                  label: m.label,
                  selected: _motion == m,
                  leading: Icon(
                    m.icon,
                    size: 18,
                    color: _motion == m ? StikioColors.violet : StikioColors.encre,
                  ),
                  onTap: () => _setMotion(m),
                ),
          ],
        ),
        if (!hasText)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Ajoute un texte pour débloquer Arc-en-ciel, Machine à écrire et Clignote.',
              style: StikioTypography.caption(context),
            ),
          ),
        if (_motion != StickerMotion.none && !hasVideo) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Text('Vitesse', style: StikioTypography.caption(context)),
              Expanded(
                child: Slider(
                  value: (160 - _motionFrameMs).toDouble(),
                  min: 40,
                  max: 120,
                  activeColor: StikioColors.violet,
                  onChanged: (v) => setState(() => _motionFrameMs = (160 - v).round()),
                  onChangeEnd: (_) => _restartMotionPreview(),
                ),
              ),
              Text(
                '${(_motionFrames * _motionFrameMs / 1000).toStringAsFixed(1)} s',
                style: StikioTypography.caption(context),
              ),
            ],
          ),
        ],
        if (hasVideo) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: StikioColors.lavande,
              borderRadius: BorderRadius.circular(StikioRadius.md),
            ),
            child: Row(
              children: [
                const Icon(Icons.movie_outlined, color: StikioColors.violet),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Animation source : ${_videoFrames.length} images · '
                    '${(_videoFrames.length * _videoFrameDurationMs / 1000).toStringAsFixed(1)} s. '
                    'L’effet choisi s’ajoute par-dessus.',
                    style: StikioTypography.caption(context, color: StikioColors.encre),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('Vitesse vidéo', style: StikioTypography.caption(context)),
              Expanded(
                child: Slider(
                  value: _videoFrameDurationMs.clamp(35, 300).toDouble(),
                  min: 35,
                  max: 300,
                  activeColor: StikioColors.violet,
                  onChanged: (v) => setState(() => _videoFrameDurationMs = v.round()),
                  onChangeEnd: (_) {
                    _startVideoLoop();
                    _restartMotionPreview();
                  },
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildEmojiTab() {
    const suggestions = ['😂', '❤️', '👍', '😎', '🔥', '😭', '🙏', '🎉', '😡', '🤔', '👀', '💯'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('EMOJIS WHATSAPP (1 À 3)', style: StikioTypography.kicker(context)),
        const SizedBox(height: 6),
        Text(
          'WhatsApp propose ton sticker quand quelqu’un tape ces emojis.',
          style: StikioTypography.caption(context),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: () async {
            final next = await showEmojiPicker(context, initial: _emojis);
            if (next != null) {
              setState(() => _emojis
                ..clear()
                ..addAll(next));
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: StikioColors.white,
              borderRadius: BorderRadius.circular(StikioRadius.md),
              border: Border.all(color: StikioColors.violet, width: 2),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _emojis.isEmpty ? 'Choisir des emojis…' : _emojis.join('  '),
                    style: _emojis.isEmpty
                        ? StikioTypography.body(context, color: StikioColors.encreDouce)
                        : const TextStyle(fontSize: 26),
                  ),
                ),
                const Icon(Icons.edit_outlined, color: StikioColors.violet),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text('Suggestions', style: StikioTypography.caption(context)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in suggestions)
              GestureDetector(
                onTap: () => setState(() {
                  if (_emojis.contains(e)) {
                    _emojis.remove(e);
                  } else {
                    if (_emojis.length >= StickerItem.maxEmojis) _emojis.removeAt(0);
                    _emojis.add(e);
                  }
                }),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: _emojis.contains(e) ? StikioColors.white : StikioColors.lavande,
                    borderRadius: BorderRadius.circular(StikioRadius.md),
                    border: Border.all(
                      color: _emojis.contains(e) ? StikioColors.violet : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(e, style: const TextStyle(fontSize: 22)),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildColorRow({
    required Color? selected,
    required ValueChanged<Color?> onSelect,
    bool includeTransparent = false,
  }) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        if (includeTransparent)
          GestureDetector(
            onTap: () => onSelect(null),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: StikioColors.white,
                shape: BoxShape.circle,
                border: Border.all(
                  width: selected == null ? 3 : 1.5,
                  color: selected == null ? StikioColors.violet : StikioColors.encreDouce,
                ),
              ),
              child: const Icon(Icons.block_rounded, size: 18, color: StikioColors.erreur),
            ),
          ),
        for (final c in _paletteColors)
          GestureDetector(
            onTap: () => onSelect(c),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(
                  width: selected == c ? 3 : 1.5,
                  color: selected == c
                      ? StikioColors.violet
                      : StikioColors.encre.withValues(alpha: 0.2),
                ),
              ),
              child: selected == c
                  ? Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: c.computeLuminance() > 0.5
                          ? StikioColors.encre
                          : StikioColors.white,
                    )
                  : null,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.editingSticker != null;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: 60,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Center(
            child: StickerCircleButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Retour',
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(isEditing ? 'Modifier le sticker' : 'Studio Stikio'),
            Text(
              '→ ${widget.pack.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: StikioTypography.caption(context),
            ),
          ],
        ),
        actions: [
          StickerCircleButton(
            icon: Icons.undo_rounded,
            tooltip: 'Annuler',
            onPressed: _undoStack.isEmpty ? null : _undo,
          ),
          const SizedBox(width: 8),
          StickerCircleButton(
            icon: Icons.redo_rounded,
            tooltip: 'Rétablir',
            onPressed: _redoStack.isEmpty ? null : _redo,
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: _buildCanvas(),
          ),
          _buildTabBar(),
          const SizedBox(height: 8),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: switch (_tab) {
                _StudioTab.source => _buildSourceTab(),
                _StudioTab.style => _buildStyleTab(),
                _StudioTab.text => _buildTextTab(),
                _StudioTab.draw => _buildDrawTab(),
                _StudioTab.motion => _buildMotionTab(),
                _StudioTab.audio => _buildAudioAndEmojiTab(),
                _StudioTab.emoji => _buildEmojiTab(),
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: StickerButton(
            label: _saving
                ? 'Création en cours…'
                : (isEditing
                    ? 'Enregistrer les modifications'
                    : (_videoFrames.length > 1 || _motion != StickerMotion.none
                        ? 'Ajouter le sticker animé'
                        : 'Ajouter au pack')),
            icon: Icons.check_rounded,
            loading: _saving,
            expanded: true,
            height: 54,
            onPressed: _saving ? null : _save,
          ),
        ),
      ),
    );
  }
}

/// Damier lavande doux pour visualiser la transparence.
class _CheckerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const cell = 14.0;
    final a = Paint()..color = const Color(0xFFFFFFFF);
    final b = Paint()..color = const Color(0xFFF1ECFF);
    for (var y = 0; y * cell < size.height; y++) {
      for (var x = 0; x * cell < size.width; x++) {
        canvas.drawRect(
          Rect.fromLTWH(x * cell, y * cell, cell, cell),
          (x + y).isEven ? a : b,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _QuickSourceCard extends StatelessWidget {
  const _QuickSourceCard({
    required this.icon,
    required this.label,
    required this.onTap,
    this.accent = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        width: 80,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: accent ? StikioColors.soleil : StikioColors.lavande,
          borderRadius: BorderRadius.circular(StikioRadius.lg),
          boxShadow: [
            BoxShadow(
              color: accent ? StikioColors.soleilDark : StikioColors.violet.withValues(alpha: 0.18),
              offset: const Offset(0, 3),
              blurRadius: 0,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 26,
              color: accent ? StikioColors.encre : StikioColors.violet,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: StikioTypography.bodyBold(context).copyWith(fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiUnavailable implements Exception {
  const _AiUnavailable();
}
