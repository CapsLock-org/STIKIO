import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import 'l10n/app_localizations.dart';
import 'l10n/locale_controller.dart';
import 'onboarding/onboarding.dart';
import 'screens/packs_screen.dart';
import 'services/app_log.dart';
import 'services/media_import.dart';
import 'services/pack_store.dart';
import 'services/sound_library.dart';
import 'theme/stikio_theme.dart';
import 'widgets/brand_splash.dart';
import 'widgets/stikio_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppLog.init();
  // Bord à bord, comme Android 15 l'impose déjà : l'appli dessine aussi sous
  // la barre de gestes (StikioSystemBars la rend transparente).
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // Tous les écrans sont dessinés pour le téléphone tenu debout.
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Galerie d'Android (grille de photos et vidéos, comme dans WhatsApp) au lieu
  // de l'explorateur de fichiers « Récents ».
  final picker = ImagePickerPlatform.instance;
  if (picker is ImagePickerAndroid) picker.useAndroidPhotoPicker = true;
  // Polices incluses dans l'appli (assets/google_fonts) : jamais de téléchargement.
  // (Internet ne sert qu'aux mises à jour Shorebird.)
  GoogleFonts.config.allowRuntimeFetching = false;
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final PackStore _store = PackStore();
  final SoundLibrary _sounds = SoundLibrary();
  late final Future<void> _init = Future.wait([
    _store.init(),
    _sounds.init(),
    LocaleController.instance.load(),
  ]);

  /// Splash animé du démarrage à froid, qui prend la suite de l'écran natif
  /// (le web n'a pas d'écran natif).
  bool _showSplash = !kIsWeb;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Guides de prise en main (une seule fois chacun).
    Onboarding.register();
    // Copies de vidéos / photos laissées en cache par une séance interrompue.
    unawaited(MediaImport.sweepPickerCache());
    // Packs créés avant l'API des sons WhatsApp : leurs sons sont convertis,
    // puis WhatsApp les relit s'il sait désormais les jouer.
    _afterInit(() async {
      await _store.migrateWhatsAppSounds();
      await _store.syncWhatsAppVersions();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Retour après une mise à jour de WhatsApp (Play Store).
    if (state == AppLifecycleState.resumed) {
      _afterInit(_store.syncWhatsAppVersions);
    }
  }

  void _afterInit(Future<void> Function() job) {
    unawaited(
      _init.then((_) => job()).catchError((Object e) {
        debugPrint('Sons WhatsApp : $e');
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LocaleController.instance,
      builder: (context, _) => _buildApp(context),
    );
  }

  Widget _buildApp(BuildContext context) {
    return MaterialApp(
      title: 'Stikio by CAPSLOCK',
      locale: LocaleController.instance.effective,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      debugShowCheckedModeBanner: false,
      theme: buildStikioTheme(),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: StikioSystemBars.app,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ?child,
            if (_showSplash)
              BrandSplash(
                ready: _init,
                onDone: () => setState(() => _showSplash = false),
              ),
          ],
        ),
      ),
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
                        '${tr.startupError}\n${snap.error}',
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
          return PacksScreen(
            store: _store,
            sounds: _sounds,
            // Après le splash : le tour d'accueil peut démarrer.
            tourReady: !_showSplash,
          );
        },
      ),
    );
  }
}
