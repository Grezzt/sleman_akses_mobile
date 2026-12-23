import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sleman_akses_mobile/features/notification/data/notification_settings_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('default notification settings are loaded', () async {
    final settings = await NotificationSettingsStorage().load();

    expect(settings['report_status'], isTrue);
    expect(settings['announcement'], isTrue);
    expect(settings['nearby'], isFalse);
    expect(settings['sound'], isTrue);
  });

  test('notification settings persist changes', () async {
    final storage = NotificationSettingsStorage();

    await storage.setReportStatus(false);
    await storage.setAnnouncement(false);
    await storage.setNearby(true);
    await storage.setSound(false);

    final settings = await storage.load();
    expect(settings['report_status'], isFalse);
    expect(settings['announcement'], isFalse);
    expect(settings['nearby'], isTrue);
    expect(settings['sound'], isFalse);
  });

  test('type mapping respects disabled toggles', () {
    final settings = {
      'report_status': false,
      'announcement': false,
      'nearby': false,
      'sound': true,
    };

    expect(NotificationSettingsStorage.isTypeEnabled(settings, 'report_status'), isFalse);
    expect(NotificationSettingsStorage.isTypeEnabled(settings, 'announcement'), isFalse);
    expect(NotificationSettingsStorage.isTypeEnabled(settings, 'news'), isFalse);
    expect(NotificationSettingsStorage.isTypeEnabled(settings, 'nearby'), isFalse);
    expect(NotificationSettingsStorage.isTypeEnabled(settings, 'general'), isTrue);
    expect(NotificationSettingsStorage.isSoundEnabled(settings), isTrue);
  });
}
