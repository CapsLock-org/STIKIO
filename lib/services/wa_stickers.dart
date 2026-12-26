import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../l10n/locale_controller.dart';
import '../models/sticker_models.dart';
import 'pack_store.dart';
import 'pack_validator.dart';
import 'sticker_renderer.dart';
import 'webp_animator.dart';
import 'whatsapp_service.dart';

/// Un sticker rangé par WhatsApp dans le téléphone.
class WaSticker {
  const WaSticker({
    required this.id,
    required this.name,
    this.date = 0,
    this.size = 0,
  });

  /// Identifiant Android du fichier (pour le lire).
  final String id;

  /// Nom du fichier : le même après chaque synchronisation.
  final String name;
  final int date;
  final int size;
}

/// D'où viennent les stickers, d'après les étiquettes de WhatsApp (noms de fichiers).
class WaKinds {
  const WaKinds({
    this.created = const {},
    this.official = const {},
    this.packs = const {},
  });

  /// Créés avec WhatsApp, par l'utilisateur ou par quelqu'un qui les lui a envoyés.
  final Set<String> created;

  /// Stickers que WhatsApp propose lui-même.
  final Set<String> official;

  /// Fichier → nom du pack d'où il vient.
  final Map<String, String> packs;
}

/// Pack de WhatsApp reconstitué avec les stickers passés dans les discussions.
class WaPackGroup {
  WaPackGroup(this.name);
  final String name;
  final List<WaSticker> stickers = [];

  /// En dessous, ce sont des stickers isolés plutôt qu'un pack.
  static const int minStickers = 3;

  /// Packs de [stickers], dans l'ordre où ils apparaissent.
  static List<WaPackGroup> of(List<WaSticker> stickers, WaKinds kinds) {
    final groups = <String, WaPackGroup>{};
    for (final s in stickers) {
      final name = kinds.packs[s.name];
      if (name == null) continue;
      groups
          .putIfAbsent(name.toLowerCase(), () => WaPackGroup(name))
          .stickers
          .add(s);
    }
    return [
      for (final g in groups.values)
        if (g.stickers.length >= minStickers) g,
    ];
  }
}

/// Vignette d'un sticker : petite image fixe.
class WaThumb {
  const WaThumb(this.bytes, {this.animated = false});
  final Uint8List bytes;
  final bool animated;
}

/// Résultat du choix du dossier de WhatsApp.
enum WaLinkResult { ok, cancelled, empty, unavailable }

/// L'accès au dossier n'existe plus : il faut le rouvrir.
class WaAccessLost implements Exception {
  const WaAccessLost();
}

/// Stickers déjà présents dans WhatsApp (voir WaStickers.kt). Android seulement :
/// sur iPhone, aucune appli ne peut ouvrir les fichiers de WhatsApp.
class WaStickers {
  WaStickers._();

  static const MethodChannel _channel = MethodChannel(
    'com.capslockdev.stikio/wa_stickers',
  );

  static bool get supported => WhatsAppService.supported;

  static Future<T?> _call<T>(
    String method,
    WhatsAppTarget app, [
    Map<String, Object?> args = const {},
  ]) async {
    try {
      return await _channel.invokeMethod<T>(method, {
        'package': app.packageName,
        ...args,
      });
    } on PlatformException catch (e) {
      if (e.code == 'DENIED') throw const WaAccessLost();
      rethrow;
    }
  }

  /// L'utilisateur a déjà ouvert le dossier de [app] à Stikio.
  static Future<bool> isLinked(WhatsAppTarget app) async =>
      supported && (await _call<bool>('isLinked', app) ?? false);

  /// Ouvre le sélecteur d'Android sur le dossier des stickers de [app].
  static Future<WaLinkResult> link(WhatsAppTarget app) async {
    final r = await _call<String>('link', app);
    return WaLinkResult.values.asNameMap()[r] ?? WaLinkResult.unavailable;
  }

  /// Tous les stickers de [app], les fichiers les plus récents d'abord.
  static Future<List<WaSticker>> list(WhatsAppTarget app) async {
    final res = await _call<List<Object?>>('list', app) ?? const [];
    return [
      for (final e in res)
        if (e is Map)
          WaSticker(
            id: e['id'] as String,
            name: e['name'] as String,
            date: (e['date'] as num?)?.toInt() ?? 0,
            size: (e['size'] as num?)?.toInt() ?? 0,
          ),
    ];
  }

  /// Lent la première fois (chaque fichier est ouvert), immédiat ensuite.
  /// [newest] : ne lire que les plus récents.
  static Future<WaKinds> kinds(WhatsAppTarget app, {int? newest}) async {
    final r = await _call<Map<Object?, Object?>>('kinds', app, {
      'newest': ?newest,
    });
    Set<String> names(String key) => {
      for (final n in r?[key] as List<Object?>? ?? const []) n as String,
    };
    final packs = r?['packs'] as Map<Object?, Object?>? ?? const {};
    return WaKinds(
      created: names('created'),
      official: names('official'),
      packs: {
        for (final e in packs.entries) e.key as String: e.value as String,
      },
    );
  }

  static Future<Uint8List> read(WhatsAppTarget app, WaSticker s) async {
    final bytes = await _call<Uint8List>('read', app, {'id': s.id});
    if (bytes == null) throw StateError('empty');
    return bytes;
  }

  static Future<WaThumb?> thumb(
    WhatsAppTarget app,
    WaSticker s, {
    int size = 192,
  }) async {
    final r = await _call<Map<Object?, Object?>>('thumb', app, {
      'id': s.id,
      'size': size,
    });
    final bytes = r?['bytes'];
    if (bytes is! Uint8List) return null;
    return WaThumb(bytes, animated: r?['animated'] == true);
  }
}

/// Vignettes de la grille : quelques lectures à la fois, celles qu'on vient de
/// demander d'abord, et rien pour les cases déjà sorties de l'écran.
class WaThumbLoader {
  WaThumbLoader(this.app, {this.maxCached = 600});

  final WhatsAppTarget app;
  final int maxCached;
  static const int _parallel = 3;

  final LinkedHashMap<String, WaThumb> _cache = LinkedHashMap();
  final List<({WaSticker sticker, Completer<WaThumb?> done})> _waiting = [];
  int _running = 0;

  WaThumb? cached(WaSticker s) => _cache[s.id];

  /// La vignette, ou null si elle est illisible ou n'est plus demandée.
  Future<WaThumb?> load(WaSticker s) {
    final hit = _cache.remove(s.id);
    if (hit != null) {
      _cache[s.id] = hit; // redevient la plus récente
      return Future.value(hit);
    }
    final job = (sticker: s, done: Completer<WaThumb?>());
    _waiting.add(job);
    _next();
    return job.done.future;
  }

  /// La case a quitté l'écran avant que sa vignette soit lue.
  void cancel(WaSticker s) {
    _waiting.removeWhere((j) {
      if (j.sticker.id != s.id) return false;
      j.done.complete(null);
      return true;
    });
  }

  void _next() {
    while (_running < _parallel && _waiting.isNotEmpty) {
      final job = _waiting.removeLast();
      _running++;
      unawaited(_run(job.sticker, job.done));
    }
  }

  Future<void> _run(WaSticker s, Completer<WaThumb?> done) async {
    WaThumb? t;
    try {
      t = await WaStickers.thumb(app, s);
    } catch (_) {
      t = null; // fichier supprimé entre-temps, image abîmée…
    }
    if (t != null) {
      _cache[s.id] = t;
      if (_cache.length > maxCached) _cache.remove(_cache.keys.first);
    }
    _running--;
    done.complete(t);
    _next();
  }
}

/// Sticker de WhatsApp prêt à entrer dans un pack.
class PreparedSticker {
  const PreparedSticker(
    this.webp, {
    this.animated = false,
    this.emojis = const [],
    this.hadSound = false,
  });
  final Uint8List webp;
  final bool animated;
  final List<String> emojis;

  /// Il a un son dans WhatsApp, qui le garde dans son espace privé : le fichier
  /// du sticker n'en contient que l'empreinte.
  final bool hadSound;
}

class WaImportResult {
  const WaImportResult({
    required this.added,
    required this.failed,
    required this.packs,
    this.silent = 0,
  });
  final int added;
  final int failed;

  /// Parmi [added], ceux dont le son est resté dans WhatsApp.
  final int silent;

  /// Packs qui ont reçu des stickers, dans l'ordre.
  final List<StickerPack> packs;
}

class WaStickerImport {
  WaStickerImport._();

  /// Un sticker déjà aux normes des packs garde ses pixels d'origine ; un autre
  /// (trop lourd, mauvaise taille, trop long) est refait pour être accepté.
  /// Lève une exception si l'image est illisible.
  static Future<PreparedSticker> prepare(Uint8List bytes) async {
    final info = WebpInfo.parse(bytes);
    if (!info.valid) throw const FormatException('not_webp');
    final emojis = WebpAnimator.emojisOf(bytes);
    final hadSound = WebpAnimator.hasWhatsAppSound(bytes);
    final clean = WebpAnimator.stripMetadata(bytes);
    if (PackValidator.imageFits(clean)) {
      // Une image abîmée ferait refuser tout le pack par WhatsApp.
      (await StickerRenderer.decode(clean)).dispose();
      return PreparedSticker(
        clean,
        animated: info.animated,
        emojis: emojis,
        hadSound: hadSound,
      );
    }

    final decoded = await StickerRenderer.decodeFrames(bytes);
    try {
      final pngs = <Uint8List>[
        for (final f in decoded.frames) await _square(f),
      ];
      if (pngs.length > 1) {
        return PreparedSticker(
          await WebpAnimator.encodeAnimatedFromPngs(
            pngs,
            frameDurationMs: decoded.frameDurationMs,
          ),
          animated: true,
          emojis: emojis,
          hadSound: hadSound,
        );
      }
      return PreparedSticker(
        await StickerRenderer.encodeStaticWebp(pngs.first),
        emojis: emojis,
        hadSound: hadSound,
      );
    } finally {
      for (final f in decoded.frames) {
        f.dispose();
      }
    }
  }

  /// [image] entière, centrée dans un carré transparent de 512 px (PNG).
  static Future<Uint8List> _square(ui.Image image) async {
    const side = StickerRenderer.stickerSize;
    final w = image.width.toDouble();
    final h = image.height.toDouble();
    final k = side / (w > h ? w : h);
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawImageRect(
      image,
      ui.Rect.fromLTWH(0, 0, w, h),
      ui.Rect.fromLTWH((side - w * k) / 2, (side - h * k) / 2, w * k, h * k),
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    final out = await rec.endRecording().toImage(side, side);
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    out.dispose();
    return data!.buffer.asUint8List();
  }

  /// Ajoute [stickers] à [pack], puis à de nouveaux packs quand il est plein
  /// ([overflow]), sinon s'arrête là. [cancelled] est relu avant chaque sticker ;
  /// ceux déjà ajoutés restent.
  static Future<WaImportResult> run({
    required PackStore store,
    required StickerPack pack,
    required List<WaSticker> stickers,
    required Future<Uint8List> Function(WaSticker) read,
    bool overflow = false,
    void Function(int done)? onProgress,
    bool Function()? cancelled,
  }) async {
    var added = 0;
    var failed = 0;
    var silent = 0;
    var target = pack;
    var pending = false; // des stickers de [target] restent à enregistrer
    final packs = <StickerPack>[];
    try {
      for (var i = 0; i < stickers.length; i++) {
        if (cancelled?.call() ?? false) break;
        if (target.isFull && !overflow) break;
        try {
          final ready = await prepare(await read(stickers[i]));
          if (target.isFull) {
            if (pending) await store.commitBatch(target);
            pending = false;
            target = await store.createPack(
              name: nextPackName(store, pack.name),
              publisher: pack.publisher,
            );
          }
          await store.addSticker(
            target,
            webp: ready.webp,
            animated: ready.animated,
            emojis: ready.emojis,
            origin: stickers[i].name,
            persist: false,
          );
          pending = true;
          added++;
          if (ready.hadSound) silent++;
          if (!packs.contains(target)) packs.add(target);
        } on WaAccessLost {
          rethrow;
        } catch (e) {
          debugPrint('Sticker WhatsApp illisible : $e');
          failed++;
        }
        onProgress?.call(i + 1);
      }
    } finally {
      if (pending) await store.commitBatch(target);
    }
    return WaImportResult(
      added: added,
      failed: failed,
      silent: silent,
      packs: packs,
    );
  }

  /// [base] s'il est libre, sinon le numéro suivant : « WhatsApp 2 », « WhatsApp 3 »…
  static String nextPackName(PackStore store, [String? base]) =>
      store.freeName(base ?? tr.waStickersPack);
}
