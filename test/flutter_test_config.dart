import 'dart:async';
import 'dart:ui';

import 'package:stikio/l10n/locale_controller.dart';

/// Les tests vérifient les textes français.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  LocaleController.instance.debugChoice = const Locale('fr');
  await testMain();
}
