import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app.dart';
import 'core/services/push_notification_service.dart';
import 'features/community/data/services/community_sync_service.dart';
import 'features/report/data/services/report_sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');

  // Inisialisasi Hive lokal & Background Sync Outbox
  await Hive.initFlutter();
  await ReportSyncService().init();
  await CommunitySyncService().init();

  // Inisialisasi push notification (FCM) bila konfigurasi Firebase tersedia.
  await PushNotificationService().initialize();

  // Set full screen mode
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  runApp(const App());
}
