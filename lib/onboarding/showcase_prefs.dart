import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Flags locaux du tour Showcase (hors git, sur l’appareil).
abstract final class ShowcasePrefs {
  static const _fileName = 'showcase_flags.txt';
  static const _homeTour = 'home_tour_v1';

  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/$_fileName');
  }

  static Future<Set<String>> _read() async {
    final f = await _file();
    if (!await f.exists()) return {};
    final lines = await f.readAsLines();
    return lines.map((l) => l.trim()).where((l) => l.isNotEmpty).toSet();
  }

  static Future<void> _write(Set<String> flags) async {
    final f = await _file();
    await f.writeAsString('${flags.join('\n')}\n');
  }

  static Future<bool> hasSeenHomeTour() async {
    final flags = await _read();
    return flags.contains(_homeTour);
  }

  static Future<void> markHomeTourSeen() async {
    final flags = await _read();
    if (flags.add(_homeTour)) await _write(flags);
  }
}
