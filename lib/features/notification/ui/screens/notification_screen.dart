import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/system_response_dialog.dart';
import '../../../home/ui/screens/home_screen.dart';
import '../../logic/notification_controller.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        context.read<NotificationController>().load();
      }
    });
  }

  String _formatTime(DateTime? date) {
    if (date == null) return '';
    final local = date.toLocal();
    final now = DateTime.now();
    final diff = now.difference(local);
    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inHours < 1) return '${diff.inMinutes} menit lalu';
    if (diff.inDays < 1) return '${diff.inHours} jam lalu';
    if (diff.inDays < 7) return '${diff.inDays} hari lalu';
    return '${local.day}/${local.month}/${local.year}';
  }

  Color _statusColor(String? status) {
    if (status == 'approved') return AppTheme.success;
    if (status == 'rejected') return AppTheme.error;
    return AppTheme.warning;
  }

  IconData _statusIcon(String? status) {
    if (status == 'approved') return Icons.check_circle;
    if (status == 'rejected') return Icons.cancel;
    return Icons.notifications;
  }

  Future<void> _handleTap(NotificationController controller, item) async {
    await controller.markAsRead(item.id);
    if (!mounted) return;
    if (item.reportId != null) {
      Navigator.pop(context);
      homeScreenKey.currentState?.openHistoryTab();
    } else if (item.evaluationNote != null &&
        item.evaluationNote.toString().isNotEmpty) {
      showDialog(
        context: context,
        builder: (context) => SystemResponseDialog.success(
          title: item.title,
          description: item.message,
          buttonText: 'Tutup',
          onButtonPressed: () => Navigator.pop(context),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text(
          'Notifikasi',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppTheme.primary,
        foregroundColor: AppTheme.surface,
      ),
      body: Consumer<NotificationController>(
        builder: (context, controller, _) {
          if (controller.isLoading && controller.notifications.isEmpty) {
            return const Center(
              child: CircularProgressIndicator(color: AppTheme.primary),
            );
          }

          return Column(
            children: [
              if (controller.unreadCount > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(
                    children: [
                      Text(
                        '${controller.unreadCount} belum dibaca',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textMuted,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: controller.isActionLoading
                            ? null
                            : controller.markAllAsRead,
                        child: const Text(
                          'Tandai semua dibaca',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              if (controller.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    controller.errorMessage!,
                    style: const TextStyle(color: AppTheme.error),
                  ),
                ),
              Expanded(
                child: controller.notifications.isEmpty
                    ? RefreshIndicator(
                        onRefresh: controller.load,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 140),
                            Icon(
                              Icons.notifications_none,
                              size: 56,
                              color: AppTheme.textMuted,
                            ),
                            SizedBox(height: 12),
                            Center(
                              child: Text(
                                'Belum ada notifikasi.',
                                style: TextStyle(
                                  color: AppTheme.textMuted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: controller.load,
                        color: AppTheme.primary,
                        child: ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: controller.notifications.length,
                          itemBuilder: (context, index) {
                            final item = controller.notifications[index];
                            final color = _statusColor(item.status);
                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: item.isRead
                                    ? AppTheme.surface
                                    : AppTheme.secondary.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: item.isRead
                                      ? AppTheme.border
                                      : AppTheme.primary,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: AppTheme.border,
                                    offset: Offset(3, 3),
                                    blurRadius: 0,
                                  ),
                                ],
                              ),
                              child: ListTile(
                                onTap: () => _handleTap(controller, item),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                leading: Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    _statusIcon(item.status),
                                    color: color,
                                  ),
                                ),
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.title,
                                        style: TextStyle(
                                          fontWeight: item.isRead
                                              ? FontWeight.w600
                                              : FontWeight.w800,
                                          color: AppTheme.primary,
                                        ),
                                      ),
                                    ),
                                    if (!item.isRead)
                                      Container(
                                        width: 9,
                                        height: 9,
                                        decoration: const BoxDecoration(
                                          color: AppTheme.error,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                  ],
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 4),
                                    Text(
                                      item.message,
                                      style: const TextStyle(
                                        color: AppTheme.textMuted,
                                        height: 1.35,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      _formatTime(item.createdAt),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.textMuted,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                trailing: IconButton(
                                  tooltip: 'Hapus',
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 20,
                                    color: AppTheme.textMuted,
                                  ),
                                  onPressed: () =>
                                      controller.deleteNotification(item.id),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
