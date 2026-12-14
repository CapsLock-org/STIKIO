import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../l10n/locale_controller.dart';
import '../theme/stikio_theme.dart';

/// Choix de la langue : téléphone, français ou anglais.
Future<void> showLanguageSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      final l = AppLocalizations.of(ctx);
      final ctrl = LocaleController.instance;
      Widget row(String label, Locale? value, IconData icon) {
        final selected = ctrl.choice?.languageCode == value?.languageCode;
        return ListTile(
          leading: Icon(icon, color: StikioColors.encre),
          title: Text(label),
          trailing: selected
              ? const Icon(Icons.check_rounded, color: StikioColors.violet)
              : null,
          onTap: () {
            ctrl.set(value);
            Navigator.pop(ctx);
          },
        );
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            row(l.languageSystem, null, Icons.smartphone_rounded),
            row(l.languageFrench, const Locale('fr'), Icons.language_rounded),
            row(l.languageEnglish, const Locale('en'), Icons.language_rounded),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}
