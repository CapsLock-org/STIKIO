import 'package:flutter/services.dart';

import 'ios_whatsapp.dart';

/// Page de confidentialité : les boutiques d'applications demandent un lien dans
/// l'appli, pas seulement sur la fiche.
abstract final class PrivacyPage {
  static const String host = 'paisible-cf0fa.web.app';

  /// La page contient le français puis l'anglais (ancre `en`).
  static String urlFor(String language) =>
      language == 'fr' ? 'https://$host/' : 'https://$host/#en';

  /// Ouvre la page dans le navigateur. Faux si ce n'est pas possible : l'adresse
  /// est alors copiée.
  static Future<bool> open(String language) async {
    final url = urlFor(language);
    if (await IosWhatsApp.openPage(url)) return true;
    await Clipboard.setData(ClipboardData(text: url));
    return false;
  }
}
