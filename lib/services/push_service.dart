import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// Push notifications (Firebase Cloud Messaging).
///
/// Every signed-in user is subscribed to the topic `all`. The admin sends a
/// campaign from the Firebase console (Messaging > Nouvelle campagne >
/// Notification, cible : sujet « all »). When the app is closed or in the
/// background, Android shows the notification by itself; when it is open, it
/// is shown as a banner (see [messengerKey]).
class PushService {
  static const topic = 'all';

  /// Lets the app show a banner for a message received while it is open.
  final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  bool _started = false;

  Future<void> start(BuildContext context) async {
    // Web (PWA) : les abonnements aux sujets FCM n'existent pas côté navigateur.
    if (_started || kIsWeb) return;
    _started = true;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.getNotificationSettings();
      if (settings.authorizationStatus == AuthorizationStatus.notDetermined) {
        // Android 13+: explain first, then show the system permission window.
        if (!context.mounted) {
          _started = false;
          return;
        }
        final accepted = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Restez informé'),
            content: const Text(
              'Activez les notifications pour recevoir les nouveaux pronostics '
              "et les annonces de N23 Pronos, même quand l'application est fermée.",
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Plus tard'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Activer'),
              ),
            ],
          ),
        );
        if (accepted != true) {
          _started = false; // ask again next time the app opens
          return;
        }
        await messaging.requestPermission();
      }
      await messaging.subscribeToTopic(topic);
      FirebaseMessaging.onMessage.listen(_onForeground);
    } catch (_) {
      // Notifications are optional: never block the app.
      _started = false;
    }
  }

  void _onForeground(RemoteMessage message) {
    final n = message.notification;
    final text = [n?.title, n?.body].whereType<String>().where((s) => s.isNotEmpty).join(' — ');
    if (text.isEmpty) return;
    messengerKey.currentState?.showSnackBar(SnackBar(
      content: Text(text),
      duration: const Duration(seconds: 6),
    ));
  }
}

final PushService pushService = PushService();
