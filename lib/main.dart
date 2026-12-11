import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import 'screens/packs_screen.dart';
import 'services/media_import.dart';
import 'services/pack_store.dart';
import 'services/sound_library.dart';
import 'theme/stikio_theme.dart';
import 'widgets/stikio_widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Galerie d'Android (grille de photos et vidéos, comme dans WhatsApp) au lieu
  // de l'explorateur de fichiers « Récents ».
  final picker = ImagePickerPlatform.instance;
  if (picker is ImagePickerAndroid) picker.useAndroidPhotoPicker = true;
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final PackStore _store = PackStore();
  final SoundLibrary _sounds = SoundLibrary();
  late final Future<void> _init = Future.wait([_store.init(), _sounds.init()]);

  @override
  void initState() {
    super.initState();
    // Copies de vidéos / photos laissées en cache par une séance interrompue.
    unawaited(MediaImport.sweepPickerCache());
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Stikio by CAPSLOCK',
      debugShowCheckedModeBanner: false,
      theme: buildStikioTheme(),
      home: FutureBuilder<void>(
        future: _init,
        builder: (context, snap) {
          if (snap.hasError) {
            return Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const StikioMark(size: 56),
                      const SizedBox(height: 16),
                      Text(
                        'Erreur au démarrage :\n${snap.error}',
                        textAlign: TextAlign.center,
                        style: StikioTypography.body(context),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          if (snap.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StikioLogo(markSize: 48, fontSize: 38, showByline: true),
                    SizedBox(height: 24),
                    CircularProgressIndicator(color: StikioColors.violet),
                  ],
                ),
              ),
            );
          }
          return PacksScreen(store: _store, sounds: _sounds);
        },
      ),
    );
  }
}
