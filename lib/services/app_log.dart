import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Journal de l'appli : tout ce que l'appli écrit (debugPrint) et ses erreurs,
/// gardés dans un fichier pour les envoyer quand quelque chose ne va pas
/// (utile sur iPhone, où l'on n'a pas `adb logcat`).
class AppLog {
  AppLog._();

  static const _name = 'stikio.log';
  static const _maxBytes = 512 * 1024;

  static File? _file;
  static IOSink? _sink;
  static DebugPrintCallback? _previousPrint;

  /// À appeler une fois, au démarrage.
  static Future<void> init() async {
    if (kIsWeb || _sink != null) return;
    try {
      final dir = await getApplicationSupportDirectory();
      final f = File('${dir.path}/$_name');
      if (await f.exists() && await f.length() > _maxBytes) {
        // Garde la fin du journal : l'essentiel est dans les dernières lignes.
        final old = File('${dir.path}/$_name.1');
        if (await old.exists()) await old.delete();
        await f.rename(old.path);
      }
      _file = File('${dir.path}/$_name');
      _sink = _file!.openWrite(mode: FileMode.append);
    } catch (_) {
      return; // pas de journal, l'appli fonctionne quand même
    }
    write(
      '--- démarrage ${DateTime.now().toIso8601String()} · ${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    );

    _previousPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) write(message);
      _previousPrint?.call(message, wrapWidth: wrapWidth);
    };

    final previousFlutterError = FlutterError.onError;
    FlutterError.onError = (details) {
      write(
        'ERREUR Flutter : ${details.exceptionAsString()}\n${details.stack}',
      );
      previousFlutterError?.call(details);
    };
    final previousPlatformError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      write('ERREUR : $error\n$stack');
      return previousPlatformError?.call(error, stack) ?? false;
    };
  }

  /// Ajoute une ligne horodatée.
  static void write(String line) {
    final sink = _sink;
    if (sink == null) return;
    try {
      sink.writeln('${DateTime.now().toIso8601String()}  $line');
    } catch (_) {
      // Journal indisponible : on ignore.
    }
  }

  /// Envoie le journal par la feuille de partage (Messages, Mail, AirDrop…).
  static Future<void> share() async {
    final f = _file;
    if (f == null) return;
    await _sink?.flush();
    if (!await f.exists()) return;
    await SharePlus.instance.share(
      ShareParams(files: [XFile(f.path)], text: 'Stikio log'),
    );
  }
}
