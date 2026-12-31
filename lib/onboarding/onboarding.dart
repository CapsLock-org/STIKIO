import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:showcaseview/showcaseview.dart';

/// Guides de prise en main, chacun montré une seule fois.
///
/// Le premier lancement enchaîne la création du premier sticker :
/// [home] (accueil) → [create] (feuille Créer) → [editor] (studio) → [pack]
/// (pack, puis WhatsApp). Chaque guide démarre à la première ouverture de son
/// écran ; [sounds] attend la première visite de l'onglet Sons.
enum Guide { home, create, editor, pack, sounds }

/// Lance les guides (ShowcaseView) et retient ceux déjà vus.
///
/// Un guide est noté « vu » dès qu'il démarre : fermer l'appli au milieu ne le
/// relance pas. « Passer tout » coupe tous les guides, présents et à venir.
abstract final class Onboarding {
  static const _fileName = 'showcase_flags.txt';
  static const _skipAll = 'skip_all_v2';

  /// Nouveauté annoncée en ce moment (« Quoi de neuf »). À renommer pour chaque
  /// nouvelle annonce : un patch ne change pas le numéro de version de l'appli.
  static const _news = 'news_video_sound';
  static String _flag(Guide g) => '${g.name}_v2';

  /// Tests : dossier des préférences (sinon le dossier support de l'appli).
  @visibleForTesting
  static Future<Directory> Function()? debugDirectory;

  static Set<String>? _flags;
  static bool _registered = false;

  /// Guide en cours, et ce qu'il faut faire quand il se termine (« Suivant »
  /// sur la dernière bulle). Rien quand l'utilisateur passe ou touche la cible.
  static Guide? _running;
  static VoidCallback? _onFinish;

  /// Les guides sont branchés (sinon les bulles laissent le widget tel quel).
  static bool get isRegistered => _registered;

  /// Guide affiché en ce moment (null si aucun).
  static Guide? get running => _running;

  /// À appeler une fois, au démarrage de l'appli.
  static void register() {
    if (_registered) return;
    ShowcaseView.register(
      blurValue: 0.8,
      // Un toucher à côté ne doit pas faire perdre une étape : on choisit
      // « Passer tout », « Suivant » ou la cible.
      disableBarrierInteraction: true,
      enableAutoScroll: true,
      semanticEnable: true,
      onFinish: _finished,
      onDismiss: (_) => _clear(),
    );
    _registered = true;
  }

  static Future<File> _file() async {
    final dir = await (debugDirectory ?? getApplicationSupportDirectory)();
    return File('${dir.path}/$_fileName');
  }

  static Future<Set<String>> _read() async {
    final cached = _flags;
    if (cached != null) return cached;
    var flags = <String>{};
    try {
      final f = await _file();
      if (await f.exists()) {
        flags = (await f.readAsLines())
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toSet();
      }
    } catch (_) {
      // Lecture impossible : on considère qu'aucun guide n'a été vu.
    }
    return _flags = flags;
  }

  static Future<void> _add(Iterable<String> added) async {
    final flags = await _read();
    if (!added.any(flags.add)) return;
    try {
      final f = await _file();
      await f.writeAsString('${flags.join('\n')}\n');
    } catch (_) {
      // Écriture impossible : le guide reste vu pour cette séance.
    }
  }

  /// Le guide [g] n'a encore jamais été montré (ni « Passer tout »).
  static Future<bool> isPending(Guide g) async {
    final flags = await _read();
    return !flags.contains(_skipAll) && !flags.contains(_flag(g));
  }

  /// La nouveauté est à annoncer : vrai une seule fois, après une mise à jour.
  /// Jamais à la première installation, où les guides montrent déjà tout.
  static Future<bool> takeNews() async {
    if ((await _read()).contains(_news)) return false;
    final updated = !await isPending(Guide.home);
    await _add([_news]);
    return updated;
  }

  /// Montre [g] sur les [keys] affichées, une seule fois dans la vie de l'appli.
  /// [onFinish] suit la dernière bulle (pour enchaîner sur l'étape suivante).
  static Future<bool> start(
    Guide g,
    List<GlobalKey> keys, {
    VoidCallback? onFinish,
    Duration delay = const Duration(milliseconds: 350),
  }) async {
    if (!_registered || _running != null || !await isPending(g)) return false;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (_running != null) return false;
    final view = ShowcaseView.get();
    final shown = [
      for (final k in keys)
        if (view.isTargetRendered(k)) k,
    ];
    if (shown.isEmpty) return false;
    await _add([_flag(g)]);
    _running = g;
    _onFinish = onFinish;
    view.startShowCase(shown);
    return true;
  }

  /// « Passer tout » : plus aucun guide, ni maintenant ni plus tard.
  static Future<void> skipAll() async {
    _onFinish = null;
    if (_running != null) ShowcaseView.get().dismiss();
    _clear();
    await _add([_skipAll, for (final g in Guide.values) _flag(g)]);
  }

  /// Fin du guide parce que l'utilisateur a touché la cible : [action] fait ce
  /// que fait le bouton (ex. ouvrir « Créer ») et la suite du guide prend le relais.
  static void leaveFor(VoidCallback action) {
    _onFinish = null;
    if (_running != null) ShowcaseView.get().dismiss();
    _clear();
    action();
  }

  static void _finished() {
    final next = _onFinish;
    _clear();
    next?.call();
  }

  static void _clear() {
    _running = null;
    _onFinish = null;
  }

  /// Tests : oublie l'état en mémoire.
  @visibleForTesting
  static void debugReset() {
    _flags = null;
    _clear();
    if (_registered) {
      ShowcaseView.get().unregister();
      _registered = false;
    }
  }
}
