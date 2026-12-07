import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class Notifications {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> init() async {
    if (_ready) return;
    try {
      await _plugin.initialize(
        const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Notifications init failed: $e');
    }
  }

  /// "Welcome to Food Scanner" notification, shown once after sign-up.
  /// Asks for notification permission first (Android 13+).
  static Future<void> showWelcome(String firstName) async {
    try {
      await init();
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
      final name = firstName.trim();
      await _plugin.show(
        1,
        name.isEmpty ? 'Welcome to Food Scanner!' : 'Welcome to Food Scanner, $name!',
        'Scan any food barcode to see its ingredients, health score and healthier choices.',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'welcome',
            'Welcome',
            channelDescription: 'Welcome message after signing up',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    } catch (e) {
      debugPrint('Welcome notification failed: $e');
    }
  }
}
