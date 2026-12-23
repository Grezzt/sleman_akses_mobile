import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../../core/errors/api_exception.dart';
import '../../../../core/network/api_client.dart';
import '../models/notification_item.dart';

class NotificationRemoteDataSource {
  Future<({List<NotificationItem> notifications, int unreadCount})>
      getNotifications() async {
    ApiClient.ensureBaseUrl();
    final response = await ApiClient.client
        .get(
          Uri.parse('${ApiClient.baseUrl}/notifications'),
          headers: ApiClient.headers,
        )
        .timeout(const Duration(seconds: 15));

    final body = _decodeBody(response.body);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final data = body['data'];
      final rawList = data is Map<String, dynamic> ? data['notifications'] : null;
      final notifications = rawList is List
          ? rawList
              .whereType<Map<String, dynamic>>()
              .map(NotificationItem.fromJson)
              .toList()
          : <NotificationItem>[];
      final unreadCount = data is Map<String, dynamic>
          ? (data['unread_count'] as num?)?.toInt() ?? 0
          : 0;
      return (notifications: notifications, unreadCount: unreadCount);
    }

    throw ApiException(
      body['message']?.toString() ?? 'Gagal memuat notifikasi.',
      fieldErrors: _parseErrors(body),
    );
  }

  Future<int> markAsRead(String id) async {
    ApiClient.ensureBaseUrl();
    final response = await ApiClient.client
        .patch(
          Uri.parse('${ApiClient.baseUrl}/notifications/$id/read'),
          headers: ApiClient.headers,
        )
        .timeout(const Duration(seconds: 15));

    return _handleUnreadResponse(response, 'Gagal menandai notifikasi.');
  }

  Future<int> markAllAsRead() async {
    ApiClient.ensureBaseUrl();
    final response = await ApiClient.client
        .post(
          Uri.parse('${ApiClient.baseUrl}/notifications/read-all'),
          headers: ApiClient.headers,
        )
        .timeout(const Duration(seconds: 15));

    return _handleUnreadResponse(response, 'Gagal menandai semua notifikasi.');
  }

  Future<int> deleteNotification(String id) async {
    ApiClient.ensureBaseUrl();
    final response = await ApiClient.client
        .delete(
          Uri.parse('${ApiClient.baseUrl}/notifications/$id'),
          headers: ApiClient.headers,
        )
        .timeout(const Duration(seconds: 15));

    return _handleUnreadResponse(response, 'Gagal menghapus notifikasi.');
  }

  Future<void> registerDeviceToken({
    required String token,
    String platform = 'android',
    String? deviceName,
    bool? soundEnabled,
  }) async {
    ApiClient.ensureBaseUrl();
    final response = await ApiClient.client
        .post(
          Uri.parse('${ApiClient.baseUrl}/notifications/device-token'),
          headers: ApiClient.headers,
          body: jsonEncode({
            'token': token,
            'platform': platform,
            if (deviceName != null) 'device_name': deviceName,
            if (soundEnabled != null) 'sound_enabled': soundEnabled,
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = _decodeBody(response.body);
      throw ApiException(
        body['message']?.toString() ?? 'Gagal mendaftarkan device token.',
        fieldErrors: _parseErrors(body),
      );
    }
  }

  Future<void> removeDeviceToken(String token) async {
    ApiClient.ensureBaseUrl();
    final request = http.Request(
      'DELETE',
      Uri.parse('${ApiClient.baseUrl}/notifications/device-token'),
    );
    request.headers.addAll(ApiClient.headers);
    request.body = jsonEncode({'token': token});

    final streamed = await ApiClient.client
        .send(request)
        .timeout(const Duration(seconds: 15));
    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      throw ApiException('Gagal menghapus device token.');
    }
  }

  int _handleUnreadResponse(dynamic response, String fallbackMessage) {
    final body = _decodeBody(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final data = body['data'];
      if (data is Map<String, dynamic>) {
        return (data['unread_count'] as num?)?.toInt() ?? 0;
      }
      return 0;
    }

    throw ApiException(
      body['message']?.toString() ?? fallbackMessage,
      fieldErrors: _parseErrors(body),
    );
  }

  Map<String, dynamic> _decodeBody(String body) {
    if (body.isEmpty) return {};
    final decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic>) return decoded;
    return {};
  }

  Map<String, List<String>> _parseErrors(Map<String, dynamic> body) {
    final errors = body['errors'];
    if (errors is! Map<String, dynamic>) return {};

    final parsed = <String, List<String>>{};
    for (final entry in errors.entries) {
      final value = entry.value;
      if (value is List) {
        parsed[entry.key] = value.map((e) => e.toString()).toList();
      } else if (value != null) {
        parsed[entry.key] = [value.toString()];
      }
    }
    return parsed;
  }
}
