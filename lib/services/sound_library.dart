import '../l10n/locale_controller.dart';

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Origine d'un son gardé (donne son nom par défaut : « Voix 2 », « Son 1 »…).
enum SoundKind {
  voice,
  file,
  video,
  fx;

  /// Nom par défaut, dans la langue courante.
  String get defaultName => switch (this) {
    voice => tr.kindVoice,
    file => tr.kindSound,
    video => tr.kindVideo,
    fx => tr.kindFx,
  };

  static SoundKind parse(String? value) => SoundKind.values.firstWhere(
    (k) => k.name == value,
    orElse: () => SoundKind.file,
  );
}

/// Un son de « Mes sons » : réutilisable sur autant de stickers que voulu.
class SavedSound {
  SavedSound({
    required this.id,
    required this.name,
    required this.file,
    required this.kind,
    this.durationMs = 0,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  String name;

  /// Nom du fichier dans le dossier de la bibliothèque.
  final String file;
  final SoundKind kind;
  int durationMs;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'file': file,
    'kind': kind.name,
    'durationMs': durationMs,
    'createdAt': createdAt.millisecondsSinceEpoch,
  };

  factory SavedSound.fromJson(Map<String, dynamic> j) => SavedSound(
    id: j['id'] as String,
    name: (j['name'] as String?) ?? 'Son',
    file: j['file'] as String,
    kind: SoundKind.parse(j['kind'] as String?),
    durationMs: (j['durationMs'] as num?)?.toInt() ?? 0,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      (j['createdAt'] as num?)?.toInt() ?? 0,
    ),
  );
}

/// Son choisi pour un sticker : de « Mes sons », un bruitage, une vidéo…
class PickedSound {
  const PickedSound({
    required this.path,
    required this.label,
    required this.kind,
    this.savedId,
    this.startMs,
    this.durationMs,
  });

  factory PickedSound.saved(
    SoundLibrary library,
    SavedSound s, {
    int? startMs,
    int? durationMs,
  }) => PickedSound(
    path: library.fileOf(s).path,
    label: s.name,
    kind: s.kind,
    savedId: s.id,
    startMs: startMs,
    durationMs: durationMs,
  );

  final String path;
  final String label;
  final SoundKind kind;

  /// Id dans « Mes sons » (null : pas encore gardé).
  final String? savedId;

  /// Passage déjà choisi (null : découpe par défaut du studio).
  final int? startMs;
  final int? durationMs;
}

/// Bibliothèque « Mes sons » : voix enregistrées, sons importés et sons gardés,
/// copiés dans le stockage de l'appli (un fichier temporaire ou un fichier
/// importé peut disparaître, pas une copie).
///
/// ```
/// <documents>/sounds/
///   sounds.json      ← liste (plus récent d'abord)
///   snd_xxx.m4a      ← fichiers
/// ```
class SoundLibrary extends ChangeNotifier {
  static const int maxNameLength = 40;

  late final Directory dir;
  final List<SavedSound> sounds = [];
  int _counter = 0;

  File get _index => File('${dir.path}/sounds.json');

  File fileOf(SavedSound s) => File('${dir.path}/${s.file}');

  SavedSound? byId(String? id) {
    if (id == null) return null;
    for (final s in sounds) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// [root] : dossier imposé (tests) ; sinon `<documents>/sounds`.
  Future<void> init({Directory? root}) async {
    dir =
        root ??
        Directory('${(await getApplicationDocumentsDirectory()).path}/sounds');
    await dir.create(recursive: true);
    if (await _index.exists()) {
      try {
        final j = jsonDecode(await _index.readAsString()) as Map;
        sounds
          ..clear()
          ..addAll(
            ((j['sounds'] as List?) ?? const []).map(
              (e) => SavedSound.fromJson(Map<String, dynamic>.from(e as Map)),
            ),
          );
      } catch (_) {
        // Index illisible : liste vide, les fichiers restent sur le disque.
      }
    }
    // Un fichier supprimé hors de l'appli ne doit pas laisser une ligne morte.
    final before = sounds.length;
    sounds.removeWhere((s) => !fileOf(s).existsSync());
    if (sounds.length != before) await _persist();
  }

  /// Prochain nom libre pour ce type : « Voix 1 », puis « Voix 2 »…
  String nextName(SoundKind kind) {
    final taken = sounds.map((s) => s.name).toSet();
    var n = 1;
    while (taken.contains('${kind.defaultName} $n')) {
      n++;
    }
    return '${kind.defaultName} $n';
  }

  /// Nom lisible tiré d'un chemin : « Rire du chat.mp3 » → « Rire du chat ».
  static String nameFromPath(String path) {
    var name = path.split(RegExp(r'[/\\]')).last;
    final dot = name.lastIndexOf('.');
    if (dot > 0) name = name.substring(0, dot);
    name = name.replaceAll('_', ' ').trim();
    return _clip(name);
  }

  static String _clip(String name) {
    final t = name.trim();
    return t.length <= maxNameLength ? t : t.substring(0, maxNameLength).trim();
  }

  static String _extensionOf(String path) {
    final name = path.split(RegExp(r'[/\\]')).last;
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return '.m4a';
    final ext = name.substring(dot).toLowerCase();
    return RegExp(r'^\.[a-z0-9]{1,5}$').hasMatch(ext) ? ext : '.m4a';
  }

  /// Copie [sourcePath] dans la bibliothèque et l'ajoute en tête de liste.
  Future<SavedSound> add(
    String sourcePath, {
    required SoundKind kind,
    String? name,
    int durationMs = 0,
  }) async {
    _counter = (_counter + 1) % 1000;
    final id =
        'snd_${DateTime.now().millisecondsSinceEpoch}${_counter.toString().padLeft(3, '0')}';
    final fileName = '$id${_extensionOf(sourcePath)}';
    await File(sourcePath).copy('${dir.path}/$fileName');
    final clean = name == null ? '' : _clip(name);
    final sound = SavedSound(
      id: id,
      name: clean.isEmpty ? nextName(kind) : clean,
      file: fileName,
      kind: kind,
      durationMs: durationMs,
    );
    sounds.insert(0, sound);
    await _persist();
    notifyListeners();
    return sound;
  }

  Future<void> rename(SavedSound sound, String name) async {
    final clean = _clip(name);
    if (clean.isEmpty || clean == sound.name) return;
    sound.name = clean;
    await _persist();
    notifyListeners();
  }

  /// Durée connue après analyse (le son a pu être ajouté avant).
  Future<void> setDuration(SavedSound sound, int durationMs) async {
    if (durationMs <= 0 || sound.durationMs == durationMs) return;
    sound.durationMs = durationMs;
    await _persist();
    notifyListeners();
  }

  Future<void> remove(SavedSound sound) async {
    sounds.removeWhere((s) => s.id == sound.id);
    final f = fileOf(sound);
    if (await f.exists()) await f.delete();
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    final tmp = File('${_index.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'version': 1,
        'sounds': sounds.map((s) => s.toJson()).toList(),
      }),
      flush: true,
    );
    await tmp.rename(_index.path);
  }
}
