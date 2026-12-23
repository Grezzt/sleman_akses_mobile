import 'datasources/notification_remote_data_source.dart';
import 'models/notification_item.dart';

class NotificationRepository {
  NotificationRepository({NotificationRemoteDataSource? remoteDataSource})
      : _remoteDataSource =
            remoteDataSource ?? NotificationRemoteDataSource();

  final NotificationRemoteDataSource _remoteDataSource;

  Future<({List<NotificationItem> notifications, int unreadCount})>
      getNotifications() {
    return _remoteDataSource.getNotifications();
  }

  Future<int> markAsRead(String id) {
    return _remoteDataSource.markAsRead(id);
  }

  Future<int> markAllAsRead() {
    return _remoteDataSource.markAllAsRead();
  }

  Future<int> deleteNotification(String id) {
    return _remoteDataSource.deleteNotification(id);
  }
}
