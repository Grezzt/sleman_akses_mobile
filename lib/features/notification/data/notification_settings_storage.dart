import 'package:shared_preferences/shared_preferences.dart';

class NotificationSettingsStorage {
  static const String _reportStatusKey = 'notif_report_status';
  static const String _announcementKey = 'notif_announcement';
  static const String _nearbyKey = 'notif_nearby';
  static const String _soundKey = 'notif_sound';

  Future<Map<String, bool>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'report_status': prefs.getBool(_reportStatusKey) ?? true,
      'announcement': prefs.getBool(_announcementKey) ?? true,
      'nearby': prefs.getBool(_nearbyKey) ?? false,
      'sound': prefs.getBool(_soundKey) ?? true,
    };
  }

  Future<void> setReportStatus(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_reportStatusKey, value);
  }

  Future<void> setAnnouncement(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_announcementKey, value);
  }

  Future<void> setNearby(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_nearbyKey, value);
  }

  Future<void> setSound(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_soundKey, value);
  }

  static bool isTypeEnabled(Map<String, bool> settings, String type) {
    switch (type) {
      case 'report_status':
        return settings['report_status'] ?? true;
      case 'announcement':
      case 'news':
      case 'article':
        return settings['announcement'] ?? true;
      case 'nearby':
      case 'facility_nearby':
        return settings['nearby'] ?? false;
      default:
        return true;
    }
  }

  static bool isSoundEnabled(Map<String, bool> settings) {
    return settings['sound'] ?? true;
  }
}
