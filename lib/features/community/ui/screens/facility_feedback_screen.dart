import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/system_response_dialog.dart';
import '../../../home/data/models/map_location.dart';
import '../../data/community_repository.dart';
import '../../data/models/facility_feedback_category.dart';
import '../../data/services/community_sync_service.dart';

class FacilityFeedbackScreen extends StatefulWidget {
  const FacilityFeedbackScreen({super.key, required this.location});

  final MapLocation location;

  @override
  State<FacilityFeedbackScreen> createState() => _FacilityFeedbackScreenState();
}

class _FacilityFeedbackScreenState extends State<FacilityFeedbackScreen> {
  final CommunityRepository _repository = CommunityRepository();
  final TextEditingController _noteController = TextEditingController();
  final Set<String> _selectedCategories = {};
  List<FacilityFeedbackCategory> _categories = const [];
  String? _photoPath;
  bool _isLoadingCategories = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await _repository.getFeedbackCategories();
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _isLoadingCategories = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _categories = const [
          FacilityFeedbackCategory(
            code: 'not_exist',
            label: 'Fasilitas sudah tidak ada',
            actionType: 'deactivate',
          ),
          FacilityFeedbackCategory(
            code: 'not_relevant',
            label: 'Fasilitas sudah tidak relevan',
            actionType: 'deactivate',
          ),
          FacilityFeedbackCategory(
            code: 'condition_changed',
            label: 'Kondisi fasilitas berubah atau rusak',
            actionType: 'update_info',
          ),
          FacilityFeedbackCategory(
            code: 'photo_outdated',
            label: 'Foto tidak sesuai kondisi terkini',
            actionType: 'update_photo',
          ),
          FacilityFeedbackCategory(
            code: 'location_wrong',
            label: 'Nama, alamat, atau koordinat tidak sesuai',
            actionType: 'update_info',
          ),
          FacilityFeedbackCategory(
            code: 'other',
            label: 'Lainnya',
            actionType: 'review',
          ),
        ];
        _isLoadingCategories = false;
      });
    }
  }

  Future<void> _takePhoto() async {
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 75,
        maxWidth: 1200,
      );
      if (photo == null || !mounted) return;
      setState(() => _photoPath = photo.path);
    } catch (_) {
      if (!mounted) return;
      _showMessage('Kamera tidak tersedia atau izin kamera ditolak.', isError: true);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) => SystemResponseDialog.error(
        imagePath: 'public/maskot-nangis.svg',
        title: isError ? 'Terjadi Kendala' : 'Informasi',
        description: message,
        onButtonPressed: () => Navigator.pop(context),
      ),
    );
  }

  Future<void> _submit() async {
    if (_selectedCategories.isEmpty) {
      _showMessage('Pilih minimal satu kategori perubahan fasilitas.');
      return;
    }

    setState(() => _isSubmitting = true);

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SystemResponseDialog.loading(
        title: 'Mengirim Pengaduan...',
        description: 'Tunggu sebentar yaa, laporan perubahan sedang dikirim.',
        imagePath: 'public/maskot-side-eye.svg',
      ),
    );

    try {
      double? latitude;
      double? longitude;
      try {
        final position = await Geolocator.getLastKnownPosition();
        latitude = position?.latitude;
        longitude = position?.longitude;
      } catch (_) {}

      final result = await CommunitySyncService().submitFeedback(
        mapLocationId: widget.location.id,
        categories: _selectedCategories.toList(),
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
        localPhotoPath: _photoPath,
        latitude: latitude,
        longitude: longitude,
      );

      if (!mounted) return;
      Navigator.pop(context);
      setState(() => _isSubmitting = false);

      final offline = result == CommunitySubmitResult.queuedOffline;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => SystemResponseDialog.success(
          imagePath: 'public/konfirmasi-titik-lokasi-unactive.svg',
          title: offline ? 'Pengaduan Tersimpan Offline!' : 'Pengaduan Terkirim!',
          description: offline
              ? 'Koneksi sedang tidak tersedia. Pengaduan perubahan Anda sudah diamankan di perangkat dan akan dikirim otomatis saat online.'
              : 'Terima kasih. Pengaduan perubahan fasilitas Anda akan ditinjau oleh admin sebelum data diperbarui.',
          buttonText: 'Selesai',
          onButtonPressed: () {
            Navigator.pop(dialogContext);
            if (mounted) Navigator.pop(context);
          },
        ),
      );
    } catch (error) {
      if (!mounted) return;
      Navigator.pop(context);
      setState(() => _isSubmitting = false);
      _showMessage(error.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Laporkan Perubahan'),
        backgroundColor: AppTheme.primary,
        foregroundColor: AppTheme.surface,
        centerTitle: true,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.border, width: 1.5),
                  boxShadow: const [
                    BoxShadow(
                      color: AppTheme.border,
                      offset: Offset(4, 4),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    SvgPicture.asset(
                      'public/maskot-genit.svg',
                      height: 72,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.location.placeName,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Bantu jaga data fasilitas tetap akurat dengan melaporkan perubahan kondisi di lapangan.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textMuted,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Kategori Perubahan',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Pilih satu atau lebih kategori yang sesuai.',
                style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 10),
              if (_isLoadingCategories)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: CircularProgressIndicator(color: AppTheme.primary),
                  ),
                )
              else
                ..._categories.map((category) {
                  final selected = _selectedCategories.contains(category.code);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        setState(() {
                          if (selected) {
                            _selectedCategories.remove(category.code);
                          } else {
                            _selectedCategories.add(category.code);
                          }
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppTheme.secondary.withValues(alpha: 0.35)
                              : AppTheme.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected ? AppTheme.primary : AppTheme.border,
                            width: 1.5,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: AppTheme.border,
                              offset: Offset(3, 3),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(
                              selected
                                  ? Icons.check_box
                                  : Icons.check_box_outline_blank,
                              color: selected
                                  ? AppTheme.primary
                                  : AppTheme.textMuted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                category.label,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: selected
                                      ? AppTheme.primary
                                      : AppTheme.textOnsurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              const SizedBox(height: 16),
              const Text(
                'Catatan (opsional)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _noteController,
                maxLength: 1500,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Contoh: fasilitas sudah dibongkar sejak bulan lalu...',
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Foto Bukti (opsional)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.border, width: 1.5),
                ),
                child: Column(
                  children: [
                    if (_photoPath != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.file(
                          File(_photoPath!),
                          height: 180,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      )
                    else
                      SvgPicture.asset(
                        'public/Tambah foto fasilitas umum.svg',
                        height: 90,
                        fit: BoxFit.contain,
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isSubmitting ? null : _takePhoto,
                            icon: const Icon(Icons.camera_alt_outlined),
                            label: Text(
                              _photoPath == null
                                  ? 'Ambil Foto via Kamera'
                                  : 'Ganti Foto',
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.primary,
                              side: const BorderSide(
                                color: AppTheme.primary,
                                width: 1.5,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        if (_photoPath != null) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            onPressed: _isSubmitting
                                ? null
                                : () => setState(() => _photoPath = null),
                            icon: const Icon(
                              Icons.delete_outline,
                              color: AppTheme.error,
                            ),
                            tooltip: 'Hapus foto',
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: const [
                    BoxShadow(
                      color: AppTheme.secondary,
                      offset: Offset(4, 4),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: ElevatedButton.icon(
                  onPressed: _isSubmitting ? null : _submit,
                  icon: const Icon(Icons.send_rounded, size: 20),
                  label: const Text(
                    'Kirim Pengaduan',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: AppTheme.surface,
                    minimumSize: const Size.fromHeight(54),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
