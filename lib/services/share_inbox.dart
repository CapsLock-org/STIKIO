import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'whatsapp_service.dart';

/// Image, vidéo ou lien reçu par le menu « Partager » d'Android.
///
/// Le fichier est une copie dans le cache de l'appli (dossier à usage unique),
/// supprimée après usage comme celles du sélecteur de galerie. Un lien n'est
/// jamais ouvert ni téléchargé : Stikio explique comment enregistrer la vidéo.
class SharedMedia {
  const SharedMedia({this.path, this.isVideo = false, this.link, this.error});

  final String? path;
  final bool isVideo;

  /// Lien partagé (TikTok, Instagram…), sans fichier.
  final String? link;

  /// Nom de l'appli d'où vient [link], ou null si inconnue.
  String? get linkSource {
    final host = Uri.tryParse(link ?? '')?.host.toLowerCase() ?? '';
    bool on(String domain) => host == domain || host.endsWith('.$domain');
    if (on('tiktok.com')) return 'TikTok';
    if (on('instagram.com')) return 'Instagram';
    if (on('youtube.com') || on('youtu.be')) return 'YouTube';
    if (on('facebook.com') || on('fb.watch')) return 'Facebook';
    if (on('snapchat.com')) return 'Snapchat';
    if (on('x.com') || on('twitter.com')) return 'X';
    return null;
  }

  /// « type », « size », « space » ou « read » quand le fichier n'a pas pu être copié.
  final String? error;

  /// Texte court à montrer quand [error] est renseigné.
  String get errorMessage => switch (error) {
        'type' => 'Partage une image ou une vidéo.',
        'size' => 'Vidéo trop lourde (plus de 500 Mo).',
        'space' => 'Pas assez de place sur le téléphone.',
        _ => 'Impossible d’ouvrir ce fichier.',
      };

  static SharedMedia? fromMap(Map<Object?, Object?>? map) {
    if (map == null) return null;
    final link = map['url'];
    if (map['kind'] == 'link' && link is String && link.isNotEmpty) {
      return SharedMedia(link: link);
    }
    final path = map['path'];
    if (path is String && path.isNotEmpty) {
      return SharedMedia(path: path, isVideo: map['kind'] == 'video');
    }
    return SharedMedia(error: map['error'] as String? ?? 'read');
  }
}

/// Boîte de réception des partages : Android garde le dernier fichier reçu,
/// l'accueil le reprend à l'ouverture et à chaque nouveau partage.
class ShareInbox {
  static const MethodChannel _channel = MethodChannel('com.capslockdev.stikio/share');

  /// Tests : force la présence du canal Android.
  @visibleForTesting
  static bool? debugSupported;

  static bool get _supported => debugSupported ?? WhatsAppService.supported;

  /// [onArrived] est appelé quand un partage arrive, appli ouverte. Null : arrêter.
  static void listen(VoidCallback? onArrived) {
    if (!_supported) return;
    _channel.setMethodCallHandler(onArrived == null
        ? null
        : (call) async {
            if (call.method == 'onSharedMedia') onArrived();
          });
  }

  /// Un partage arrive (copie en cours) ou attend d'être repris.
  static Future<bool> hasIncoming() async {
    if (!_supported) return false;
    try {
      return await _channel.invokeMethod<bool>('hasIncomingShare') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Passe Stikio en arrière-plan : l'appli d'où vient le partage revient.
  static Future<bool> moveToBack() async {
    if (!_supported) return false;
    try {
      return await _channel.invokeMethod<bool>('moveToBack') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Le partage en attente (une seule fois), ou null.
  static Future<SharedMedia?> take() async {
    if (!_supported) return null;
    try {
      final map = await _channel.invokeMethod<Map<Object?, Object?>>('takeSharedMedia');
      return SharedMedia.fromMap(map);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
