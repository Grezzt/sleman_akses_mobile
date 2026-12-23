import 'package:flutter/foundation.dart';

import '../../../core/errors/api_exception.dart';
import '../data/models/notification_item.dart';
import '../data/notification_repository.dart';
import '../data/notification_settings_storage.dart';

class NotificationController extends ChangeNotifier {
  NotificationController(this._repository);

  final NotificationRepository _repository;

  bool _isLoading = false;
  bool _isActionLoading = false;
  String? _errorMessage;
  List<NotificationItem> _notifications = [];
  int _unreadCount = 0;

  bool get isLoading => _isLoading;
  bool get isActionLoading => _isActionLoading;
  String? get errorMessage => _errorMessage;
  List<NotificationItem> get notifications => _notifications;
  int get unreadCount => _unreadCount;

  Future<void> load({bool silent = false}) async {
    if (!silent) {
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();
    }

    try {
      final result = await _repository.getNotifications();
      final settings = await NotificationSettingsStorage().load();
      final visible = result.notifications
          .where(
            (item) => NotificationSettingsStorage.isTypeEnabled(
              settings,
              item.type,
            ),
          )
          .toList();
      _notifications = visible;
      _unreadCount = visible.where((item) => !item.isRead).length;
      _errorMessage = null;
    } on ApiException catch (error) {
      _errorMessage = error.message;
    } catch (_) {
      _errorMessage = 'Gagal memuat notifikasi.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> markAsRead(String id) async {
    final index = _notifications.indexWhere((item) => item.id == id);
    if (index == -1 || _notifications[index].isRead) return;

    final previous = _notifications[index];
    _notifications[index] = previous.copyWith(
      isRead: true,
      readAt: DateTime.now(),
    );
    if (_unreadCount > 0) _unreadCount--;
    notifyListeners();

    try {
      await _repository.markAsRead(id);
      _unreadCount = _notifications.where((item) => !item.isRead).length;
      notifyListeners();
    } catch (_) {
      // Revert optimistic update if API failed.
      _notifications[index] = previous;
      _unreadCount++;
      notifyListeners();
    }
  }

  Future<void> markAllAsRead() async {
    if (_unreadCount == 0 || _isActionLoading) return;
    _isActionLoading = true;
    notifyListeners();

    try {
      final unread = await _repository.markAllAsRead();
      _unreadCount = unread;
      _notifications = _notifications
          .map((item) => item.copyWith(isRead: true, readAt: DateTime.now()))
          .toList();
    } catch (error) {
      if (error is ApiException) {
        _errorMessage = error.message;
      }
    } finally {
      _isActionLoading = false;
      notifyListeners();
    }
  }

  Future<void> deleteNotification(String id) async {
    try {
      await _repository.deleteNotification(id);
      _notifications.removeWhere((item) => item.id == id);
      _unreadCount = _notifications.where((item) => !item.isRead).length;
      notifyListeners();
    } catch (error) {
      if (error is ApiException) {
        _errorMessage = error.message;
      }
      notifyListeners();
    }
  }
}
