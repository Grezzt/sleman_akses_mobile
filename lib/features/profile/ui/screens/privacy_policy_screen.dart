import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text(
          'Kebijakan Privasi',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppTheme.primary,
        foregroundColor: AppTheme.surface,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Terakhir diperbarui: Desember 2026',
            style: TextStyle(
              color: AppTheme.textMuted,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 16),
          _buildSection(
            title: '1. Data yang Kami Kumpulkan',
            body:
                'Kami mengumpulkan nama lengkap, alamat email, koordinat lokasi GPS, foto fasilitas, serta kategori ketersediaan fasilitas yang Anda kirimkan saat membuat laporan. Kami juga menyimpan data penggunaan dasar untuk menjaga keamanan layanan.',
          ),
          _buildSection(
            title: '2. Penggunaan Data',
            body:
                'Data digunakan untuk memverifikasi laporan oleh administrator, menampilkan lokasi fasilitas pada peta publik, menampilkan riwayat laporan Anda, serta mengirim notifikasi terkait status laporan.',
          ),
          _buildSection(
            title: '3. Penyimpanan & Keamanan',
            body:
                'Data akun dan laporan disimpan pada server Sleman Akses. Foto laporan disimpan melalui layanan penyimpanan media Cloudinary. Kata sandi disimpan dalam bentuk hash dan tidak dapat dibaca oleh administrator.',
          ),
          _buildSection(
            title: '4. Berbagi Data',
            body:
                'Lokasi fasilitas yang telah disetujui, beserta foto dan daftar fasilitasnya, ditampilkan secara publik pada peta dan aplikasi. Kami tidak menjual data pribadi Anda kepada pihak ketiga.',
          ),
          _buildSection(
            title: '5. Hak Pengguna',
            body:
                'Anda dapat memperbarui nama dan email melalui menu Edit Profil, mengubah kata sandi, serta menghapus foto laporan melalui layanan aplikasi. Untuk permintaan lain, hubungi admin@sleman-akses.id.',
          ),
          _buildSection(
            title: '6. Izin Perangkat',
            body:
                'Aplikasi meminta izin lokasi untuk geo-tagging laporan dan navigasi, izin kamera/galeri untuk mengunggah bukti foto, serta akses internet untuk sinkronisasi data dengan server.',
          ),
          const SizedBox(height: 16),
          const Center(
            child: Text(
              'Dengan menggunakan Sleman Akses, Anda menyetujui kebijakan privasi ini.',
              textAlign: TextAlign.center,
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

  Widget _buildSection({required String title, required String body}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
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
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: AppTheme.primary,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: const TextStyle(color: AppTheme.textMuted, height: 1.55),
          ),
        ],
      ),
    );
  }
}
