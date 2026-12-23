import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/system_response_dialog.dart';
import '../../../home/data/models/map_location.dart';
import '../../data/community_repository.dart';
import '../../data/models/community_data.dart';
import '../../data/services/community_sync_service.dart';

class _ConfirmationDraft {
  const _ConfirmationDraft({this.comment, this.photoPath});

  final String? comment;
  final String? photoPath;
}

class CommunitySection extends StatefulWidget {
  const CommunitySection({super.key, required this.location});

  final MapLocation location;

  @override
  State<CommunitySection> createState() => _CommunitySectionState();
}

class _CommunitySectionState extends State<CommunitySection> {
  final CommunityRepository _repository = CommunityRepository();
  CommunityData? _community;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
    CommunitySyncService().dataVersionNotifier.addListener(_onDataVersionChanged);
  }

  @override
  void dispose() {
    CommunitySyncService().dataVersionNotifier.removeListener(
      _onDataVersionChanged,
    );
    super.dispose();
  }

  void _onDataVersionChanged() {
    if (mounted) _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final community = await _repository.getCommunity(widget.location.id);
      if (!mounted) return;
      setState(() {
        _community = community;
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = error.toString();
      });
    }
  }

  Future<void> _chooseStatus(String status) async {
    if (_isSubmitting) return;

    final draft = await showModalBottomSheet<_ConfirmationDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ConfirmationSheet(
        status: status,
        placeName: widget.location.placeName,
      ),
    );

    if (draft == null || !mounted) return;

    setState(() => _isSubmitting = true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SystemResponseDialog.loading(
        title: 'Mengirim Konfirmasi...',
        description: 'Tunggu sebentar yaa, konfirmasi komunitas sedang dikirim.',
        imagePath: 'public/maskot-side-eye.svg',
      ),
    );

    try {
      final result = await CommunitySyncService().submitConfirmation(
        mapLocationId: widget.location.id,
        status: status,
        comment: draft.comment,
        localPhotoPath: draft.photoPath,
      );

      if (!mounted) return;
      Navigator.pop(context);

      final offline = result == CommunitySubmitResult.queuedOffline;
      await _load(silent: true);
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => SystemResponseDialog.success(
          imagePath: 'public/konfirmasi-titik-lokasi-unactive.svg',
          title: offline
              ? 'Konfirmasi Tersimpan Offline!'
              : (status == 'changed' ? 'Terima Kasih atas Laporannya!' : 'Terima Kasih Konfirmasinya!'),
          description: offline
              ? 'Koneksi sedang tidak tersedia. Konfirmasi Anda sudah diamankan di perangkat dan akan dikirim otomatis saat online.'
              : (status == 'changed'
                  ? 'Konfirmasi "Sudah Berubah" Anda tersimpan. Jika cukup banyak pengguna melaporkan hal yang sama, admin akan menerima rekomendasi untuk meninjau fasilitas ini.'
                  : 'Konfirmasi "Masih Sesuai" Anda tersimpan dan membantu pengguna lain mengetahui kondisi terkini fasilitas.'),
          buttonText: 'Selesai',
          onButtonPressed: () => Navigator.pop(dialogContext),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      Navigator.pop(context);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => SystemResponseDialog.error(
          imagePath: 'public/maskot-nangis.svg',
          title: 'Gagal Mengirim Konfirmasi',
          description: error.toString(),
          onButtonPressed: () => Navigator.pop(dialogContext),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final community = _community;

    return Container(
      padding: const EdgeInsets.all(20),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SvgPicture.asset(
                'public/maskot-genit.svg',
                height: 46,
                fit: BoxFit.contain,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Komunitas',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                      ),
                    ),
                    Text(
                      'Konfirmasi kondisi & komentar publik pengguna lain',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _isLoading ? null : () => _load(),
                icon: const Icon(Icons.refresh, color: AppTheme.primary),
                tooltip: 'Muat ulang komunitas',
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: CircularProgressIndicator(color: AppTheme.primary),
              ),
            )
          else ...[
            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Gagal memuat komunitas: $_errorMessage',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.error,
                  ),
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.secondary.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.primary, width: 1.5),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${community?.stillValidCount ?? 0} Masih Sesuai',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary,
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      '·',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                  Text(
                    '${community?.changedCount ?? 0} Sudah Berubah',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.error,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildConfirmButton(
                    label: 'Masih Sesuai',
                    icon: Icons.thumb_up_alt_outlined,
                    background: AppTheme.primary,
                    foreground: AppTheme.surface,
                    onTap: () => _chooseStatus('still_valid'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildConfirmButton(
                    label: 'Sudah Berubah',
                    icon: Icons.report_problem_outlined,
                    background: AppTheme.surface,
                    foreground: AppTheme.error,
                    borderColor: AppTheme.error,
                    onTap: () => _chooseStatus('changed'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Komentar Publik',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            if (community == null || community.comments.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    children: [
                      SvgPicture.asset(
                        'public/maskot-side-eye.svg',
                        height: 62,
                        fit: BoxFit.contain,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Belum ada komentar komunitas untuk fasilitas ini.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...community.comments.map(_buildCommentCard),
          ],
        ],
      ),
    );
  }

  Widget _buildConfirmButton({
    required String label,
    required IconData icon,
    required Color background,
    required Color foreground,
    Color borderColor = AppTheme.primary,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: _isSubmitting ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: borderColor, width: 2),
          boxShadow: const [
            BoxShadow(
              color: AppTheme.secondary,
              offset: Offset(3, 3),
              blurRadius: 0,
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: foreground),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommentCard(CommunityComment item) {
    final isChanged = item.status == 'changed';
    final date = item.updatedAt ?? item.createdAt;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: AppTheme.border,
            offset: Offset(2, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.authorName,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isChanged
                      ? AppTheme.error.withValues(alpha: 0.12)
                      : AppTheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isChanged ? AppTheme.error : AppTheme.primary,
                  ),
                ),
                child: Text(
                  isChanged ? 'Sudah Berubah' : 'Masih Sesuai',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: isChanged ? AppTheme.error : AppTheme.primary,
                  ),
                ),
              ),
            ],
          ),
          if (item.comment != null && item.comment!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              item.comment!,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppTheme.textOnsurface,
                height: 1.4,
              ),
            ),
          ],
          if (item.photoUrl != null && item.photoUrl!.isNotEmpty) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: CachedNetworkImage(
                imageUrl: item.photoUrl!,
                height: 150,
                width: double.infinity,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => Container(
                  height: 80,
                  color: Colors.black12,
                  alignment: Alignment.center,
                  child: const Icon(Icons.broken_image_outlined),
                ),
              ),
            ),
          ],
          if (date != null) ...[
            const SizedBox(height: 6),
            Text(
              _formatDate(date),
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: AppTheme.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    return '${local.day}/${local.month}/${local.year}';
  }
}

class _ConfirmationSheet extends StatefulWidget {
  const _ConfirmationSheet({required this.status, required this.placeName});

  final String status;
  final String placeName;

  @override
  State<_ConfirmationSheet> createState() => _ConfirmationSheetState();
}

class _ConfirmationSheetState extends State<_ConfirmationSheet> {
  final TextEditingController _commentController = TextEditingController();
  String? _photoPath;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kamera tidak tersedia atau izin ditolak.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isChanged = widget.status == 'changed';

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.border, width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: AppTheme.border,
              offset: Offset(4, 4),
              blurRadius: 0,
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SvgPicture.asset(
                      isChanged
                          ? 'public/maskot-nangis.svg'
                          : 'public/maskot-genit.svg',
                      height: 54,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isChanged ? 'Sudah Berubah' : 'Masih Sesuai',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: isChanged
                                  ? AppTheme.error
                                  : AppTheme.primary,
                            ),
                          ),
                          Text(
                            widget.placeName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'Tambahkan komentar (opsional)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _commentController,
                  maxLength: 1000,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'Ceritakan kondisi fasilitas saat ini...',
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _takePhoto,
                        icon: const Icon(Icons.camera_alt_outlined, size: 18),
                        label: Text(
                          _photoPath == null
                              ? 'Tambah Foto (opsional)'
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
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(_photoPath!),
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.textMuted,
                          side: const BorderSide(color: AppTheme.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        child: const Text('Batal'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          final comment = _commentController.text.trim();
                          Navigator.pop(
                            context,
                            _ConfirmationDraft(
                              comment: comment.isEmpty ? null : comment,
                              photoPath: _photoPath,
                            ),
                          );
                        },
                        icon: const Icon(Icons.send_rounded, size: 18),
                        label: const Text('Kirim Konfirmasi'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isChanged
                              ? AppTheme.error
                              : AppTheme.primary,
                          foregroundColor: AppTheme.surface,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
