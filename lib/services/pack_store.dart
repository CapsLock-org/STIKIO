import '../l10n/locale_controller.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/sticker_models.dart';
import 'sound_engine.dart';
import 'sticker_renderer.dart';
import 'webp_animator.dart';
import 'whatsapp_service.dart';

/// Gère tous les packs de l'app sur disque.
///
/// Arborescence lue par le ContentProvider Android (WhatsApp) :
/// ```
/// sticker_data/
///   contents.json            ← liste des packs + métadonnées
///   <identifier>/tray.png    ← icône 96x96
///   <identifier>/s_xxx.webp  ← stickers 512x512
///   <identifier>/snd_xxx.opus← sons au format WhatsApp (déclarés au provider)
///   <identifier>/audio/…     ← sons tels que réglés (aperçu, vidéo sonore)
/// ```
class PackStore extends ChangeNotifier {
  late final Directory root;
  final List<StickerPack> packs = [];

  /// Dernier pack utilisé (création rapide depuis l'accueil).
  String? lastPackId;

  /// WhatsApp choisi la dernière fois (quand WhatsApp et Business sont installés).
  String? _preferredWhatsApp;

  WhatsAppTarget? get preferredWhatsApp => _preferredWhatsApp == null
      ? null
      : WhatsAppTarget.fromPackage(_preferredWhatsApp!);

  Future<void> setPreferredWhatsApp(WhatsAppTarget target) async {
    if (_preferredWhatsApp == target.packageName) return;
    _preferredWhatsApp = target.packageName;
    await _persist();
  }

  int _idCounter = 0;

  /// Sons qu'Android n'a pas su convertir pendant cette session.
  final Set<String> _soundFailures = {};

  /// Version de chaque WhatsApp vue au dernier lancement (paquet → version).
  Map<String, String> _seenWhatsApp = {};

  File get _contentsFile => File('${root.path}/contents.json');

  Directory dirOf(StickerPack p) => Directory('${root.path}/${p.identifier}');

  File fileOf(StickerPack p, StickerItem s) =>
      File('${dirOf(p).path}/${s.file}');

  File trayFileOf(StickerPack p) => File('${dirOf(p).path}/${p.trayImageFile}');

  File? audioOf(StickerPack p, StickerItem s) {
    final a = s.audio;
    if (a == null) return null;
    final f = File('${dirOf(p).path}/$a');
    return f.existsSync() ? f : null;
  }

  /// Son au format WhatsApp (celui que lit WhatsApp dans le pack).
  File? waSoundOf(StickerPack p, StickerItem s) {
    final n = s.sound;
    if (n == null) return null;
    final f = File('${dirOf(p).path}/$n');
    return f.existsSync() ? f : null;
  }

  StickerPack? packById(String? id) {
    if (id == null) return null;
    for (final p in packs) {
      if (p.identifier == id) return p;
    }
    return null;
  }

  StickerPack? get lastPack =>
      packById(lastPackId) ?? (packs.isEmpty ? null : packs.first);

  /// Fichiers de WhatsApp déjà importés dans un pack.
  Set<String> get importedOrigins => {
    for (final p in packs)
      for (final s in p.stickers) ?s.origin,
  };

  int get totalStickers => packs.fold(0, (a, p) => a + p.stickers.length);

  String get defaultPublisher {
    for (final p in packs) {
      if (p.publisher.trim().isNotEmpty) return p.publisher;
    }
    return 'Stikio';
  }

  String _newId() {
    _idCounter = (_idCounter + 1) % 1000;
    return '${DateTime.now().millisecondsSinceEpoch}${_idCounter.toString().padLeft(3, '0')}';
  }

  // ---------------------------------------------------------------------------
  // Chargement / migration
  // ---------------------------------------------------------------------------

  Future<void> init() async {
    root = Directory(await WhatsAppService.stickerDirPath());
    await root.create(recursive: true);

    if (await _contentsFile.exists()) {
      try {
        final j = Map<String, dynamic>.from(
          jsonDecode(await _contentsFile.readAsString()) as Map,
        );
        packs
          ..clear()
          ..addAll(
            ((j['packs'] as List?) ?? const []).map(
              (e) => StickerPack.fromJson(Map<String, dynamic>.from(e as Map)),
            ),
          );
        lastPackId = j['lastPackId'] as String?;
        _preferredWhatsApp = j['preferredWhatsApp'] as String?;
        final seen = j['seenWhatsApp'];
        if (seen is Map) {
          _seenWhatsApp = seen.map((k, v) => MapEntry('$k', '$v'));
        }
      } catch (_) {
        // Fichier illisible : on garde une liste vide sans écraser le disque
        // tant que l'utilisateur ne modifie rien.
      }
    }
    await _migrateLegacySinglePack();
  }

  /// Version 1 de Stikio : un seul pack, fichiers à la racine + pack.json.
  /// On déplace tout dans `<identifier>/` en gardant le même identifiant
  /// (le pack déjà ajouté dans WhatsApp reste reconnu).
  Future<void> _migrateLegacySinglePack() async {
    final legacy = File('${root.path}/pack.json');
    if (!await legacy.exists()) return;
    try {
      final pack = StickerPack.fromJson(
        Map<String, dynamic>.from(
          jsonDecode(await legacy.readAsString()) as Map,
        ),
      );
      if (packById(pack.identifier) == null) {
        final d = dirOf(pack);
        await d.create(recursive: true);
        for (final s in pack.stickers) {
          await _moveIfExists(
            File('${root.path}/${s.file}'),
            File('${d.path}/${s.file}'),
          );
          final a = s.audio;
          if (a != null) {
            await Directory('${d.path}/audio').create(recursive: true);
            await _moveIfExists(File('${root.path}/$a'), File('${d.path}/$a'));
          }
        }
        await _moveIfExists(
          File('${root.path}/${pack.trayImageFile}'),
          File('${d.path}/${pack.trayImageFile}'),
        );
        packs.insert(0, pack);
        lastPackId ??= pack.identifier;
      }
      await _persist();
      await legacy.delete();
    } catch (e) {
      debugPrint('Migration pack.json impossible : $e');
    }
  }

  Future<void> _moveIfExists(File from, File to) async {
    if (!await from.exists()) return;
    try {
      await from.rename(to.path);
    } catch (_) {
      await from.copy(to.path);
      await from.delete();
    }
  }

  // ---------------------------------------------------------------------------
  // Packs
  // ---------------------------------------------------------------------------

  Future<StickerPack> createPack({String? name, String? publisher}) async {
    final p = StickerPack(
      identifier: 'pack_${_newId()}',
      name: (name == null || name.trim().isEmpty)
          ? 'Mon pack ${packs.length + 1}'
          : name.trim(),
      publisher: (publisher == null || publisher.trim().isEmpty)
          ? defaultPublisher
          : publisher.trim(),
    );
    await dirOf(p).create(recursive: true);
    packs.insert(0, p);
    lastPackId = p.identifier;
    await _persist();
    notifyListeners();
    return p;
  }

  /// Pack de destination pour un nouveau sticker : le dernier utilisé s'il a
  /// encore de la place, sinon un nouveau pack.
  Future<StickerPack> packForNewSticker() async {
    final last = lastPack;
    if (last != null && !last.isFull) return last;
    return createPack();
  }

  Future<void> updatePackInfo(
    StickerPack p,
    String name,
    String publisher,
  ) async {
    p.name = name.trim();
    p.publisher = publisher.trim();
    await save(p);
  }

  Future<void> deletePack(StickerPack p) async {
    packs.removeWhere((e) => e.identifier == p.identifier);
    if (lastPackId == p.identifier) {
      lastPackId = packs.isEmpty ? null : packs.first.identifier;
    }
    final d = dirOf(p);
    if (await d.exists()) await d.delete(recursive: true);
    await _persist();
    notifyListeners();
    unawaited(WhatsAppService.notifyPacksChanged());
  }

  Future<void> setTraySticker(StickerPack p, StickerItem s) async {
    p.trayStickerId = s.id;
    await save(p);
  }

  void markUsed(StickerPack p) {
    if (lastPackId == p.identifier) return;
    lastPackId = p.identifier;
    unawaited(_persist());
  }

  // ---------------------------------------------------------------------------
  // Stickers
  // ---------------------------------------------------------------------------

  Future<StickerItem> addSticker(
    StickerPack pack, {
    required Uint8List webp,
    List<String>? emojis,
    String label = '',
    String? audioSourcePath,
    bool animated = false,
    bool persist = true,
    String? origin,
  }) async {
    if (pack.isFull) {
      throw StateError(tr.packAlreadyFull(StickerPack.maxStickers));
    }
    final id = _newId();
    final fileName = 's_$id.webp';
    await dirOf(pack).create(recursive: true);
    await File('${dirOf(pack).path}/$fileName').writeAsBytes(webp, flush: true);

    final audioRel = audioSourcePath == null
        ? null
        : await _importAudio(pack, id, audioSourcePath);
    final sound = audioRel == null
        ? null
        : await _prepareWaSound(pack, id, audioRel);

    final item = StickerItem(
      id: id,
      file: fileName,
      emojis: emojis,
      label: label,
      audio: audioRel,
      sound: sound,
      animated: animated,
      origin: origin,
    );
    pack.stickers.add(item);
    lastPackId = pack.identifier;
    if (persist) await save(pack);
    return item;
  }

  Future<String> _importAudio(
    StickerPack pack,
    String id,
    String sourcePath,
  ) async {
    final dot = sourcePath.lastIndexOf('.');
    final slash = sourcePath.lastIndexOf(RegExp(r'[/\\]'));
    final ext = (dot > slash && dot != -1) ? sourcePath.substring(dot) : '.m4a';
    await Directory('${dirOf(pack).path}/audio').create(recursive: true);
    final rel = 'audio/${id}_${DateTime.now().millisecondsSinceEpoch}$ext';
    await File(sourcePath).copy('${dirOf(pack).path}/$rel');
    return rel;
  }

  /// Convertit le son du sticker au format des packs WhatsApp (Opus mono
  /// ≤ 10 s). Renvoie le nom du fichier, ou null si la conversion échoue :
  /// le sticker part alors sans son plutôt que de faire refuser le pack.
  Future<String?> _prepareWaSound(
    StickerPack pack,
    String id,
    String audioRel,
  ) async {
    if (!SoundEngine.supported) return null;
    try {
      final r = await WhatsAppService.prepareStickerSound(
        input: '${dirOf(pack).path}/$audioRel',
        outputBase:
            '${dirOf(pack).path}/snd_${id}_${DateTime.now().millisecondsSinceEpoch}',
      );
      return r?.name;
    } catch (e) {
      debugPrint('Son WhatsApp impossible ($id) : $e');
      return null;
    }
  }

  Future<void> _deleteWaSound(StickerPack pack, StickerItem s) async {
    final f = waSoundOf(pack, s);
    if (f != null) await f.delete();
  }

  /// Prépare le son WhatsApp des stickers qui n'en ont pas encore (packs
  /// créés avant l'API des sons, fichier perdu). Renvoie vrai si un son a
  /// été ajouté.
  Future<bool> ensureWhatsAppSounds(StickerPack pack) async {
    if (!SoundEngine.supported) return false;
    var changed = false;
    for (final s in List<StickerItem>.from(pack.stickers)) {
      final audio = s.audio;
      if (audio == null ||
          audioOf(pack, s) == null ||
          waSoundOf(pack, s) != null) {
        continue;
      }
      final key = '${pack.identifier}/${s.id}/$audio';
      if (_soundFailures.contains(key)) continue;
      final name = await _prepareWaSound(pack, s.id, audio);
      if (name == null) {
        _soundFailures.add(key); // pas de nouvel essai à chaque enregistrement
        continue;
      }
      // Le sticker a pu changer pendant la conversion : on ne remplace que
      // s'il a toujours le même son.
      final i = pack.stickers.indexWhere((e) => e.id == s.id);
      if (i == -1 || pack.stickers[i].audio != audio) {
        final orphan = File('${dirOf(pack).path}/$name');
        if (await orphan.exists()) await orphan.delete();
        continue;
      }
      pack.stickers[i] = pack.stickers[i].withSound(name);
      changed = true;
    }
    return changed;
  }

  /// WhatsApp vient d'être mis à jour vers une version qui lit les sons : les
  /// packs avec son changent de version d'images pour qu'il les relise.
  Future<void> syncWhatsAppVersions() async {
    final infos = await WhatsAppService.soundInfo();
    if (infos.isEmpty) return;
    final now = {
      for (final e in infos.entries) e.key.packageName: e.value.version ?? '',
    };
    if (mapEquals(now, _seenWhatsApp)) return;
    final upgraded = infos.entries.any(
      (e) =>
          e.value.versionSupportsSounds &&
          _seenWhatsApp[e.key.packageName] != now[e.key.packageName],
    );
    _seenWhatsApp = now;
    if (upgraded) {
      for (final p in packs) {
        if (p.stickers.any((s) => s.sound != null)) p.imageDataVersion++;
      }
    }
    await _persist();
    if (upgraded) {
      notifyListeners();
      unawaited(WhatsAppService.notifyPacksChanged());
    }
  }

  /// Au lancement : les packs existants reçoivent leurs sons WhatsApp, et
  /// WhatsApp est prévenu pour les relire.
  Future<void> migrateWhatsAppSounds() async {
    for (final pack in List<StickerPack>.from(packs)) {
      if (!pack.stickers.any((s) => s.audio != null && s.sound == null)) {
        continue;
      }
      if (await ensureWhatsAppSounds(pack)) {
        pack.imageDataVersion++;
        await _persist();
        notifyListeners();
        unawaited(WhatsAppService.notifyPacksChanged());
      }
    }
  }

  Future<void> updateSticker(
    StickerPack pack,
    StickerItem existing, {
    Uint8List? webp,
    List<String>? emojis,
    String? label,
    String? audioSourcePath,
    bool removeAudio = false,
    bool? animated,
  }) async {
    final idx = pack.stickers.indexWhere((e) => e.id == existing.id);
    if (idx == -1) return;

    if (webp != null) {
      await fileOf(pack, existing).writeAsBytes(webp, flush: true);
    }

    String? audioRel = existing.audio;
    String? sound = existing.sound;
    final currentAudio = audioOf(pack, existing);
    if (removeAudio) {
      if (currentAudio != null) await currentAudio.delete();
      await _deleteWaSound(pack, existing);
      audioRel = null;
      sound = null;
    } else if (audioSourcePath != null &&
        audioSourcePath != currentAudio?.path) {
      if (currentAudio != null) await currentAudio.delete();
      await _deleteWaSound(pack, existing);
      audioRel = await _importAudio(pack, existing.id, audioSourcePath);
      sound = await _prepareWaSound(pack, existing.id, audioRel);
    }

    final newAnimated = animated ?? existing.animated;
    pack.stickers[idx] = StickerItem(
      id: existing.id,
      file: existing.file,
      emojis: emojis ?? existing.emojis,
      label: label ?? existing.label,
      audio: audioRel,
      sound: sound,
      animated: newAnimated,
      // Un nouveau rendu remplace le fichier : il n'est plus « emballé ».
      wrapped: webp != null ? false : existing.wrapped,
      origin: existing.origin,
    );
    await save(pack);
  }

  Future<void> setEmojis(
    StickerPack pack,
    StickerItem s,
    List<String> emojis,
  ) => updateSticker(pack, s, emojis: emojis);

  Future<void> duplicateSticker(StickerPack pack, StickerItem s) async {
    if (pack.isFull) return;
    await copySticker(s, from: pack, to: pack);
  }

  /// Copie un sticker (image + son) dans [to]. Renvoie false si [to] est plein.
  Future<bool> copySticker(
    StickerItem s, {
    required StickerPack from,
    required StickerPack to,
    bool persist = true,
  }) async {
    if (to.isFull) return false;
    final id = _newId();
    final fileName = 's_$id.webp';
    await dirOf(to).create(recursive: true);
    await fileOf(from, s).copy('${dirOf(to).path}/$fileName');
    final audio = audioOf(from, s);
    final audioRel = audio == null
        ? null
        : await _importAudio(to, id, audio.path);
    // Le son WhatsApp est déjà prêt : une copie suffit.
    String? sound;
    final wa = waSoundOf(from, s);
    if (audioRel != null && wa != null) {
      final ext = wa.path.endsWith('.m4a') ? '.m4a' : '.opus';
      sound = 'snd_${id}_${DateTime.now().millisecondsSinceEpoch}$ext';
      await wa.copy('${dirOf(to).path}/$sound');
    } else if (audioRel != null) {
      sound = await _prepareWaSound(to, id, audioRel);
    }
    to.stickers.add(
      StickerItem(
        id: id,
        file: fileName,
        emojis: List<String>.from(s.emojis),
        label: s.label,
        audio: audioRel,
        sound: sound,
        animated: s.animated,
        wrapped: s.wrapped,
        origin: s.origin,
      ),
    );
    if (persist) await save(to);
    return true;
  }

  Future<bool> moveSticker(
    StickerItem s, {
    required StickerPack from,
    required StickerPack to,
  }) async {
    if (from.identifier == to.identifier) return true;
    final ok = await copySticker(s, from: from, to: to);
    if (!ok) return false;
    await removeSticker(from, s);
    return true;
  }

  Future<void> reorderStickers(
    StickerPack pack,
    int oldIndex,
    int newIndex,
  ) async {
    if (oldIndex == newIndex) return;
    final item = pack.stickers.removeAt(oldIndex);
    pack.stickers.insert(newIndex.clamp(0, pack.stickers.length), item);
    await save(pack);
  }

  /// Retire un sticker ajouté sans avoir été enregistré (`persist: false`) :
  /// pour WhatsApp le pack n'a pas changé, sa version d'images reste la même.
  Future<void> discardUnsaved(StickerPack pack, StickerItem s) async {
    pack.stickers.removeWhere((e) => e.id == s.id);
    final img = fileOf(pack, s);
    if (await img.exists()) await img.delete();
    await _persist(); // une autre sauvegarde a pu l'écrire entre-temps
    notifyListeners();
  }

  Future<void> removeSticker(StickerPack pack, StickerItem s) async {
    pack.stickers.removeWhere((e) => e.id == s.id);
    if (pack.trayStickerId == s.id) pack.trayStickerId = null;
    final img = fileOf(pack, s);
    if (await img.exists()) await img.delete();
    final audio = audioOf(pack, s);
    if (audio != null) await audio.delete();
    await _deleteWaSound(pack, s);
    await save(pack);
  }

  // ---------------------------------------------------------------------------
  // Sauvegarde
  // ---------------------------------------------------------------------------

  /// Normalise le pack pour WhatsApp, régénère l'icône et écrit contents.json.
  /// La version d'images est incrémentée pour que WhatsApp recharge les fichiers.
  Future<void> save(StickerPack pack) async {
    pack.imageDataVersion++;
    await ensureWhatsAppSounds(pack);
    await _normalizeAnimation(pack);
    await _writeTray(pack);
    await _persist();
    notifyListeners();
    unawaited(WhatsAppService.notifyPacksChanged());
  }

  /// WhatsApp refuse un pack qui mélange statique et animé :
  /// - s'il contient au moins un vrai sticker animé, les statiques sont
  ///   emballés en WebP animé 2 frames ;
  /// - sinon, les stickers emballés redeviennent statiques (≤ 100 Ko).
  Future<void> _normalizeAnimation(StickerPack pack) async {
    final needsAnimated = pack.stickers.any((s) => s.isTrulyAnimated);
    for (final s in pack.stickers) {
      final f = fileOf(pack, s);
      if (!await f.exists()) continue;
      if (needsAnimated && !s.animated) {
        final bytes = await f.readAsBytes();
        if (!WebpAnimator.isAnimatedWebp(bytes)) {
          await f.writeAsBytes(
            WebpAnimator.wrapStaticAsAnimated(bytes),
            flush: true,
          );
        }
        s
          ..animated = true
          ..wrapped = true;
      } else if (!needsAnimated && s.wrapped) {
        final bytes = await f.readAsBytes();
        await f.writeAsBytes(WebpAnimator.unwrapFirstFrame(bytes), flush: true);
        s
          ..animated = false
          ..wrapped = false;
      }
    }
    pack.animated = needsAnimated;
  }

  Future<void> _writeTray(StickerPack pack) async {
    final tray = trayFileOf(pack);
    final s = pack.traySticker;
    if (s == null) {
      if (await tray.exists()) await tray.delete();
      return;
    }
    final src = fileOf(pack, s);
    if (!await src.exists()) return;
    try {
      final png = await StickerRenderer.trayPng(await src.readAsBytes());
      await tray.writeAsBytes(png, flush: true);
    } catch (e) {
      debugPrint('Icône du pack impossible : $e');
    }
  }

  /// Écriture atomique : le ContentProvider ne lit jamais un JSON à moitié écrit.
  Future<void> _persist() async {
    final tmp = File('${_contentsFile.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'version': 2,
        'lastPackId': lastPackId,
        'preferredWhatsApp': _preferredWhatsApp,
        if (_seenWhatsApp.isNotEmpty) 'seenWhatsApp': _seenWhatsApp,
        'packs': packs.map((p) => p.toJson()).toList(),
      }),
      flush: true,
    );
    await tmp.rename(_contentsFile.path);
  }

  /// Sauvegarde groupée après un import en lot (une seule réécriture).
  Future<void> commitBatch(StickerPack pack) => save(pack);
}
