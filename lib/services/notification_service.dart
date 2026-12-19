import 'package:arise_and_shine/firebase_options.dart';
import 'package:arise_and_shine/entry_point.dart';
import 'package:arise_and_shine/screens/home/events/events.dart';
import 'package:arise_and_shine/screens/home/home.dart';
import 'package:arise_and_shine/screens/live_tv/live_service.dart';
import 'package:arise_and_shine/screens/media/announcements_screen.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

const _notificationTopics = <String>[
  'live_service',
  'ministry_updates',
  'events',
];

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  // Notification messages are displayed by the operating system while the
  // app is in the background. Data is handled when the user taps the message.
  debugPrint(
      'Background notification received: ${message.messageId ?? 'unknown'}');
}

class NotificationService {
  NotificationService._();

  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static RemoteMessage? _pendingMessage;
  static bool _navigationReady = false;
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    // Keep push notifications out of the Apple build for now while the app is
    // being reviewed. Android and the backend continue to use FCM normally.
    if (defaultTargetPlatform == TargetPlatform.iOS) return;

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    await _subscribeToTopics();
    await _registerDevice();

    FirebaseMessaging.onMessage.listen(_showForegroundNotification);
    FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) _handleNotificationTap(initialMessage);
  }

  static Future<void> _subscribeToTopics() async {
    for (final topic in _notificationTopics) {
      try {
        await _messaging.subscribeToTopic(topic);
      } catch (error) {
        debugPrint('Unable to subscribe to notification topic $topic: $error');
      }
    }
  }

  static Future<void> _registerDevice() async {
    try {
      // Calling getToken registers this app installation with FCM. The token
      // is intentionally not printed or exposed in the UI.
      await _messaging.getToken();
      _messaging.onTokenRefresh.listen((_) async {
        await _subscribeToTopics();
      });
    } catch (error) {
      debugPrint('Unable to register this device for notifications: $error');
    }
  }

  static void markNavigationReady() {
    _navigationReady = true;
    final message = _pendingMessage;
    _pendingMessage = null;
    if (message != null) _openNotificationDestination(message);
  }

  static void _handleNotificationTap(RemoteMessage message) {
    if (!_navigationReady) {
      _pendingMessage = message;
      return;
    }
    _openNotificationDestination(message);
  }

  static Future<void> _showForegroundNotification(RemoteMessage message) async {
    await SystemSound.play(SystemSoundType.alert);
    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        'Arise and Shine';
    final body = message.notification?.body ??
        message.data['body']?.toString() ??
        'You have a new ministry update.';
    Get.snackbar(
      title,
      body,
      snackPosition: SnackPosition.TOP,
      duration: const Duration(seconds: 6),
      margin: const EdgeInsets.all(12),
      onTap: (_) => _handleNotificationTap(message),
    );
  }

  static void _openNotificationDestination(RemoteMessage message) {
    final data = message.data;
    final destination =
        '${data['route'] ?? ''} ${data['screen'] ?? ''} ${data['type'] ?? ''} ${data['topic'] ?? ''} ${message.from ?? ''}'
            .toLowerCase();

    if (destination.contains('announcement')) {
      final announcementId = data['announcementId']?.toString().trim() ?? '';
      if (announcementId.isEmpty) {
        Get.to(() => const AnnouncementsScreen());
      } else {
        Get.to(() => AnnouncementDetailScreen(
              announcementId: announcementId,
            ));
      }
    } else if (destination.contains('live')) {
      Get.to(
        () => LiveServiceScreen(
          streamUrl: message.data['streamUrl']?.toString(),
        ),
      );
    } else if (destination.contains('event')) {
      Get.to(() => const EventsScreen());
    } else if (destination.contains('ministry') ||
        destination.contains('update') ||
        destination.contains('announcement')) {
      Get.offAll(() => const EntryPoint());
    } else {
      Get.to(() => const HomeScreen());
    }
  }
}
