import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:logger/logger.dart';

import '../navigation/app_navigator.dart';
import '../network/api_client.dart';
import '../../features/notification/data/datasources/notification_remote_data_source.dart';
import '../../features/notification/data/notification_settings_storage.dart';

class PushNotificationService {
  PushNotificationService._internal();
  static final PushNotificationService _instance =
      PushNotificationService._internal();
  factory PushNotificationService() => _instance;

  static const String channelId = 'sleman_akses_reports';
  static const String channelName = 'Status Laporan';
  static const String channelDescription =
      'Notifikasi status validasi laporan Sleman Akses';
  static const String silentChannelId = 'sleman_akses_reports_silent';
  static const String silentChannelName = 'Status Laporan (Senyap)';
  static const String silentChannelDescription =
      'Notifikasi status validasi laporan tanpa suara';

  final Logger _logger = Logger();
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final NotificationRemoteDataSource _notificationRemote =
      NotificationRemoteDataSource();

  bool _initialized = false;
  bool _listenersAttached = false;
  bool _pendingOpenNotifications = false;
  String? _currentToken;
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;
  StreamSubscription<String>? _tokenRefreshSubscription;

  final ValueNotifier<int> foregroundMessageTick = ValueNotifier<int>(0);

  bool get isInitialized => _initialized;

  Future<void> initialize() async {
    if (_initialized) return;

    final apiKey = dotenv.env['FIREBASE_API_KEY']?.trim() ?? '';
    final appId = dotenv.env['FIREBASE_APP_ID']?.trim() ?? '';
    final senderId = dotenv.env['FIREBASE_MESSAGING_SENDER_ID']?.trim() ?? '';
    final projectId = dotenv.env['FIREBASE_PROJECT_ID']?.trim() ?? '';
    final storageBucket = dotenv.env['FIREBASE_STORAGE_BUCKET']?.trim();
    final hasEnvConfig = apiKey.isNotEmpty &&
        appId.isNotEmpty &&
        senderId.isNotEmpty &&
        projectId.isNotEmpty;

    try {
      if (Firebase.apps.isEmpty) {
        if (hasEnvConfig) {
          await Firebase.initializeApp(
            options: FirebaseOptions(
              apiKey: apiKey,
              appId: appId,
              messagingSenderId: senderId,
              projectId: projectId,
              storageBucket: (storageBucket == null || storageBucket.isEmpty)
                  ? null
                  : storageBucket,
            ),
          );
        } else {
          // Fallback: memakai konfigurasi dari android/app/google-services.json.
          await Firebase.initializeApp();
        }
      }

      final resolvedProjectId = Firebase.app().options.projectId;
      final resolvedAppId = Firebase.app().options.appId;
      if (resolvedProjectId == 'sleman-akses-placeholder' ||
          resolvedAppId.contains('000000000000')) {
        _logger.w(
          'Push notification dilewati: google-services.json masih placeholder. '
          'Ganti dengan google-services.json asli dari Firebase Console atau isi FIREBASE_* di .env.',
        );
        return;
      }

      await _initializeLocalNotifications();
      await _requestPermissions();
      _attachListeners();

      _initialized = true;
      _logger.i('PushNotificationService initialized');

      await registerDeviceTokenIfAuthenticated();
    } catch (error) {
      _logger.w(
        'Push notification dilewati: konfigurasi Firebase belum tersedia ($error)',
      );
    }
  }

  Future<void> _initializeLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _localNotifications.initialize(
      settings: const InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      ),
      onDidReceiveNotificationResponse: (_) {
        _openNotificationsScreen();
      },
    );

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        channelId,
        channelName,
        description: channelDescription,
        importance: Importance.high,
      ),
    );
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        silentChannelId,
        silentChannelName,
        description: silentChannelDescription,
        importance: Importance.high,
        playSound: false,
        enableVibration: false,
      ),
    );
  }

  Future<void> _requestPermissions() async {
    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    await messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.requestNotificationsPermission();
  }

  void _attachListeners() {
    if (_listenersAttached) return;
    _listenersAttached = true;

    _foregroundSubscription = FirebaseMessaging.onMessage.listen((message) {
      _logger.i('Foreground push received: ${message.messageId}');
      foregroundMessageTick.value++;
      _showLocalNotification(message);
    });

    _openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen((_) {
      _openNotificationsScreen();
    });

    FirebaseMessaging.instance.getInitialMessage().then((message) {
      if (message != null) {
        _openNotificationsScreen();
      }
    });

    _tokenRefreshSubscription = FirebaseMessaging.instance.onTokenRefresh.listen(
      (token) {
        _currentToken = token;
        unawaited(syncPreferences());
      },
    );
  }

  Future<void> registerDeviceTokenIfAuthenticated() async {
    if (!_initialized || !ApiClient.hasToken) return;

    final settings = await NotificationSettingsStorage().load();
    if (!NotificationSettingsStorage.isTypeEnabled(settings, 'report_status')) {
      await unregisterDeviceToken();
      return;
    }

    try {
      // getToken() tetap digunakan agar kompatibel dengan FCM HTTP v1 `message.token`.
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return;
      _currentToken = token;
      await _registerToken(token, settings: settings);
    } catch (error) {
      _logger.w('Gagal mengambil/mendaftarkan FCM token: $error');
    }
  }

  /// Sinkronkan preferensi notifikasi perangkat ke backend.
  /// - report_status nonaktif: token perangkat dihapus agar push background berhenti.
  /// - sound nonaktif: backend memakai channel senyap untuk perangkat ini.
  Future<void> syncPreferences() async {
    if (!_initialized || !ApiClient.hasToken) return;

    final settings = await NotificationSettingsStorage().load();
    if (!NotificationSettingsStorage.isTypeEnabled(settings, 'report_status')) {
      await unregisterDeviceToken();
      return;
    }

    try {
      final token = _currentToken;
      if (token == null || token.isEmpty) return;
      await _registerToken(token, settings: settings);
    } catch (error) {
      _logger.w('Gagal menyinkronkan preferensi notifikasi: $error');
    }
  }

  Future<void> _registerToken(
    String token, {
    Map<String, bool>? settings,
  }) async {
    if (!ApiClient.hasToken) return;
    try {
      final resolvedSettings = settings ?? await NotificationSettingsStorage().load();
      await _notificationRemote.registerDeviceToken(
        token: token,
        platform: Platform.isIOS ? 'ios' : 'android',
        deviceName: Platform.isAndroid ? 'Android Device' : 'iOS Device',
        soundEnabled: NotificationSettingsStorage.isSoundEnabled(
          resolvedSettings,
        ),
      );
      _logger.i('FCM device token registered to backend');
    } catch (error) {
      _logger.w('Gagal mendaftarkan FCM token ke backend: $error');
    }
  }

  Future<void> unregisterDeviceToken() async {
    final token = _currentToken;
    if (!_initialized || token == null || token.isEmpty) return;
    try {
      await _notificationRemote.removeDeviceToken(token);
    } catch (_) {
      // Ignore errors during logout.
    }
  }

  Future<void> _showLocalNotification(RemoteMessage message) async {
    final settings = await NotificationSettingsStorage().load();
    final type = message.data['type']?.toString() ?? 'general';
    if (!NotificationSettingsStorage.isTypeEnabled(settings, type)) {
      _logger.i('Foreground push $type dilewati: dinonaktifkan pengguna.');
      return;
    }

    final soundEnabled = NotificationSettingsStorage.isSoundEnabled(settings);
    final notification = message.notification;
    final title =
        notification?.title ??
        message.data['title']?.toString() ??
        'Notifikasi Sleman Akses';
    final body =
        notification?.body ??
        message.data['message']?.toString() ??
        'Ada pembaruan status laporan Anda.';

    final androidDetails = AndroidNotificationDetails(
      soundEnabled ? channelId : silentChannelId,
      soundEnabled ? channelName : silentChannelName,
      channelDescription:
          soundEnabled ? channelDescription : silentChannelDescription,
      importance: Importance.high,
      priority: Priority.high,
      playSound: soundEnabled,
      enableVibration: soundEnabled,
      icon: '@mipmap/ic_launcher',
    );
    final iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: soundEnabled,
    );

    await _localNotifications.show(
      id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      ),
      payload: message.data['report_id']?.toString(),
    );
  }

  void _openNotificationsScreen() {
    final navigator = appNavigatorKey.currentState;
    if (navigator == null) {
      _pendingOpenNotifications = true;
      return;
    }
    navigator.pushNamed('/notifications');
  }

  void flushPendingNavigation() {
    if (!_pendingOpenNotifications) return;
    final navigator = appNavigatorKey.currentState;
    if (navigator != null) {
      _pendingOpenNotifications = false;
      navigator.pushNamed('/notifications');
    }
  }

  void dispose() {
    _foregroundSubscription?.cancel();
    _openedSubscription?.cancel();
    _tokenRefreshSubscription?.cancel();
  }
}
