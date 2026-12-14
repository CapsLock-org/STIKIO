import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `Semantics(excludeSemantics: true)` retire aussi le toucher de son enfant :
/// un bouton ainsi annoncé doit porter son propre `onTap`, sinon TalkBack
/// le lit mais ne peut pas l'activer.
void main() {
  test('chaque bouton à semantics exclues reste activable par TalkBack', () {
    final missing = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    for (final file in files) {
      final src = file.readAsStringSync();
      for (final m in RegExp(r'\bSemantics\(').allMatches(src)) {
        // Arguments du constructeur jusqu'à « child: » (le widget enfant).
        final end = src.indexOf('child:', m.end);
        if (end < 0) continue;
        final args = src.substring(m.end, end);
        if (!args.contains('excludeSemantics: true') ||
            !args.contains('button: true')) {
          continue;
        }
        if (!args.contains('onTap:')) {
          final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
          missing.add('${file.path}:$line');
        }
      }
    }
    expect(missing, isEmpty, reason: 'Semantics sans onTap : $missing');
  });
}
