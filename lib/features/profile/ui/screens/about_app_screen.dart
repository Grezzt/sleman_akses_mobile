import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

class AboutAppScreen extends StatelessWidget {
  const AboutAppScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text(
          'Tentang Aplikasi',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppTheme.primary,
        foregroundColor: AppTheme.surface,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.border),
              boxShadow: const [
                BoxShadow(
                  color: AppTheme.border,
                  offset: Offset(4, 4),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(
                    Icons.accessible_forward,
                    color: AppTheme.surface,
                    size: 40,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Sleman Akses',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Versi 1.0.0',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Peta Aksesibilitas Fasilitas Umum Ramah Disabilitas di Kabupaten Sleman.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.textMuted, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _buildSection(
            title: 'Tujuan Aplikasi',
            icon: Icons.flag_outlined,
            body:
                'Sleman Akses membantu penyandang disabilitas, keluarga, dan masyarakat umum menemukan fasilitas publik yang ramah disabilitas melalui peta digital yang akurat dan mudah diakses.',
          ),
          _buildSection(
            title: 'Fitur Utama',
            icon: Icons.star_outline,
            body:
                '• Peta interaktif fasilitas ramah disabilitas\n'
                '• Pelaporan kondisi fasilitas berbasis GPS dan foto\n'
                '• Riwayat dan status validasi laporan\n'
                '• Navigasi rute menuju fasilitas\n'
                '• Artikel edukasi dan berita aksesibilitas\n'
                '• Mode laporan offline dengan sinkronisasi otomatis',
          ),
          _buildSection(
            title: 'Kontak & Dukungan',
            icon: Icons.support_agent_outlined,
            body:
                'Email: admin@sleman-akses.id\n'
                'Wilayah layanan: Kabupaten Sleman, Daerah Istimewa Yogyakarta',
          ),
          const SizedBox(height: 20),
          const Center(
            child: Text(
              '© 2026 Sleman Akses',
              style: TextStyle(
                color: AppTheme.textMuted,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required IconData icon,
    required String body,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppTheme.primary, size: 22),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            body,
            style: const TextStyle(
              color: AppTheme.textMuted,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}
