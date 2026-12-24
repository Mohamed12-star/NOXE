import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'auth/auth_controller.dart';
import 'firebase_options.dart';
import 'l10n/locale_controller.dart';
import 'screens/root_screen.dart';
import 'screens/sign_in_screen.dart';
import 'services/push_service.dart';
import 'services/referral_link.dart';
import 'services/vip_controller.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Show something right away; Firebase & Google start up in the background.
  runApp(const _Bootstrap());
}

/// Starts Firebase and Google Sign-In (in parallel), showing the orange
/// welcome background meanwhile so the app appears instantly.
class _Bootstrap extends StatefulWidget {
  const _Bootstrap();

  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() => _failed = false);
    try {
      await Future.wait([
        Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform),
        initializeGoogleSignIn(),
        // Lien de parrainage (?ref=CODE) : gardé jusqu'à la connexion.
        ReferralLink.captureFromUrl().catchError((_) {}),
      ]);
      authController.listenToAuthChanges();
      vipController.listenToAuth();
      appLocale.restore();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return const NoxeApp();
    return Directionality(
      textDirection: TextDirection.ltr,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFE8590C), Color(0xFF160800)],
          ),
        ),
        child: Center(
          child: _failed
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Démarrage impossible.\nVérifiez votre connexion internet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(onPressed: _start, child: const Text('Réessayer')),
                  ],
                )
              : null,
        ),
      ),
    );
  }
}

class NoxeApp extends StatelessWidget {
  const NoxeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appLocale,
      builder: (context, _) {
        return MaterialApp(
          title: 'N23 Pronos',
          scaffoldMessengerKey: pushService.messengerKey,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          // Écran de connexion (Google) tant que personne n'est connecté.
          home: ListenableBuilder(
            listenable: authController,
            builder: (context, _) {
              return authController.currentUser == null ? const SignInScreen() : const RootScreen();
            },
          ),
          builder: (context, child) {
            return Directionality(
              textDirection: appLocale.current.code == 'ar' ? TextDirection.rtl : TextDirection.ltr,
              child: child!,
            );
          },
        );
      },
    );
  }
}
