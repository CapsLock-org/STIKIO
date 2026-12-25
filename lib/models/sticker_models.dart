/// Un sticker du pack : image WebP (statique ou animée) + son optionnel.
class StickerItem {
  StickerItem({
    required this.id,
    required this.file,
    List<String>? emojis,
    this.label = '',
    this.audio,
    this.sound,
    this.animated = false,
    this.wrapped = false,
    this.origin,
  }) : emojis = _normalizeEmojis(emojis);

  static const int maxEmojis = 3;
  static const List<String> defaultEmojis = ['✨'];

  static List<String> _normalizeEmojis(List<String>? raw) {
    final cleaned = <String>[];
    for (final e in raw ?? const <String>[]) {
      final t = e.trim();
      if (t.isEmpty || cleaned.contains(t)) continue;
      cleaned.add(t);
      if (cleaned.length == maxEmojis) break;
    }
    return cleaned.isEmpty ? List<String>.from(defaultEmojis) : cleaned;
  }

  final String id;

  /// Nom du fichier WebP dans le dossier du pack (ex. `s_1700000000.webp`).
  final String file;

  /// 1 à 3 emojis : WhatsApp s'en sert pour la recherche de stickers.
  final List<String> emojis;
  final String label;

  /// Son du sticker tel que l'a réglé l'utilisateur, relatif au dossier du
  /// pack (ex. `audio/1700000000.m4a`) : aperçu et vidéo sonore.
  final String? audio;

  /// Le même son au format des packs WhatsApp (Ogg Opus mono, ≤ 10 s), à la
  /// racine du dossier du pack (ex. `snd_1700000000_1765400000.opus`).
  /// Le ContentProvider le déclare dans `sticker_sound_file_name`
  /// (WhatsApp 2.26.48.10+, WhatsApp/stickers « Sticker sounds »).
  final String? sound;

  /// Le fichier sur disque est un WebP animé.
  bool animated;

  /// Le fichier est un sticker statique « emballé » en WebP animé 2 frames,
  /// uniquement pour cohabiter dans un pack animé. Réversible.
  bool wrapped;

  /// Fichier de WhatsApp dont vient ce sticker (importé), ou null.
  final String? origin;

  /// Vrai sticker animé (vidéo, GIF ou effet d'animation).
  bool get isTrulyAnimated => animated && !wrapped;

  /// Copie avec un autre son WhatsApp (null : aucun).
  StickerItem withSound(String? sound) => StickerItem(
    id: id,
    file: file,
    emojis: emojis,
    label: label,
    audio: audio,
    sound: sound,
    animated: animated,
    wrapped: wrapped,
    origin: origin,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'file': file,
    'emojis': emojis,
    'label': label,
    if (audio != null) 'audio': audio,
    if (sound != null) 'sound': sound,
    if (animated) 'animated': true,
    if (wrapped) 'wrapped': true,
    if (origin != null) 'origin': origin,
  };

  factory StickerItem.fromJson(Map<String, dynamic> j) => StickerItem(
    id: j['id'] as String,
    file: j['file'] as String,
    emojis: j['emojis'] is List ? List<String>.from(j['emojis'] as List) : null,
    label: (j['label'] as String?) ?? '',
    audio: j['audio'] as String?,
    sound: j['sound'] as String?,
    animated: (j['animated'] as bool?) ?? false,
    wrapped: (j['wrapped'] as bool?) ?? false,
    origin: j['origin'] as String?,
  );
}

/// Un pack de stickers (ce que WhatsApp lit via le ContentProvider).
class StickerPack {
  StickerPack({
    required this.identifier,
    required this.name,
    required this.publisher,
    this.trayImageFile = 'tray.png',
    this.imageDataVersion = 1,
    this.animated = false,
    this.trayStickerId,
    int? createdAt,
    List<StickerItem>? stickers,
  }) : createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch,
       stickers = stickers ?? [];

  /// Stikio laisse WhatsApp trancher : un pack s'envoie dès 1 sticker.
  /// (La doc WhatsApp annonce 3 minimum ; si WhatsApp refuse, son message
  /// est affiché tel quel.)
  static const int minStickers = 1;

  /// Minimum annoncé par la documentation WhatsApp (pour les messages d'aide).
  static const int whatsappDocMinStickers = 3;
  static const int maxStickers = 30;
  static const int maxNameLength = 128;

  /// Ne change jamais une fois le pack ajouté à WhatsApp.
  final String identifier;
  String name;
  String publisher;
  String trayImageFile;
  int imageDataVersion;
  bool animated;

  /// Sticker choisi comme icône du pack (sinon le premier).
  String? trayStickerId;
  final int createdAt;
  final List<StickerItem> stickers;

  bool get isFull => stickers.length >= maxStickers;
  bool get isPublishable => stickers.length >= minStickers;

  StickerItem? get traySticker {
    if (stickers.isEmpty) return null;
    for (final s in stickers) {
      if (s.id == trayStickerId) return s;
    }
    return stickers.first;
  }

  Map<String, dynamic> toJson() => {
    'identifier': identifier,
    'name': name,
    'publisher': publisher,
    'trayImageFile': trayImageFile,
    'imageDataVersion': imageDataVersion.toString(),
    'animated': animated,
    if (trayStickerId != null) 'trayStickerId': trayStickerId,
    'createdAt': createdAt,
    'stickers': stickers.map((s) => s.toJson()).toList(),
  };

  factory StickerPack.fromJson(Map<String, dynamic> j) => StickerPack(
    identifier: j['identifier'] as String,
    name: j['name'] as String,
    publisher: j['publisher'] as String,
    trayImageFile: (j['trayImageFile'] as String?) ?? 'tray.png',
    imageDataVersion: int.tryParse('${j['imageDataVersion']}') ?? 1,
    animated: (j['animated'] as bool?) ?? false,
    trayStickerId: j['trayStickerId'] as String?,
    createdAt: (j['createdAt'] as num?)?.toInt(),
    stickers: ((j['stickers'] as List?) ?? const [])
        .map((e) => StickerItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
}
