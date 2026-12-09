import 'package:flutter/material.dart';

import 'screens/packs_screen.dart';
import 'services/pack_store.dart';
import 'theme/stikio_theme.dart';
import 'widgets/stikio_widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final PackStore _store = PackStore();
  late final Future<void> _init = _store.init();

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
          return PacksScreen(store: _store);
        },
      ),
    );
  }
}
