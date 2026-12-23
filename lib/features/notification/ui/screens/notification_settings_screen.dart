import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/services/push_notification_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/notification_settings_storage.dart';
import '../../logic/notification_controller.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  final NotificationSettingsStorage _storage = NotificationSettingsStorage();
  Map<String, bool> _settings = {
    'report_status': true,
    'announcement': true,
    'nearby': false,
    'sound': true,
  };
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await _storage.load();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _isLoading = false;
    });
  }

  Future<void> _update(String key, bool value) async {
    setState(() => _settings[key] = value);
    switch (key) {
      case 'report_status':
        await _storage.setReportStatus(value);
        break;
      case 'announcement':
        await _storage.setAnnouncement(value);
        break;
      case 'nearby':
        await _storage.setNearby(value);
        break;
      case 'sound':
        await _storage.setSound(value);
        break;
    }

    await PushNotificationService().syncPreferences();

    if (!mounted) return;
    context.read<NotificationController>().load(silent: true);
  }

  Widget _buildSwitchTile({
    required String key,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
        boxShadow: const [
          BoxShadow(
            color: AppTheme.border,
            offset: Offset(3, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: SwitchListTile(
        value: _settings[key] ?? false,
        onChanged: (value) => _update(key, value),
        activeThumbColor: AppTheme.primary,
        secondary: Icon(icon, color: AppTheme.primary),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppTheme.primary,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text(
          'Pengaturan Notifikasi',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppTheme.primary,
        foregroundColor: AppTheme.surface,
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primary),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Atur jenis pemberitahuan yang ingin Anda terima di perangkat ini.',
                  style: TextStyle(color: AppTheme.textMuted),
                ),
                const SizedBox(height: 20),
                _buildSwitchTile(
                  key: 'report_status',
                  icon: Icons.assignment_turned_in_outlined,
                  title: 'Status Laporan',
                  subtitle:
                      'Notifikasi saat laporan Anda disetujui atau ditolak admin.',
                ),
                _buildSwitchTile(
                  key: 'announcement',
                  icon: Icons.campaign_outlined,
                  title: 'Informasi & Berita',
                  subtitle: 'Kabar terbaru seputar aksesibilitas Sleman.',
                ),
                _buildSwitchTile(
                  key: 'nearby',
                  icon: Icons.location_on_outlined,
                  title: 'Fasilitas Terdekat',
                  subtitle: 'Pengingat fasilitas ramah difabel di sekitar Anda.',
                ),
                _buildSwitchTile(
                  key: 'sound',
                  icon: Icons.volume_up_outlined,
                  title: 'Suara Notifikasi',
                  subtitle: 'Putar suara saat notifikasi baru masuk.',
                ),
              ],
            ),
    );
  }
}
