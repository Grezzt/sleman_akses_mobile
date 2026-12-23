import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../../core/network/api_client.dart';
import '../models/community_data.dart';
import '../models/facility_confirmation_outbox_item.dart';
import '../models/facility_feedback_category.dart';
import '../models/facility_feedback_outbox_item.dart';

class CommunityApiException implements Exception {
  const CommunityApiException(this.message, {this.retryable = false});

  final String message;
  final bool retryable;

  @override
  String toString() => message;
}

class CommunityRemoteDataSource {
  Future<List<FacilityFeedbackCategory>> getFeedbackCategories() async {
    ApiClient.ensureBaseUrl();
    final response = await ApiClient.client
        .get(
          Uri.parse('${ApiClient.baseUrl}/facility-feedback-categories'),
          headers: ApiClient.headers,
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CommunityApiException(_extractMessage(response.body, 'Gagal memuat kategori pengaduan.'));
    }

    final data = _decode(response.body)['data'];
    if (data is! List) return const [];

    return data
        .whereType<Map<String, dynamic>>()
        .map(FacilityFeedbackCategory.fromJson)
        .toList();
  }

  Future<CommunityData> getCommunity(int mapLocationId) async {
    ApiClient.ensureBaseUrl();
    final response = await ApiClient.client
        .get(
          Uri.parse('${ApiClient.baseUrl}/map/$mapLocationId/community'),
          headers: ApiClient.headers,
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CommunityApiException(
        _extractMessage(response.body, 'Gagal memuat data komunitas.'),
        retryable: response.statusCode >= 500,
      );
    }

    final data = _decode(response.body)['data'];
    if (data is! Map<String, dynamic>) {
      return const CommunityData(
        stillValidCount: 0,
        changedCount: 0,
        commentCount: 0,
        totalConfirmations: 0,
        comments: [],
      );
    }

    return CommunityData.fromJson(data);
  }

  Future<void> submitFeedback(FacilityFeedbackOutboxItem item) async {
    ApiClient.ensureBaseUrl();
    final headers = Map<String, String>.from(ApiClient.headers);
    headers['Idempotency-Key'] = item.uuid;

    final response = await ApiClient.client
        .post(
          Uri.parse('${ApiClient.baseUrl}/facility-feedbacks'),
          headers: headers,
          body: jsonEncode({
            'uuid': item.uuid,
            'map_location_id': item.mapLocationId,
            'categories': item.categories,
            'note': item.note,
            'photo_url': item.remotePhotoUrl,
            'latitude': item.latitude,
            'longitude': item.longitude,
            'crdt_clock': item.crdtClock,
            'crdt_node_id': item.crdtNodeId,
          }),
        )
        .timeout(const Duration(seconds: 25));

    _ensureSuccess(response, 'Gagal mengirim pengaduan.');
  }

  Future<void> submitConfirmation(FacilityConfirmationOutboxItem item) async {
    ApiClient.ensureBaseUrl();
    final headers = Map<String, String>.from(ApiClient.headers);
    headers['Idempotency-Key'] = item.uuid;

    final response = await ApiClient.client
        .post(
          Uri.parse('${ApiClient.baseUrl}/facility-confirmations'),
          headers: headers,
          body: jsonEncode({
            'uuid': item.uuid,
            'map_location_id': item.mapLocationId,
            'status': item.status,
            'comment': item.comment,
            'photo_url': item.remotePhotoUrl,
            'crdt_clock': item.crdtClock,
            'crdt_node_id': item.crdtNodeId,
          }),
        )
        .timeout(const Duration(seconds: 25));

    _ensureSuccess(response, 'Gagal mengirim konfirmasi komunitas.');
  }

  void _ensureSuccess(http.Response response, String fallback) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;

    final retryable = response.statusCode >= 500 ||
        response.statusCode == 429 ||
        response.statusCode == 401;
    throw CommunityApiException(
      _extractMessage(response.body, fallback),
      retryable: retryable,
    );
  }

  String _extractMessage(String body, String fallback) {
    try {
      final decoded = _decode(body);
      final message = decoded['message']?.toString() ?? '';
      if (message.isNotEmpty) return message;
    } catch (_) {}
    return fallback;
  }

  Map<String, dynamic> _decode(String body) {
    if (body.isEmpty) return {};
    final decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic>) return decoded;
    return {};
  }
}
