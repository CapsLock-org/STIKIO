import '../l10n/locale_controller.dart';

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../models/sticker_draft.dart';
import '../models/sticker_models.dart';
import '../services/ios_whatsapp.dart';
import '../services/media_import.dart';
import '../services/pack_store.dart';
import '../services/pack_validator.dart';
import '../services/sound_engine.dart';
import '../services/sound_library.dart';
import '../services/sound_waveform.dart';
import '../services/sticker_renderer.dart';
import '../services/webp_animator.dart';
import '../services/whatsapp_service.dart';
import '../theme/stikio_theme.dart';
import '../widgets/audio_trimmer.dart';
import '../widgets/crop_cut_dialog.dart';
import '../widgets/emoji_picker_sheet.dart';
import '../widgets/sound_browser.dart';
import '../widgets/sound_loading.dart';
import '../widgets/sound_sheet.dart';
import '../widgets/stikio_widgets.dart';
import '../widgets/tool_ui.dart';
import '../widgets/whatsapp_flow.dart';
import '../onboarding/onboarding.dart';
import '../onboarding/showcase_plan.dart';
import '../onboarding/stikio_showcase.dart';

/// Outils du studio, du plus utile au moins utile (comme l'éditeur de
/// stickers de WhatsApp : découpe, texte, son, emoji, dessin).
enum EditorTool {
  image(Icons.image_outlined),
  text(Icons.text_fields_rounded),
  sound(Icons.graphic_eq_rounded),
  emoji(Icons.emoji_emotions_outlined),
  draw(Icons.brush_outlined),
  effects(Icons.auto_awesome_outlined);

  const EditorTool(this.icon);
  final IconData icon;

  /// Outils proposés. Pas d'emojis sur iPhone : ils seraient dessinés dans le
  /// sticker avec la police d'Apple, ce que l'App Store refuse (règle 5.2.5).
  static List<EditorTool> get available => [
    for (final t in values)
      if (t != emoji || !IosWhatsApp.supported) t,
  ];

  String get label => switch (this) {
    image => tr.toolImage,
    text => tr.toolText,
    sound => tr.toolSound,
    emoji => tr.toolEmoji,
    draw => tr.toolDraw,
    effects => tr.toolEffects,
  };
}

/// Pinceau actif sur la toile.
enum _Brush { none, erase, restore, draw }

/// D'où vient le son attaché au sticker.
enum _SoundOrigin { video, record, library, fx, file }

/// « ×1 », « ×1,5 », « ×0,7 » : vitesse de la vidéo dans le sticker.
String formatSpeed(double speed) {
  final rounded = (speed * 10).round() / 10;
  if (rounded == rounded.roundToDouble()) return '×${rounded.round()}';
  return '×${rounded.toStringAsFixed(1).replaceAll('.', tr.localeName == 'fr' ? ',' : '.')}';
}

/// Ce que déplace le geste en cours.
enum _Drag { image, text, stamp, stroke }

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
    required this.sounds,
    required this.pack,
    this.editingSticker,
    this.source,
    this.initialSound,
    this.startWithText = false,
    this.startTool,
  });

  final PackStore store;
  final SoundLibrary sounds;

  /// Pack de destination du sticker.
  final StickerPack pack;
  final StickerItem? editingSticker;

  /// Média choisi avant le studio (galerie, caméra, vidéo coupée).
  final StickerSource? source;

  /// Son choisi avant le studio (onglet « Sons »).
  final PickedSound? initialSound;

  /// Sticker texte : commence par un mot à taper.
  final bool startWithText;
  final EditorTool? startTool;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen>
    with SingleTickerProviderStateMixin {
  static const double _panelHeight = 190;

  static const List<String> _quickWords = [
    'WOW',
    'MDR',
    'OUI',
    'NON',
    'GG',
    'BRAVO',
    'CHUT',
    'TOP !',
  ];

  static const List<String> _quickEmojis = [
    '😂',
    '🔥',
    '❤️',
    '😍',
    '👍',
    '💯',
    '✨',
    '😭',
    '🎉',
    '👀',
    '💀',
    '🙏',
    '😎',
    '💥',
    '👑',
  ];

  final TextEditingController _textCtrl = TextEditingController();
  final FocusNode _textFocus = FocusNode();
  final AudioPlayer _player = AudioPlayer();
  final AudioRecorder _recorder = AudioRecorder();

  ui.Image? _originalImage;
  ui.Image? _image;

  // Vidéo / GIF animé
  List<ui.Image> _videoFrames = [];
  List<ui.Image> _videoFramesOriginal = [];
  int _videoFrameIndex = 0;

  /// Durée d'une image à la vitesse réelle de la vidéo (ms), telle que coupée.
  int _videoBaseFrameMs = 100;

  /// Vitesse choisie (« Vitesse ») : 1 = vitesse réelle.
  double _videoSpeed = 1;
  Timer? _videoTimer;

  /// Horloge de l'aperçu : l'image affichée suit le temps écoulé.
  final Stopwatch _videoClock = Stopwatch();

  /// Vidéo importée pendant cette séance et passage gardé (« Couper »).
  VideoClip? _video;

  // Transformation de l'image
  double _scale = 1.0;
  double _startScale = 1.0;
  Offset _offset = Offset.zero;
  double _rotation = 0.0;
  double _startRotation = 0.0;
  bool _flipH = false;
  bool _flipV = false;
  bool _isDraggingCanvas = false;

  // Style
  StickerShape _shape = StickerShape.none;
  Color? _backgroundColor;
  double _outlineWidth = 0.0;
  Color _outlineColor = StikioColors.white;
  bool _hasShadow = false;
  StickerFilter _filter = StickerFilter.none;
  double _brightness = 0.0;
  double _contrast = 1.0;

  // Détourage / gomme / dessin
  double _bgTolerance = 0.18;
  bool _bgRemoved = false;
  bool _aiCut = false;
  bool _processingBg = false;
  String? _processingLabel;
  _Brush _brush = _Brush.none;
  bool get _eraserMode => _brush == _Brush.erase || _brush == _Brush.restore;
  double _eraserWidth = 28.0;
  double _drawWidth = 14.0;
  Color _brushColor = StikioColors.soleil;
  List<DoodleStroke> _eraserStrokes = [];
  List<DoodleStroke> _doodleStrokes = [];
  DoodleStroke? _activeStroke;

  // Calques
  List<EmojiStamp> _stamps = [];
  List<StickerTextLayer> _textLayers = [];
  String? _selectedLayerId;
  _Drag _drag = _Drag.image;
  double _layerStartScale = 1;
  double _layerStartRotation = 0;

  // Animation
  StickerMotion _motion = StickerMotion.none;
  int _motionFrameMs = 70;
  static const int _motionFrames = 16;
  late final AnimationController _motionCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1120),
  );

  /// Emojis WhatsApp du sticker modifié (gardés tels quels).
  final List<String> _emojis = [];

  // Son
  /// Son final (découpé + effets) enregistré avec le sticker.
  String? _audioPath;

  /// Son brut choisi (micro, fichier, vidéo, bruitage), avant traitement.
  String? _audioSrc;
  String? _initialAudioSrc;
  String _audioSrcLabel = '';
  SoundKind _audioKind = SoundKind.file;

  /// Id dans « Mes sons » (null : le son n'y est pas encore).
  String? _audioSavedId;

  /// Son de la vidéo importée, pour pouvoir y revenir.
  String? _videoAudioPath;

  /// Source du son attaché (puce active du panneau Son ; null : son du sticker).
  _SoundOrigin? _audioOrigin;
  SoundWaveform? _audioInfo;

  /// Passage pendant qu'on le règle au doigt : seul son texte se redessine, pas
  /// tout le studio.
  final ValueNotifier<int?> _liveTrimMs = ValueNotifier(null);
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

  bool _recording = false;
  bool _playingAudio = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;

  // Historique
  final List<_EditorSnapshot> _undoStack = [];

  /// L'image a été touchée depuis l'ouverture (même annulé ensuite). Sinon, un
  /// sticker existant garde son fichier : ajouter un son ne l'abîme pas.
  bool _imageTouched = false;

  /// Le fichier du sticker existant est accepté tel quel par WhatsApp.
  bool _fileFits = false;
  final List<_EditorSnapshot> _redoStack = [];

  // Interface
  EditorTool _tool = EditorTool.image;
  int _textTab = 0;
  bool _textAccentColor = false;
  int _fxTab = 0;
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
      if (mounted && _playingAudio) {
        setState(() => _playPosMs = p.inMilliseconds);
      }
    });
    _tool =
        widget.startTool ??
        (widget.startWithText
            ? EditorTool.text
            : (widget.initialSound != null
                  ? EditorTool.sound
                  : EditorTool.image));
    _init();
  }

  Future<void> _init() async {
    final existing = widget.editingSticker;
    if (existing != null) {
      _emojis.addAll(existing.emojis);
      final existingAudio = widget.store.audioOf(widget.pack, existing)?.path;
      if (existingAudio != null) {
        _initialAudioSrc = existingAudio;
        _loadExistingAudio(existingAudio);
      }
      final file = widget.store.fileOf(widget.pack, existing);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        _fileFits = PackValidator.imageFits(bytes);
        // Un sticker animé garde toutes ses images (sinon l'édition le figerait).
        final decoded = await StickerRenderer.decodeFrames(
          bytes,
          maxFrames: 60,
        );
        if (!mounted || decoded.frames.isEmpty) return;
        final keepAnimation =
            existing.isTrulyAnimated && decoded.frames.length > 1;
        setState(() {
          _originalImage = decoded.frames.first;
          _image = decoded.frames.first;
          if (keepAnimation) {
            _videoFrames = decoded.frames;
            _videoFramesOriginal = decoded.frames;
            _videoBaseFrameMs = decoded.frameDurationMs;
            _videoSpeed = 1;
          }
        });
        if (keepAnimation) _startVideoLoop();
      }
      await _applyInitialSound();
      return;
    }

    // Le son choisi dans « Sons » passe avant celui de la vidéo.
    await _applyInitialSound();
    final src = widget.source;
    if (src != null) await _applySource(src, record: false);
    if (!mounted) return;
    if (widget.startWithText) {
      _activateTypoMode('WOW', record: false);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _focusText(selectAll: true),
      );
    }
    if (src != null && src.isPhoto) await _toggleAiCutout(auto: true);
    _startGuide();
  }

  Future<void> _applyInitialSound() async {
    final sound = widget.initialSound;
    if (sound == null) return;
    await _setAudioSource(
      sound.path,
      label: sound.label,
      kind: sound.kind,
      savedId: sound.savedId,
      keepAll: true,
      startMs: sound.startMs,
      durationMs: sound.durationMs,
    );
  }

  /// Premier passage dans le studio : Image, Texte, Son, puis Ajouter.
  /// Après le détourage automatique, pour ne pas le masquer.
  void _startGuide() {
    if (!mounted || widget.editingSticker != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Onboarding.start(Guide.editor, ShowcasePlan.editor());
    });
  }

  /// Bulle du guide sur un outil de la barre (Image, Texte, Son).
  Widget _guidedTool(int index, Widget button) {
    final (key, copy) = switch (EditorTool.available[index]) {
      EditorTool.image => (ShowcasePlan.editorImage, ShowcaseCopy.editorImage),
      EditorTool.text => (ShowcasePlan.editorText, ShowcaseCopy.editorText),
      EditorTool.sound => (ShowcasePlan.editorSound, ShowcaseCopy.editorSound),
      _ => (null, null),
    };
    if (key == null || copy == null) return button;
    return StikioShowcase(
      showcaseKey: key,
      title: copy.title,
      description: copy.body,
      targetPadding: EdgeInsets.zero,
      targetRadius: StikioRadius.md,
      child: button,
    );
  }

  @override
  void dispose() {
    unawaited(MediaImport.discardPicked(_video?.path));
    _motionCtrl.dispose();
    _videoTimer?.cancel();
    _recordTimer?.cancel();
    _posSub?.cancel();
    _audioInfo?.removeListener(_onWaveform);
    _liveTrimMs.dispose();
    _textCtrl.dispose();
    _textFocus.dispose();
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

  // ---------------------------------------------------------------- historique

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
    _imageTouched = true;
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
      if (_selectedLayerId != null &&
          !_stamps.any((x) => x.id == _selectedLayerId) &&
          !_textLayers.any((x) => x.id == _selectedLayerId)) {
        _selectedLayerId = null;
      }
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
  }) => StickerPainter(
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

  // --------------------------------------------------------------- outils

  void _selectTool(EditorTool t) {
    if (t != EditorTool.text) _textFocus.unfocus();
    setState(() {
      _tool = t;
      _brush = switch (t) {
        EditorTool.draw => _Brush.draw,
        EditorTool.image => _eraserMode ? _brush : _Brush.none,
        _ => _Brush.none,
      };
      if (t == EditorTool.text) {
        if (!_textLayers.any((l) => l.id == _selectedLayerId)) {
          _selectedLayerId = _textLayers.isEmpty ? null : _textLayers.last.id;
        }
        _syncTextController();
      } else if (t == EditorTool.emoji) {
        if (!_stamps.any((s) => s.id == _selectedLayerId)) {
          _selectedLayerId = null;
        }
      } else {
        _selectedLayerId = null;
      }
    });
  }

  // ------------------------------------------------------------- image

  void _stopVideoLoop() {
    _videoTimer?.cancel();
    _videoTimer = null;
    _videoClock.stop();
  }

  /// Durée d'une image dans le sticker : vitesse réelle ÷ vitesse choisie,
  /// juste sous les 10 s d'animation acceptées par WhatsApp.
  int get _videoFrameMs {
    final maxMs = math.max(
      20,
      PackValidator.targetAnimationMs ~/ math.max(1, _videoFrames.length),
    );
    return (_videoBaseFrameMs / _videoSpeed).round().clamp(20, maxMs);
  }

  void _startVideoLoop() {
    _stopVideoLoop();
    final count = _videoFrames.length;
    if (count <= 1) return;
    final frameMs = _videoFrameMs;
    final first = _videoFrameIndex % count;
    _videoClock
      ..reset()
      ..start();
    // L'image affichée découle du temps écoulé : si le téléphone peine à
    // suivre, l'aperçu saute des images au lieu de ralentir (même vitesse
    // que le sticker enregistré).
    _videoTimer = Timer.periodic(Duration(milliseconds: frameMs), (_) {
      if (!mounted || _videoFrames.length != count) return;
      final i = (first + _videoClock.elapsedMilliseconds ~/ frameMs) % count;
      if (i == _videoFrameIndex) return;
      setState(() {
        _videoFrameIndex = i;
        _image = _videoFrames[i];
      });
    });
  }

  /// Nouveau média (photo, vidéo coupée, GIF) à la place de l'image actuelle.
  Future<void> _applySource(StickerSource src, {bool record = true}) async {
    if (record) _pushHistory();
    _stopVideoLoop();
    final animated = src.animated;
    final previous = _video;
    if (previous != null && previous.path != src.video?.path) {
      unawaited(MediaImport.discardPicked(previous.path));
    }
    setState(() {
      _video = src.video;
      _videoFrames = animated ? src.frames : [];
      _videoFramesOriginal = _videoFrames;
      _videoBaseFrameMs = animated ? src.frameDurationMs : 100;
      _videoSpeed = 1;
      _videoFrameIndex = 0;
      _originalImage = src.frames.first;
      _image = src.frames.first;
      _bgRemoved = false;
      _aiCut = false;
      _scale = 1.0;
      _offset = Offset.zero;
      _rotation = 0.0;
      _flipH = false;
      _flipV = false;
      _eraserStrokes = [];
      if (_eraserMode) _brush = _Brush.none;
    });
    if (animated) _startVideoLoop();
    final videoAudio = src.audioPath;
    if (videoAudio != null) {
      _videoAudioPath = videoAudio;
      // Le son de la vidéo ne remplace qu'un autre son de vidéo.
      if (_audioSrc == null || _audioKind == SoundKind.video) {
        await _setAudioSource(
          videoAudio,
          label: tr.videoSound,
          kind: SoundKind.video,
          keepAll: true,
        );
      }
    }
  }

  Future<void> _pickMedia({bool camera = false, bool videoOnly = false}) async {
    try {
      final src = camera
          ? await MediaImport.fromCamera()
          : videoOnly
          ? await MediaImport.fromVideoGallery(context)
          : await MediaImport.fromGallery(context);
      if (src == null || !mounted) return;
      await _applySource(src);
      if (src.isPhoto) await _toggleAiCutout(auto: true);
    } on UnsupportedError {
      _snack(tr.videoAndroidOnly);
    } catch (e) {
      _snack(tr.cannotOpenFileWith('$e'), isError: true);
    }
  }

  /// Rouvre « Couper » sur le passage actuel : seules les images (et le son
  /// s'il vient de la vidéo) changent ; cadrage, textes, emojis et effets restent.
  Future<void> _retrimVideo() async {
    final clip = _video;
    if (clip == null || _processingBg || _saving) return;
    if (!File(clip.path).existsSync()) {
      setState(() => _video = null);
      _snack(tr.videoNotFound, isError: true);
      return;
    }
    final wasCut = _aiCut;
    final videoSound = _audioSrc != null && _audioKind == SoundKind.video;
    _stopVideoLoop();
    await _stopPreview();
    if (!mounted) return;
    StickerSource? result;
    try {
      result = await MediaImport.retrim(context, clip);
    } catch (e) {
      _snack(tr.cannotOpenVideo('$e'), isError: true);
    }
    if (!mounted) return;
    final src = result;
    if (src == null) {
      if (_videoFrames.length > 1) _startVideoLoop();
      return;
    }
    final animated = src.animated;
    setState(() {
      _video = src.video;
      _videoFrames = animated ? src.frames : [];
      _videoFramesOriginal = _videoFrames;
      _videoBaseFrameMs = animated ? src.frameDurationMs : 100;
      _videoSpeed = 1;
      _videoFrameIndex = 0;
      _originalImage = src.frames.first;
      _image = src.frames.first;
      _aiCut = false;
      _bgRemoved = false;
    });
    if (animated) _startVideoLoop();
    _videoAudioPath = src.audioPath;
    if (videoSound) {
      final voice = _voice;
      final audio = src.audioPath;
      if (audio == null) {
        _removeAudio();
      } else {
        await _setAudioSource(
          audio,
          label: tr.videoSound,
          kind: SoundKind.video,
          keepAll: true,
        );
        if (mounted && voice != VoiceEffect.none) {
          _changeAudio(() => _voice = voice);
        }
      }
    }
    // Le détourage est refait sur les nouvelles images, sans toucher au cadrage.
    if (wasCut && mounted) await _toggleAiCutout(auto: true, fit: false);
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
        _applyStickerLookIfNeeded();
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
  /// d'une vidéo / d'un GIF. [auto] : lancé à l'import d'une photo, sans
  /// message si l'appareil ne sait pas faire.
  Future<void> _toggleAiCutout({bool auto = false, bool fit = true}) async {
    final orig = _originalImage;
    if (orig == null || _processingBg || !WhatsAppService.canCutOut) return;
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
    if (!auto) _pushHistory();
    setState(() {
      _processingBg = true;
      _processingLabel = tr.cutoutProgress;
      if (_eraserMode) _brush = _Brush.none;
    });
    try {
      if (_videoFramesOriginal.length > 1) {
        final out = <ui.Image>[];
        for (var i = 0; i < _videoFramesOriginal.length; i++) {
          if (mounted) {
            setState(
              () => _processingLabel = tr.cutoutProgressN(
                i + 1,
                _videoFramesOriginal.length,
              ),
            );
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
        if (fit) await _autoFitToSubject(out.first);
      } else {
        final cut = await StickerRenderer.removeBackgroundAI(orig, crop: false);
        if (cut == null) throw const _AiUnavailable();
        if (!mounted || _originalImage != orig) return;
        setState(() {
          _image = cut;
          _aiCut = true;
          _bgRemoved = false;
          _eraserStrokes = [];
          _applyStickerLookIfNeeded();
        });
        if (fit) await _autoFitToSubject(cut);
      }
    } on _AiUnavailable {
      if (!auto) {
        _snack(tr.cutoutUnavailable, isError: true);
      }
    } catch (e) {
      if (!auto) _snack(tr.cutoutFailed('$e'), isError: true);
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
    _imageTouched = true;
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
          _applyStickerLookIfNeeded();
        });
      }
    } catch (e) {
      _snack(tr.cutoutFailed('$e'), isError: true);
    } finally {
      if (mounted) setState(() => _processingBg = false);
    }
  }

  // ------------------------------------------------------------- texte

  void _activateTypoMode(
    String word, {
    Color bg = StikioColors.violet,
    Color textCol = StikioColors.white,
    bool record = true,
  }) {
    if (record) _pushHistory();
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

  StickerTextLayer? get _activeTextLayer {
    for (final l in _textLayers) {
      if (l.id == _selectedLayerId) return l;
    }
    return _textLayers.isNotEmpty ? _textLayers.last : null;
  }

  EmojiStamp? get _selectedStamp {
    for (final s in _stamps) {
      if (s.id == _selectedLayerId) return s;
    }
    return null;
  }

  void _syncTextController() {
    final next = _activeTextLayer?.text ?? '';
    if (_textCtrl.text != next) {
      _textCtrl.text = next;
      _textCtrl.selection = TextSelection.collapsed(offset: next.length);
    }
  }

  void _focusText({bool selectAll = false}) {
    if (!mounted) return;
    _textFocus.requestFocus();
    if (selectAll) {
      _textCtrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _textCtrl.text.length,
      );
    }
  }

  void _addTextLayer([String initial = '']) {
    _pushHistory();
    final id = 'txt_${DateTime.now().millisecondsSinceEpoch}';
    final layer = StickerTextLayer(
      id: id,
      text: initial.isEmpty ? tr.textDefault : initial,
      // 1er texte sous le sujet, façon mème ; les suivants au centre.
      offset: _textLayers.isEmpty && _image != null
          ? const Offset(0, 0.3)
          : Offset.zero,
    );
    setState(() {
      _textLayers.add(layer);
      _selectedLayerId = id;
      _brush = _Brush.none;
      _syncTextController();
    });
    if (initial.isEmpty) _focusText(selectAll: true);
  }

  /// Mot tout prêt : sticker texte si la toile est vide, sinon un calque.
  void _addQuickText(String word, int index) {
    final blank =
        _image == null &&
        _backgroundColor == null &&
        _textLayers.isEmpty &&
        _stamps.isEmpty &&
        _doodleStrokes.isEmpty;
    if (blank) {
      _activateTypoMode(
        word,
        bg: index.isEven ? StikioColors.violet : StikioColors.soleil,
        textCol: index.isEven ? StikioColors.white : StikioColors.encre,
      );
    } else {
      _addTextLayer(word);
    }
  }

  void _deleteSelectedLayer() {
    final id = _tool == EditorTool.text
        ? _activeTextLayer?.id
        : _selectedLayerId;
    if (id == null) return;
    _pushHistory();
    setState(() {
      _textLayers.removeWhere((l) => l.id == id);
      _stamps.removeWhere((s) => s.id == id);
      _selectedLayerId = _tool == EditorTool.text && _textLayers.isNotEmpty
          ? _textLayers.last.id
          : null;
      _syncTextController();
    });
  }

  void _addStamp(String emoji) {
    _pushHistory();
    final id = 'stp_${DateTime.now().millisecondsSinceEpoch}';
    // Chaque nouveau tampon prend une place libre pour ne pas cacher le précédent.
    const spots = [
      Offset.zero,
      Offset(-0.24, -0.24),
      Offset(0.24, -0.24),
      Offset(-0.24, 0.24),
      Offset(0.24, 0.24),
    ];
    final stamp = EmojiStamp(
      id: id,
      emoji: emoji,
      offset: spots[_stamps.length % spots.length],
      scale: 1.1,
    );
    setState(() {
      _stamps.add(stamp);
      _selectedLayerId = id;
    });
  }

  Future<void> _pickAnyEmoji() async {
    final e = await showSingleEmojiPicker(context);
    if (e != null && mounted) _addStamp(e);
  }

  // --------------------------------------------------------- animation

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
    final frames = _videoFrames.length > 1
        ? _videoFrames.length
        : _motionFrames;
    final frameMs = _videoFrames.length > 1 ? _videoFrameMs : _motionFrameMs;
    _motionCtrl
      ..duration = Duration(milliseconds: (frames * frameMs).clamp(300, 10000))
      ..repeat();
  }

  // --------------------------------------------------------------- son

  Future<void> _startRecording() async {
    try {
      if (!await _recorder.hasPermission()) {
        _snack(tr.allowMicShort, isError: true);
        return;
      }
      await _stopPreview();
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
        if (_recordSeconds >= kMaxRecordSeconds) _stopRecording();
      });
      setState(() => _recording = true);
    } catch (e) {
      _snack(tr.recordFailed('$e'), isError: true);
    }
  }

  Future<void> _stopRecording() async {
    _recordTimer?.cancel();
    if (!_recording) return;
    final path = await _recorder.stop();
    if (!mounted) return;
    setState(() => _recording = false);
    if (path != null) {
      await _adoptNewSound(
        path,
        kind: SoundKind.voice,
        fallbackMs: _recordSeconds * 1000,
      );
    }
  }

  /// Garde le son dans « Mes sons » puis l'attache au sticker.
  Future<void> _adoptNewSound(
    String path, {
    required SoundKind kind,
    String? name,
    int fallbackMs = 0,
  }) async {
    try {
      final info = await SoundWaveform.open(path);
      if (SoundEngine.supported && info == null) {
        _snack(tr.soundUnreadable, isError: true);
        return;
      }
      final s = await widget.sounds.add(
        path,
        kind: kind,
        name: name,
        durationMs: info?.durationMs ?? fallbackMs,
      );
      await _setAudioSource(
        widget.sounds.fileOf(s).path,
        label: s.name,
        kind: kind,
        savedId: s.id,
        keepAll: kind == SoundKind.voice,
        origin: kind == SoundKind.voice
            ? _SoundOrigin.record
            : _SoundOrigin.file,
      );
    } catch (e) {
      _snack(tr.soundKeepFailed('$e'), isError: true);
    }
  }

  Future<void> _importAudio() async {
    await _stopPreview();
    if (!mounted) return;
    try {
      final r = await importSound(context, library: widget.sounds);
      if (r == null || !mounted) return;
      final error = r.error;
      if (error != null) return _snack(error, isError: true);
      final p = r.picked;
      if (p == null) {
        if (r.sound != null) _snack(tr.addedToMySounds(r.sound!.name));
        return;
      }
      await _usePicked(p, _SoundOrigin.file);
    } catch (e) {
      _snack(tr.soundKeepFailed('$e'), isError: true);
    }
  }

  Future<void> _usePicked(PickedSound p, _SoundOrigin origin) =>
      _setAudioSource(
        p.path,
        label: p.label,
        kind: p.kind,
        savedId: p.savedId,
        keepAll: p.kind != SoundKind.file,
        startMs: p.startMs,
        durationMs: p.durationMs,
        origin: origin,
      );

  Future<void> _pickFromLibrary(int tab) async {
    await _stopPreview();
    if (!mounted) return;
    final p = await showSoundPicker(
      context,
      library: widget.sounds,
      initialTab: tab,
    );
    if (p == null || !mounted) return;
    await _usePicked(
      p,
      p.savedId != null ? _SoundOrigin.library : _SoundOrigin.fx,
    );
  }

  /// Revient au son de la vidéo importée (tout le passage).
  Future<void> _useVideoSound() async {
    final path = _videoAudioPath;
    if (path == null || (_audioSrc == path && _audioKind == SoundKind.video)) {
      return;
    }
    await _setAudioSource(
      path,
      label: tr.videoSound,
      kind: SoundKind.video,
      keepAll: true,
    );
  }

  Future<void> _keepSound() async {
    final src = _audioSrc;
    if (src == null) return;
    try {
      final s = await widget.sounds.add(
        src,
        kind: _audioKind,
        name: _audioKind == SoundKind.fx ? _audioSrcLabel : null,
        durationMs: _audioInfo?.durationMs ?? 0,
      );
      if (!mounted) return;
      setState(() {
        _audioSavedId = s.id;
        _audioSrcLabel = s.name;
      });
      HapticFeedback.mediumImpact();
      _snack(tr.addedToMySounds(s.name));
    } catch (e) {
      _snack(tr.soundKeepFailed('$e'), isError: true);
    }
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
  /// ([keepAll] : tout garder jusqu'à 10 s, sinon les 5 premières secondes),
  /// sauf si le passage est déjà choisi ([startMs], [durationMs]).
  Future<void> _setAudioSource(
    String path, {
    required String label,
    required SoundKind kind,
    String? savedId,
    bool keepAll = false,
    int? startMs,
    int? durationMs,
    _SoundOrigin? origin,
  }) async {
    await _stopPreview();
    if (!mounted) return;
    setState(() {
      _audioSrc = path;
      _audioSrcLabel = label;
      _audioKind = kind;
      _audioSavedId = savedId;
      _audioOrigin =
          origin ??
          switch (kind) {
            SoundKind.video => _SoundOrigin.video,
            _ when savedId != null => _SoundOrigin.library,
            SoundKind.fx => _SoundOrigin.fx,
            SoundKind.voice => _SoundOrigin.record,
            SoundKind.file => _SoundOrigin.file,
          };
      _audioPath = path;
      _setWaveform(null);
      _trimStartMs = startMs ?? 0;
      _trimDurMs =
          durationMs ??
          (keepAll ? SoundEngine.maxSoundMs : SoundEngine.recommendedSoundMs);
      _voice = VoiceEffect.none;
      _audioDirty = SoundEngine.supported;
    });
    final info = await SoundWaveform.open(path);
    if (!mounted || _audioSrc != path) return;
    if (SoundEngine.supported && info == null) {
      setState(() {
        _audioSrc = null;
        _audioPath = null;
        _audioDirty = false;
      });
      _snack(tr.soundUnreadable, isError: true);
      return;
    }
    setState(() {
      _setWaveform(info);
      if (info != null) _fitTrim(info.durationMs);
    });
    final saved = widget.sounds.byId(savedId);
    if (saved != null && info != null) {
      unawaited(widget.sounds.setDuration(saved, info.durationMs));
    }
  }

  void _setWaveform(SoundWaveform? wave) {
    _audioInfo?.removeListener(_onWaveform);
    _audioInfo = wave?..addListener(_onWaveform);
  }

  /// Une chanson s'affiche par morceaux, et sa durée peut se préciser.
  void _onWaveform() {
    if (mounted) setState(() => _fitTrim(_audioInfo!.durationMs));
  }

  void _fitTrim(int total) {
    _trimDurMs = math.min(_trimDurMs, total);
    _trimStartMs = math.min(_trimStartMs, total - _trimDurMs);
  }

  /// Son déjà enregistré avec le sticker modifié : rien à retraiter tant
  /// qu'on ne touche pas aux réglages.
  Future<void> _loadExistingAudio(String path) async {
    _audioSrc = path;
    _audioPath = path;
    _audioSrcLabel = tr.stickerSound;
    _audioKind = SoundKind.file;
    _audioOrigin = null;
    final info = await SoundWaveform.open(path);
    if (!mounted || _audioSrc != path || info == null) return;
    setState(() {
      _setWaveform(info);
      _trimDurMs = math.min(info.durationMs, SoundEngine.maxSoundMs);
    });
  }

  void _removeAudio() {
    _player.stop();
    setState(() {
      _audioSrc = null;
      _audioPath = null;
      _setWaveform(null);
      _audioSavedId = null;
      _audioOrigin = null;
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
      _snack(tr.soundProcessFailed(e.message ?? e.code), isError: true);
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
    try {
      await _player.stop();
      await _player.play(DeviceFileSource(p));
    } catch (e) {
      debugPrint('Lecture du son impossible : $e');
      if (mounted) _snack(tr.soundUnreadable, isError: true);
      return;
    }
    if (!mounted) return;
    // Images et son repartent ensemble : on juge la synchro comme dans WhatsApp.
    final restartVideo = _videoFrames.length > 1 && _videoTimer != null;
    setState(() {
      _playingAudio = true;
      _playPosMs = 0;
      if (restartVideo) {
        _videoFrameIndex = 0;
        _image = _videoFrames.first;
      }
    });
    if (restartVideo) _startVideoLoop();
  }

  // ---------------------------------------------------------- enregistrement

  bool get _hasVisualContent =>
      _image != null ||
      _backgroundColor != null ||
      _doodleStrokes.isNotEmpty ||
      _stamps.isNotEmpty ||
      _textLayers.any((t) => t.text.trim().isNotEmpty);

  bool get _isAnimated =>
      _videoFrames.length > 1 || _motion != StickerMotion.none;

  /// Quitter sans enregistrer perdrait quelque chose.
  bool get _hasUnsavedWork => widget.editingSticker == null
      ? _hasVisualContent || _audioSrc != null
      : _undoStack.isNotEmpty || _audioSrc != _initialAudioSrc || _audioDirty;

  Future<void> _save() async {
    if (!_hasVisualContent) return;
    if (_recording) await _stopRecording();
    _textFocus.unfocus();

    final hasVideo = _videoFrames.length > 1;
    final isAnimated = _isAnimated;

    // WhatsApp refuse les packs mixtes : prévenir avant de convertir le pack.
    final staticOthers = widget.pack.stickers
        .where((s) => s.id != widget.editingSticker?.id && !s.isTrulyAnimated)
        .length;
    final othersAnimated = widget.pack.stickers.any(
      (s) => s.id != widget.editingSticker?.id && s.isTrulyAnimated,
    );
    if (isAnimated && staticOthers > 0 && !othersAnimated) {
      if (!mounted) return;
      final go = await confirmAnimatedPack(
        context,
        staticCount: staticOthers,
        packName: widget.pack.name,
      );
      if (!go) return;
    }

    await _stopPreview();
    setState(() {
      _saving = true;
      _selectedLayerId = null;
    });
    _stopVideoLoop();
    try {
      // Son final : découpé, avec effets, ≤ 10 s (repli sur le son brut).
      final audioToSave = _audioSrc == null
          ? null
          : (await _renderAudio() ?? _audioSrc);

      final existing = widget.editingSticker;
      final keepFile = existing != null && _fileFits && !_imageTouched;

      // Polices des textes chargées avant le rendu (sinon police de secours).
      if (!keepFile) await GoogleFonts.pendingFonts();

      final Uint8List? webp;
      if (keepFile) {
        webp = null; // seul le son ou les emojis changent
      } else if (isAnimated) {
        final frameCount = hasVideo ? _videoFrames.length : _motionFrames;
        final frameMs = hasVideo ? _videoFrameMs : _motionFrameMs;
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
        webp = await StickerRenderer.renderWebp(
          _painter(forExport: true, motionT: 0),
        );
      }

      final label = _textLayers
          .map((e) => e.text.trim())
          .where((e) => e.isNotEmpty)
          .join(' ');
      final emojisToSave = _emojis.isEmpty
          ? const ['✨']
          : List<String>.from(_emojis);

      final String savedId;
      if (existing != null) {
        await widget.store.updateSticker(
          widget.pack,
          existing,
          webp: webp,
          emojis: emojisToSave,
          label: keepFile ? null : label,
          audioSourcePath: audioToSave,
          removeAudio: audioToSave == null,
          animated: keepFile ? null : isAnimated,
        );
        savedId = existing.id;
      } else {
        final added = await widget.store.addSticker(
          widget.pack,
          webp: webp!,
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
      _snack(tr.createError('$e'), isError: true);
      if (_videoFrames.length > 1) _startVideoLoop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          widget.editingSticker == null
              ? ctx.l.discardSticker
              : ctx.l.discardChanges,
          style: StikioTypography.title(ctx),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.l.continueLabel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              ctx.l.discard,
              style: const TextStyle(color: StikioColors.erreur),
            ),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  // ------------------------------------------------------------- gestes

  /// Calque sous le doigt (textes au-dessus des emojis), ou null.
  String? _layerAt(Offset p, double side) {
    Offset centerOf(Offset o) =>
        Offset(side / 2 + o.dx * side, side / 2 + o.dy * side);
    for (final l in _textLayers.reversed) {
      final t = l.text.trim();
      if (t.isEmpty) continue;
      final fs = side * 0.12 * l.scale;
      final c = centerOf(l.offset);
      final halfW = math.min(
        side * 0.46,
        math.max(fs * 0.8, t.length * fs * 0.32),
      );
      if ((p.dx - c.dx).abs() <= halfW && (p.dy - c.dy).abs() <= fs * 0.8) {
        return l.id;
      }
    }
    for (final s in _stamps.reversed) {
      final fs = side * 0.18 * s.scale;
      if ((p - centerOf(s.offset)).distance <= fs * 0.75) return s.id;
    }
    return null;
  }

  void _onCanvasTap(TapUpDetails d, double side) {
    if (_brush != _Brush.none) return;
    final id = _layerAt(d.localPosition, side);
    if (id == null) {
      if (_selectedLayerId != null) setState(() => _selectedLayerId = null);
      return;
    }
    final isText = _textLayers.any((l) => l.id == id);
    _selectTool(isText ? EditorTool.text : EditorTool.emoji);
    setState(() {
      _selectedLayerId = id;
      _syncTextController();
    });
  }

  Offset _norm(Offset p, double side) =>
      Offset((p.dx / side).clamp(0.0, 1.0), (p.dy / side).clamp(0.0, 1.0));

  void _onCanvasScaleStart(ScaleStartDetails d, double side) {
    if (_brush != _Brush.none) {
      _pushHistory();
      _drag = _Drag.stroke;
      _activeStroke = DoodleStroke(
        points: [_norm(d.localFocalPoint, side)],
        color: _brushColor,
        width: _eraserMode ? _eraserWidth : _drawWidth,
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
    final text = _tool == EditorTool.text ? _activeTextLayer : null;
    final stamp = _tool == EditorTool.emoji ? _selectedStamp : null;
    if (text != null) {
      _drag = _Drag.text;
      _layerStartScale = text.scale;
      _layerStartRotation = text.rotation;
    } else if (stamp != null) {
      _drag = _Drag.stamp;
      _layerStartScale = stamp.scale;
      _layerStartRotation = stamp.rotation;
    } else {
      _drag = _Drag.image;
      _startScale = _scale;
      _startRotation = _rotation;
      setState(() => _isDraggingCanvas = true);
    }
  }

  void _onCanvasScaleUpdate(ScaleUpdateDetails d, double side) {
    switch (_drag) {
      case _Drag.stroke:
        final s = _activeStroke;
        if (s != null) {
          setState(() => s.points.add(_norm(d.localFocalPoint, side)));
        }
      case _Drag.text:
        final l = _activeTextLayer;
        if (l == null) return;
        setState(() {
          l.offset += d.focalPointDelta / side;
          if (d.pointerCount >= 2) {
            l.scale = (_layerStartScale * d.scale).clamp(0.4, 3.5);
            l.rotation = _layerStartRotation + d.rotation;
          }
        });
      case _Drag.stamp:
        final s = _selectedStamp;
        if (s == null) return;
        setState(() {
          s.offset += d.focalPointDelta / side;
          if (d.pointerCount >= 2) {
            s.scale = (_layerStartScale * d.scale).clamp(0.4, 4.0);
            s.rotation = _layerStartRotation + d.rotation;
          }
        });
      case _Drag.image:
        setState(() {
          _scale = (_startScale * d.scale).clamp(0.2, 6.0).toDouble();
          if (d.pointerCount >= 2) _rotation = _startRotation + d.rotation;
          _offset += d.focalPointDelta / side;
        });
    }
  }

  void _onCanvasScaleEnd(ScaleEndDetails _) {
    _activeStroke = null;
    if (_isDraggingCanvas) setState(() => _isDraggingCanvas = false);
  }

  // --------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: !_hasUnsavedWork || _saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: AbsorbPointer(
            absorbing: _saving,
            child: Column(
              children: [
                _buildTopBar(),
                Expanded(child: _buildCanvasArea()),
                _buildPanel(),
                if (!keyboard) _buildToolBar(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    final isEditing = widget.editingSticker != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 12, 2),
      child: Row(
        children: [
          IconButton(
            tooltip: context.l.close,
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.maybePop(context),
          ),
          IconButton(
            tooltip: context.l.undo,
            icon: const Icon(Icons.undo_rounded),
            onPressed: _undoStack.isEmpty ? null : _undo,
          ),
          IconButton(
            tooltip: context.l.redo,
            icon: const Icon(Icons.redo_rounded),
            onPressed: _redoStack.isEmpty ? null : _redo,
          ),
          const Spacer(),
          StikioShowcase(
            showcaseKey: ShowcasePlan.editorSave,
            title: ShowcaseCopy.editorSave.title,
            description: ShowcaseCopy.editorSave.body,
            nextLabel: context.l.gotIt,
            // Toucher « Ajouter » pendant le guide enregistre vraiment.
            onTargetTap: () {
              if (!_saving && _hasVisualContent) _save();
            },
            child: StickerButton(
              label: isEditing ? context.l.save : context.l.add,
              icon: Icons.check_rounded,
              height: 44,
              loading: _saving,
              onPressed: _saving || !_hasVisualContent ? null : _save,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCanvasArea() {
    return LayoutBuilder(
      builder: (context, c) {
        final side = math.max(0.0, math.min(c.maxWidth - 24, c.maxHeight - 16));
        return Center(
          child: SizedBox(width: side, height: side, child: _buildCanvas(side)),
        );
      },
    );
  }

  Widget _buildCanvas(double side) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(StikioRadius.lg),
        boxShadow: [
          BoxShadow(
            color: StikioColors.violet.withValues(alpha: 0.10),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(StikioRadius.lg),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _CheckerPainter()),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _onCanvasTap(d, side),
              onScaleStart: (d) => _onCanvasScaleStart(d, side),
              onScaleUpdate: (d) => _onCanvasScaleUpdate(d, side),
              onScaleEnd: _onCanvasScaleEnd,
              child: AnimatedBuilder(
                animation: _motionCtrl,
                builder: (_, _) => CustomPaint(painter: _painter()),
              ),
            ),
            if (!_hasVisualContent && !_processingBg)
              Center(
                child: ToolTile(
                  label: context.l.srcGallery,
                  icon: Icons.add_photo_alternate_rounded,
                  tone: ToolTone.accent,
                  onTap: _pickMedia,
                ),
              ),
            if (_processingBg)
              Container(
                color: StikioColors.encre.withValues(alpha: 0.42),
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: StikioColors.soleil),
                    const SizedBox(height: 12),
                    Text(
                      _processingLabel ?? context.l.cutoutProgress,
                      style: StikioTypography.bodyBold(
                        context,
                        color: StikioColors.white,
                      ),
                    ),
                  ],
                ),
              ),
            if (_audioSrc != null && _tool != EditorTool.sound)
              Positioned(
                left: 8,
                top: 8,
                child: _CanvasBadge(
                  label: _audioInfo == null
                      ? context.l.toolSound
                      : formatSoundMs(
                          math.min(_trimDurMs, _audioInfo!.durationMs),
                        ),
                  onTap: () => _selectTool(EditorTool.sound),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPanel() {
    final Widget content = switch (_tool) {
      EditorTool.image => _buildImagePanel(),
      EditorTool.text => _buildTextPanel(),
      EditorTool.sound => _buildSoundPanel(),
      EditorTool.emoji => _buildEmojiPanel(),
      EditorTool.draw => _buildDrawPanel(),
      EditorTool.effects => _buildEffectsPanel(),
    };
    return Container(
      height: _panelHeight,
      width: double.infinity,
      decoration: BoxDecoration(
        color: StikioColors.white,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(StikioRadius.xl),
        ),
        boxShadow: [
          BoxShadow(
            color: StikioColors.violet.withValues(alpha: 0.07),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 160),
        child: KeyedSubtree(
          key: ValueKey(_tool),
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: content,
          ),
        ),
      ),
    );
  }

  Widget _buildToolBar() {
    return Container(
      decoration: const BoxDecoration(
        color: StikioColors.white,
        border: Border(top: BorderSide(color: StikioColors.lavande)),
      ),
      child: SafeArea(
        top: false,
        child: EditorToolBar(
          items: [
            for (final t in EditorTool.available)
              ToolBarItem(
                icon: t.icon,
                label: t.label,
                dot:
                    (t == EditorTool.sound && _audioSrc != null) ||
                    (t == EditorTool.effects && _motion != StickerMotion.none),
              ),
          ],
          selected: EditorTool.available.indexOf(_tool),
          onSelect: (i) => _selectTool(EditorTool.available[i]),
          wrapItem: _guidedTool,
        ),
      ),
    );
  }

  // ------------------------------------------------------------ Image

  Widget _buildImagePanel() {
    if (_image == null) {
      return ToolRow(
        children: [
          ToolTile(
            label: context.l.srcGallery,
            icon: Icons.photo_library_rounded,
            onTap: _pickMedia,
          ),
          ToolTile(
            label: context.l.srcVideo,
            icon: Icons.video_library_rounded,
            onTap: () => _pickMedia(videoOnly: true),
          ),
          ToolTile(
            label: context.l.srcCamera,
            icon: Icons.photo_camera_rounded,
            onTap: () => _pickMedia(camera: true),
          ),
        ],
      );
    }
    final still = _videoFrames.length <= 1;
    final aiBusy = _processingBg && _processingLabel != null;
    return Column(
      children: [
        ToolRow(
          children: [
            if (_video != null)
              ToolTile(
                label: context.l.cut,
                icon: Icons.content_cut_rounded,
                tone: ToolTone.accent,
                onTap: _processingBg ? null : _retrimVideo,
              ),
            if (WhatsAppService.canCutOut)
              ToolTile(
                label: context.l.toolCutout,
                icon: Icons.auto_awesome_rounded,
                active: _aiCut,
                busy: aiBusy,
                onTap: _processingBg ? null : _toggleAiCutout,
              ),
            if (still) ...[
              ToolTile(
                label: context.l.toolEraser,
                icon: Icons.cleaning_services_rounded,
                active: _brush == _Brush.erase,
                onTap: () => setState(() {
                  _brush = _brush == _Brush.erase ? _Brush.none : _Brush.erase;
                }),
              ),
              ToolTile(
                label: context.l.toolRestore,
                icon: Icons.healing_rounded,
                active: _brush == _Brush.restore,
                onTap: () => setState(() {
                  _brush = _brush == _Brush.restore
                      ? _Brush.none
                      : _Brush.restore;
                }),
              ),
              ToolTile(
                label: context.l.toolSolid,
                icon: Icons.format_color_reset_rounded,
                active: _bgRemoved,
                busy: _processingBg && _processingLabel == null,
                onTap: _processingBg ? null : _toggleMagicBgRemoval,
              ),
              ToolTile(
                label: context.l.toolCrop,
                icon: Icons.crop_rounded,
                onTap: _openCropCut,
              ),
            ],
            ToolTile(
              label: context.l.toolRotate,
              icon: Icons.rotate_90_degrees_cw_rounded,
              onTap: () {
                _pushHistory();
                setState(() => _rotation += math.pi / 2);
              },
            ),
            ToolTile(
              label: context.l.toolMirror,
              icon: Icons.flip_rounded,
              active: _flipH,
              onTap: () {
                _pushHistory();
                setState(() => _flipH = !_flipH);
              },
            ),
            ToolTile(
              label: context.l.toolCenter,
              icon: Icons.center_focus_strong_rounded,
              onTap: () {
                _pushHistory();
                setState(() {
                  _scale = 1.0;
                  _offset = Offset.zero;
                  _rotation = 0.0;
                });
              },
            ),
            ToolTile(
              label: context.l.toolReplace,
              icon: Icons.swap_horiz_rounded,
              onTap: _pickMedia,
            ),
          ],
        ),
        if (_eraserMode) ...[
          const SizedBox(height: 8),
          CompactSlider(
            icon: Icons.line_weight_rounded,
            label: context.l.brushSize,
            value: _eraserWidth,
            min: 8,
            max: 72,
            onChanged: (v) => setState(() => _eraserWidth = v),
          ),
        ] else if (_bgRemoved) ...[
          const SizedBox(height: 8),
          CompactSlider(
            icon: Icons.tune_rounded,
            label: context.l.bgTolerance,
            value: _bgTolerance,
            min: 0.06,
            max: 0.42,
            onChanged: (v) => setState(() => _bgTolerance = v),
            onChangeEnd: (_) {
              _bgRemoved = false;
              _toggleMagicBgRemoval();
            },
          ),
        ],
      ],
    );
  }

  // ------------------------------------------------------------ Texte

  Widget _buildTextPanel() {
    final active = _activeTextLayer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _textCtrl,
                  focusNode: _textFocus,
                  maxLength: 50,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: context.l.yourText,
                    counterText: '',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  onChanged: (val) {
                    final l = _activeTextLayer;
                    if (l == null) {
                      if (val.trim().isNotEmpty) _addTextLayer(val);
                    } else {
                      setState(() => l.text = val);
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              StickerCircleButton(
                icon: Icons.add_rounded,
                tooltip: context.l.newText,
                onPressed: () => _addTextLayer(),
              ),
              if (active != null) ...[
                const SizedBox(width: 6),
                StickerCircleButton(
                  icon: Icons.delete_outline_rounded,
                  tooltip: context.l.deleteThisText,
                  iconColor: StikioColors.erreur,
                  onPressed: _deleteSelectedLayer,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (active == null)
          ToolRow(
            children: [
              for (var i = 0; i < _quickWords.length; i++)
                OptionChip(
                  label: _quickWords[i],
                  selected: false,
                  onTap: () => _addQuickText(_quickWords[i], i),
                ),
            ],
          )
        else ...[
          SegmentTabs(
            labels: [
              context.l.tabFont,
              context.l.tabStyle,
              context.l.tabColor,
              context.l.tabSize,
            ],
            selected: _textTab,
            onSelect: (i) => setState(() => _textTab = i),
          ),
          const SizedBox(height: 10),
          switch (_textTab) {
            0 => _buildFontRow(active),
            1 => _buildTextStyleRow(active),
            2 => _buildTextColorRow(active),
            _ => Column(
              children: [
                CompactSlider(
                  icon: Icons.format_size_rounded,
                  label: context.l.textSize,
                  value: active.scale,
                  min: 0.4,
                  max: 3.5,
                  onChangeStart: (_) => _pushHistory(),
                  onChanged: (v) => setState(() => active.scale = v),
                ),
                CompactSlider(
                  icon: Icons.rotate_right_rounded,
                  label: context.l.textAngle,
                  value: active.rotation,
                  min: -math.pi / 2,
                  max: math.pi / 2,
                  onChangeStart: (_) => _pushHistory(),
                  onChanged: (v) => setState(() => active.rotation = v),
                ),
              ],
            ),
          },
        ],
      ],
    );
  }

  Widget _buildFontRow(StickerTextLayer active) {
    return ToolRow(
      children: [
        for (final f in StickerFontOption.values)
          ToolTile(
            label: f.label,
            active: active.font == f,
            preview: Text(
              'Aa',
              maxLines: 1,
              style:
                  StickerPainter.fontStyle(
                    f,
                    f == StickerFontOption.pressStart ? 13 : 21,
                  ).copyWith(
                    color: active.font == f
                        ? StikioColors.white
                        : StikioColors.encre,
                    height: 1.1,
                  ),
            ),
            onTap: () {
              _pushHistory();
              setState(() => active.font = f);
            },
          ),
      ],
    );
  }

  Widget _buildTextStyleRow(StickerTextLayer active) {
    return ToolRow(
      children: [
        for (final st in StickerTextStyleType.values)
          ToolTile(
            label: st.label,
            active: active.styleType == st,
            preview: _TextStylePreview(
              style: st,
              selected: active.styleType == st,
            ),
            onTap: () {
              _pushHistory();
              setState(() => active.styleType = st);
            },
          ),
      ],
    );
  }

  Widget _buildTextColorRow(StickerTextLayer active) {
    final hasAccent = active.styleType != StickerTextStyleType.plain;
    final accent = hasAccent && _textAccentColor;
    final accentLabel = switch (active.styleType) {
      StickerTextStyleType.pill => context.l.accentBackground,
      StickerTextStyleType.shadow => context.l.shadow,
      _ => context.l.accentOutline,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasAccent) ...[
          ToolRow(
            children: [
              OptionChip(
                label: context.l.toolText,
                selected: !accent,
                onTap: () => setState(() => _textAccentColor = false),
              ),
              OptionChip(
                label: accentLabel,
                selected: accent,
                onTap: () => setState(() => _textAccentColor = true),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        ColorDots(
          selected: accent ? active.accentColor : active.color,
          onSelect: (c) {
            if (c == null) return;
            _pushHistory();
            setState(() {
              if (accent) {
                active.accentColor = c;
              } else {
                active.color = c;
              }
            });
          },
        ),
      ],
    );
  }

  // -------------------------------------------------------------- Son

  Widget _buildSoundPanel() {
    if (_recording) {
      final mm = (_recordSeconds ~/ 60).toString();
      final ss = (_recordSeconds % 60).toString().padLeft(2, '0');
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            RecordHaloButton(recording: true, onTap: _stopRecording),
            const SizedBox(width: 28),
            Text(
              '$mm:$ss',
              style: StikioTypography.display(
                context,
                color: StikioColors.erreur,
              ),
            ),
          ],
        ),
      );
    }

    if (_audioSrc == null) {
      return ToolRow(
        children: [
          if (_videoAudioPath != null)
            ToolTile(
              label: context.l.srcVideo,
              icon: Icons.movie_rounded,
              onTap: _useVideoSound,
            ),
          ToolTile(
            label: context.l.record,
            icon: Icons.mic_rounded,
            tone: ToolTone.record,
            onTap: _startRecording,
          ),
          ToolTile(
            label: context.l.tabMySounds,
            icon: Icons.library_music_rounded,
            onTap: () => _pickFromLibrary(0),
          ),
          ToolTile(
            label: context.l.tabEffects,
            icon: Icons.celebration_rounded,
            onTap: () => _pickFromLibrary(1),
          ),
          ToolTile(
            label: context.l.import,
            icon: Icons.upload_file_rounded,
            onTap: _importAudio,
          ),
        ],
      );
    }

    final info = _audioInfo;
    final origin = _audioOrigin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Les sources restent visibles : en toucher une remplace le son actuel.
        ToolRow(
          children: [
            if (_videoAudioPath != null)
              OptionChip(
                label: context.l.srcVideo,
                icon: Icons.movie_rounded,
                selected: origin == _SoundOrigin.video,
                onTap: _useVideoSound,
              ),
            OptionChip(
              label: context.l.record,
              icon: Icons.mic_rounded,
              selected: origin == _SoundOrigin.record,
              onTap: _startRecording,
            ),
            OptionChip(
              label: context.l.tabMySounds,
              icon: Icons.library_music_rounded,
              selected: origin == _SoundOrigin.library,
              onTap: () => _pickFromLibrary(0),
            ),
            OptionChip(
              label: context.l.tabEffects,
              icon: Icons.celebration_rounded,
              selected: origin == _SoundOrigin.fx,
              onTap: () => _pickFromLibrary(1),
            ),
            OptionChip(
              label: context.l.import,
              icon: Icons.upload_file_rounded,
              selected: origin == _SoundOrigin.file,
              onTap: _importAudio,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.only(left: 12, right: 2),
          child: Row(
            children: [
              _processingAudio
                  ? const SizedBox(
                      width: 44,
                      height: 44,
                      child: Padding(
                        padding: EdgeInsets.all(11),
                        child: CircularProgressIndicator(
                          strokeWidth: 2.6,
                          color: StikioColors.violet,
                        ),
                      ),
                    )
                  : StickerCircleButton(
                      icon: _playingAudio
                          ? Icons.stop_rounded
                          : Icons.play_arrow_rounded,
                      tooltip: _playingAudio
                          ? context.l.stop
                          : context.l.listen,
                      backgroundColor: StikioColors.violet,
                      iconColor: StikioColors.white,
                      onPressed: _togglePreviewAudio,
                    ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _audioSrcLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: StikioTypography.bodyBold(context)
                                .copyWith(fontSize: 13.5),
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (info != null)
                          ValueListenableBuilder<int?>(
                            valueListenable: _liveTrimMs,
                            builder: (context, live, _) => Text(
                              '${formatSoundMs(live ?? math.min(_trimDurMs, info.durationMs))} / ${formatSoundMs(info.durationMs)}',
                              style: StikioTypography.caption(context),
                            ),
                          )
                        else if (SoundEngine.supported)
                          Text(
                            context.l.soundLoading,
                            style: StikioTypography.caption(context),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Rognage : glisser les poignées jaunes ou la fenêtre.
                    if (info != null && info.peaks.isNotEmpty)
                      AudioTrimmer(
                        height: 42,
                        peaks: info.peaks,
                        totalMs: info.durationMs,
                        startMs: _trimStartMs,
                        durationMs: math.min(_trimDurMs, info.durationMs),
                        minMs: SoundEngine.minSoundMs,
                        maxMs: SoundEngine.maxSoundMs,
                        progress: _playingAudio && _trimDurMs > 0
                            ? _playPosMs / _trimDurMs
                            : null,
                        onView: info.focus,
                        onChanged: (_, d) {
                          if (_playingAudio) unawaited(_stopPreview());
                          _liveTrimMs.value = d;
                        },
                        onChangeEnd: (s, d) {
                          _liveTrimMs.value = null;
                          _changeAudio(() {
                            _trimStartMs = s;
                            _trimDurMs = d;
                          });
                        },
                      )
                    else if (info == null && SoundEngine.supported)
                      SoundLoading(label: context.l.soundLoading)
                    else
                      const SizedBox(height: 42),
                  ],
                ),
              ),
              if (_audioSavedId == null)
                IconButton(
                  tooltip: context.l.keepInMySounds,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.bookmark_add_outlined,
                    color: StikioColors.violet,
                  ),
                  onPressed: _keepSound,
                ),
              IconButton(
                tooltip: context.l.removeSound,
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.close_rounded,
                  color: StikioColors.erreur,
                ),
                onPressed: _removeAudio,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ToolRow(
          children: [
            for (final v in VoiceEffect.values)
              OptionChip(
                label: v.label,
                selected: _voice == v,
                onTap: () => _changeAudio(() => _voice = v),
              ),
            OptionChip(
              label: context.l.boost,
              selected: _boost,
              onTap: () => _changeAudio(() => _boost = !_boost),
            ),
            OptionChip(
              label: context.l.fade,
              selected: _fadeOut,
              onTap: () => _changeAudio(() => _fadeOut = !_fadeOut),
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------ Emoji

  Widget _buildEmojiPanel() {
    final stamp = _selectedStamp;
    return Column(
      children: [
        SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final e in _quickEmojis)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Semantics(
                    button: true,
                    label: context.l.addEmoji(e),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(StikioRadius.lg),
                      onTap: () => _addStamp(e),
                      child: Ink(
                        width: 54,
                        decoration: BoxDecoration(
                          color: StikioColors.lavande,
                          borderRadius: BorderRadius.circular(StikioRadius.lg),
                        ),
                        child: Center(
                          child: Text(e, style: const TextStyle(fontSize: 28)),
                        ),
                      ),
                    ),
                  ),
                ),
              Semantics(
                button: true,
                label: context.l.allEmojis,
                child: InkWell(
                  borderRadius: BorderRadius.circular(StikioRadius.lg),
                  onTap: _pickAnyEmoji,
                  child: Ink(
                    width: 54,
                    decoration: BoxDecoration(
                      color: StikioColors.white,
                      borderRadius: BorderRadius.circular(StikioRadius.lg),
                      border: Border.all(color: StikioColors.violet, width: 2),
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      color: StikioColors.violet,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (stamp != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: CompactSlider(
                  icon: Icons.photo_size_select_small_rounded,
                  label: context.l.emojiSize,
                  value: stamp.scale,
                  min: 0.4,
                  max: 4.0,
                  onChangeStart: (_) => _pushHistory(),
                  onChanged: (v) => setState(() => stamp.scale = v),
                ),
              ),
              IconButton(
                tooltip: context.l.deleteThisEmoji,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: StikioColors.erreur,
                ),
                onPressed: _deleteSelectedLayer,
              ),
              const SizedBox(width: 6),
            ],
          ),
          CompactSlider(
            icon: Icons.rotate_right_rounded,
            label: context.l.emojiAngle,
            value: stamp.rotation,
            min: -math.pi,
            max: math.pi,
            onChangeStart: (_) => _pushHistory(),
            onChanged: (v) => setState(() => stamp.rotation = v),
          ),
        ],
      ],
    );
  }

  // ----------------------------------------------------------- Dessin

  Widget _buildDrawPanel() {
    return Column(
      children: [
        ColorDots(
          selected: _brushColor,
          onSelect: (c) => setState(() {
            if (c != null) _brushColor = c;
            _brush = _Brush.draw;
          }),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: CompactSlider(
                icon: Icons.line_weight_rounded,
                label: context.l.strokeThickness,
                value: _drawWidth,
                min: 4,
                max: 48,
                onChanged: (v) => setState(() => _drawWidth = v),
              ),
            ),
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              child: Container(
                width: (_drawWidth / 48 * 28).clamp(4, 28),
                height: (_drawWidth / 48 * 28).clamp(4, 28),
                decoration: BoxDecoration(
                  color: _brushColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: StikioColors.encre.withValues(alpha: 0.2),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: context.l.clearDrawings,
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: _doodleStrokes.isEmpty
                  ? null
                  : () {
                      _pushHistory();
                      setState(() => _doodleStrokes.clear());
                    },
            ),
            const SizedBox(width: 6),
          ],
        ),
      ],
    );
  }

  // ----------------------------------------------------------- Effets

  Widget _buildEffectsPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentTabs(
          labels: [
            context.l.fxAnim,
            context.l.fxOutline,
            context.l.fxBackground,
            context.l.fxShape,
            context.l.fxFilter,
            context.l.fxLight,
          ],
          selected: _fxTab,
          onSelect: (i) => setState(() => _fxTab = i),
        ),
        const SizedBox(height: 12),
        switch (_fxTab) {
          0 => _buildMotionTab(),
          1 => _buildOutlineTab(),
          2 => ColorDots(
            allowNone: true,
            selected: _backgroundColor,
            onSelect: (c) {
              _pushHistory();
              setState(() => _backgroundColor = c);
            },
          ),
          3 => ToolRow(
            children: [
              for (final s in StickerShape.values)
                ToolTile(
                  label: s.label,
                  icon: s.icon,
                  active: _shape == s,
                  onTap: () {
                    _pushHistory();
                    setState(() => _shape = s);
                  },
                ),
            ],
          ),
          4 => _buildFilterTab(),
          _ => Column(
            children: [
              CompactSlider(
                icon: Icons.light_mode_rounded,
                label: context.l.brightness,
                value: _brightness,
                min: -0.35,
                max: 0.35,
                onChangeStart: (_) => _pushHistory(),
                onChanged: (v) => setState(() => _brightness = v),
              ),
              CompactSlider(
                icon: Icons.tonality_rounded,
                label: context.l.contrast,
                value: _contrast,
                min: 0.6,
                max: 1.6,
                onChangeStart: (_) => _pushHistory(),
                onChanged: (v) => setState(() => _contrast = v),
              ),
            ],
          ),
        },
      ],
    );
  }

  Widget _buildMotionTab() {
    final hasVideo = _videoFrames.length > 1;
    final hasText = _textLayers.any((t) => t.text.trim().isNotEmpty);
    return Column(
      children: [
        ToolRow(
          children: [
            for (final m in StickerMotion.values)
              if (!m.textOnly || hasText || m == _motion)
                ToolTile(
                  label: m.label,
                  icon: m.icon,
                  active: _motion == m,
                  onTap: () => _setMotion(m),
                ),
          ],
        ),
        if (hasVideo)
          // ×0,5 à ×2, vitesse réelle au centre (le curseur s'y aimante).
          CompactSlider(
            icon: Icons.speed_rounded,
            label: context.l.speed,
            value: math.log(_videoSpeed) / math.ln2,
            min: -1,
            max: 1,
            valueText: formatSpeed(_videoSpeed),
            onChanged: (v) => setState(() {
              _imageTouched = true;
              _videoSpeed = v.abs() < 0.08 ? 1 : math.pow(2, v).toDouble();
            }),
            onChangeEnd: (_) {
              _startVideoLoop();
              _restartMotionPreview();
            },
          )
        else if (_motion != StickerMotion.none)
          CompactSlider(
            icon: Icons.speed_rounded,
            label: context.l.speed,
            value: (160 - _motionFrameMs).toDouble(),
            min: 40,
            max: 120,
            valueText: formatSoundMs(_motionFrames * _motionFrameMs),
            onChanged: (v) =>
                setState(() => _motionFrameMs = (160 - v).round()),
            onChangeEnd: (_) => _restartMotionPreview(),
          ),
      ],
    );
  }

  Widget _buildOutlineTab() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: CompactSlider(
                icon: Icons.border_outer_rounded,
                label: context.l.outlineThickness,
                value: _outlineWidth,
                min: 0,
                max: 24,
                onChangeStart: (_) => _pushHistory(),
                onChanged: (v) => setState(() => _outlineWidth = v),
              ),
            ),
            OptionChip(
              label: context.l.shadow,
              selected: _hasShadow,
              onTap: () {
                _pushHistory();
                setState(() => _hasShadow = !_hasShadow);
              },
            ),
            const SizedBox(width: 16),
          ],
        ),
        const SizedBox(height: 6),
        ColorDots(
          selected: _outlineWidth == 0 ? null : _outlineColor,
          onSelect: (c) {
            if (c == null) return;
            _pushHistory();
            setState(() {
              _outlineColor = c;
              if (_outlineWidth == 0) _outlineWidth = 10;
            });
          },
        ),
      ],
    );
  }

  Widget _buildFilterTab() {
    final img = _image;
    return ToolRow(
      children: [
        for (final f in StickerFilter.values)
          ToolTile(
            label: f.label,
            active: _filter == f,
            preview: img == null
                ? null
                : ClipRRect(
                    borderRadius: BorderRadius.circular(StikioRadius.md),
                    child: SizedBox(
                      width: 46,
                      height: 46,
                      child: _filtered(
                        f,
                        RawImage(image: img, fit: BoxFit.cover),
                      ),
                    ),
                  ),
            icon: Icons.filter_vintage_rounded,
            onTap: () {
              _pushHistory();
              setState(() => _filter = f);
            },
          ),
      ],
    );
  }

  Widget _filtered(StickerFilter f, Widget child) {
    final cf = StickerPainter.buildColorFilter(f, 0, 1);
    return cf == null ? child : ColorFiltered(colorFilter: cf, child: child);
  }
}

/// Pastille « son » sur la toile : le sticker a un son (touche = outil Son).
class _CanvasBadge extends StatelessWidget {
  const _CanvasBadge({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tr.stickerSoundLabel(label),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: StikioColors.encre,
            borderRadius: BorderRadius.circular(StikioRadius.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SoundWaveIcon(size: 16, color: StikioColors.soleil),
              const SizedBox(width: 4),
              Text(
                label,
                style: GoogleFonts.dmSans(
                  color: StikioColors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Aperçu « A » d'un style de texte (contour, pastille, ombre, simple).
class _TextStylePreview extends StatelessWidget {
  const _TextStylePreview({required this.style, required this.selected});
  final StickerTextStyleType style;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final base = GoogleFonts.bricolageGrotesque(
      fontSize: 24,
      fontWeight: FontWeight.w800,
      height: 1,
    );
    final ink = selected ? StikioColors.white : StikioColors.encre;
    switch (style) {
      case StickerTextStyleType.outline:
        return Stack(
          children: [
            Text(
              'A',
              style: base.copyWith(
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 4
                  ..strokeJoin = StrokeJoin.round
                  ..color = selected ? StikioColors.encre : StikioColors.violet,
              ),
            ),
            Text('A', style: base.copyWith(color: StikioColors.white)),
          ],
        );
      case StickerTextStyleType.pill:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: selected ? StikioColors.white : StikioColors.violet,
            borderRadius: BorderRadius.circular(StikioRadius.sm),
          ),
          child: Text(
            'A',
            style: base.copyWith(
              fontSize: 18,
              color: selected ? StikioColors.violet : StikioColors.white,
            ),
          ),
        );
      case StickerTextStyleType.shadow:
        return Text(
          'A',
          style: base.copyWith(
            color: ink,
            shadows: [
              Shadow(
                color: (selected ? StikioColors.encre : StikioColors.violet)
                    .withValues(alpha: 0.55),
                offset: const Offset(2.5, 2.5),
              ),
            ],
          ),
        );
      case StickerTextStyleType.plain:
        return Text('A', style: base.copyWith(color: ink));
    }
  }
}

/// Damier doux pour visualiser la transparence.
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

class _AiUnavailable implements Exception {
  const _AiUnavailable();
}
