import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:what_did_you_press/features/app_state.dart';
import 'package:what_did_you_press/features/menu.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/firebase_options.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:what_did_you_press/services/service_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Uses the live project by default; pass
  // --dart-define=USE_FIREBASE_EMULATORS=true for local emulators.
  const useEmulators = bool.fromEnvironment('USE_FIREBASE_EMULATORS');
  if (useEmulators) {
    final defaultHost =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : '127.0.0.1';
    const configuredHost = String.fromEnvironment('FIREBASE_EMULATOR_HOST');
    final host = configuredHost.isEmpty ? defaultHost : configuredHost;
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
  }

  runApp(const ProviderScope(child: MainApp()));
}

class MainApp extends ConsumerStatefulWidget {
  const MainApp({super.key});
  @override
  ConsumerState<MainApp> createState() => _MainAppState();
}

class _MainAppState extends ConsumerState<MainApp> {
  @override
  void initState() {
    super.initState();
    ref.listenManual(settingsProvider, (_, next) {
      final enabled = next.asData?.value.bombAlerts ?? false;
      final service = ref.read(nearbyAlertServiceProvider);
      enabled ? service.start() : service.stop();
    }, fireImmediately: true);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WDYP',
      theme: AppTheme.darkTheme,
      home: const MenuPage(),
    );
  }
}
