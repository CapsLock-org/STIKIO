import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_localizations.dart';

/// Langue de l'appli : celle du téléphone par défaut, ou un choix enregistré.
///
/// Accessible aussi hors des widgets (services, messages d'erreur) via [tr].
class LocaleController extends ChangeNotifier {
  LocaleController._();
  static final LocaleController instance = LocaleController._();

  static const _fileName = 'language.txt';

  /// `null` = suivre le téléphone.
  Locale? _choice;
  Locale? get choice => _choice;

  /// Impose la langue sans toucher au disque (tests).
  @visibleForTesting
  set debugChoice(Locale? l) => _choice = l;

  /// Langue réellement utilisée (français par défaut si le téléphone parle autre chose).
  Locale get effective {
    final c = _choice;
    if (c != null) return c;
    final sys = PlatformDispatcher.instance.locale.languageCode;
    return AppLocalizations.supportedLocales.any((l) => l.languageCode == sys)
        ? Locale(sys)
        : const Locale('fr');
  }

  Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/$_fileName');

  Future<void> load() async {
    try {
      final f = await _file();
      if (await f.exists()) {
        final code = (await f.readAsString()).trim();
        if (AppLocalizations.supportedLocales.any(
          (l) => l.languageCode == code,
        )) {
          _choice = Locale(code);
        }
      }
    } catch (_) {
      // Lecture impossible : on suit la langue du téléphone.
    }
    notifyListeners();
  }

  Future<void> set(Locale? locale) async {
    _choice = locale;
    notifyListeners();
    try {
      final f = await _file();
      if (locale == null) {
        if (await f.exists()) await f.delete();
      } else {
        await f.writeAsString(locale.languageCode);
      }
    } catch (_) {
      // Non enregistré : le choix vaut pour cette séance.
    }
  }
}

/// Textes dans la langue courante, utilisables sans [BuildContext].
AppLocalizations get tr =>
    lookupAppLocalizations(LocaleController.instance.effective);

extension L10nContext on BuildContext {
  AppLocalizations get l => AppLocalizations.of(this);
}
