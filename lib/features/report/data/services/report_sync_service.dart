import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:logger/logger.dart';

import '../../../../core/network/api_client.dart';
import '../models/report_outbox_item.dart';

class ReportSyncService {
  static final ReportSyncService _instance = ReportSyncService._internal();
  factory ReportSyncService() => _instance;
  ReportSyncService._internal();

  static const String boxName = 'report_outbox_box';
  static final Logger _logger = Logger();

  Box? _box;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool _isSyncing = false;

  final ValueNotifier<int> pendingCountNotifier = ValueNotifier<int>(0);

  /// Inisialisasi Hive Box dan listener konektivitas jaringan
  Future<void> init() async {
    try {
      if (!Hive.isBoxOpen(boxName)) {
        _box = await Hive.openBox(boxName);
      } else {
        _box = Hive.box(boxName);
      }
      _updatePendingCount();
      _startConnectivityListener();
      _logger.i('ReportSyncService initialized. Pending items: ${pendingCountNotifier.value}');
    } catch (e) {
      _logger.e('Failed to initialize ReportSyncService: $e');
    }
  }

  Box get _activeBox {
    if (_box == null || !_box!.isOpen) {
      throw StateError('ReportSyncService is not initialized. Call init() first.');
    }
    return _box!;
  }

  void _updatePendingCount() {
    if (_box != null && _box!.isOpen) {
      pendingCountNotifier.value = getPendingItems().length;
    }
  }

  /// Masukkan laporan ke dalam antrean offline lokal
  Future<void> enqueue(ReportOutboxItem item) async {
    final box = _activeBox;
    await box.put(item.uuid, item.toMap());
    _updatePendingCount();
    _logger.i('Enqueued offline report: ${item.uuid} (Lat: ${item.latitude}, Lng: ${item.longitude})');

    // Coba sync langsung jika ada koneksi
    unawaited(syncAllPending());
  }

  /// Ambil seluruh item antrean yang belum tersinkronisasi ('pending' atau 'failed')
  List<ReportOutboxItem> getPendingItems() {
    if (_box == null || !_box!.isOpen) return [];
    final items = <ReportOutboxItem>[];
    for (var key in _box!.keys) {
      final raw = _box!.get(key);
      if (raw is Map) {
        final item = ReportOutboxItem.fromMap(raw);
        if (item.status != 'synced') {
          items.add(item);
        }
      }
    }
    items.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return items;
  }

  /// Ambil seluruh item (termasuk yang sudah tersinkronisasi)
  List<ReportOutboxItem> getAllItems() {
    if (_box == null || !_box!.isOpen) return [];
    final items = <ReportOutboxItem>[];
    for (var key in _box!.keys) {
      final raw = _box!.get(key);
      if (raw is Map) {
        items.add(ReportOutboxItem.fromMap(raw));
      }
    }
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  /// Hapus item dari outbox
  Future<void> deleteItem(String uuid) async {
    final box = _activeBox;
    await box.delete(uuid);
    _updatePendingCount();
  }

  /// Pemantau perubahan koneksi jaringan
  void _startConnectivityListener() {
    _connectivitySubscription?.cancel();
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen(
      (List<ConnectivityResult> results) {
        final isConnected = results.any((r) => r != ConnectivityResult.none);
        if (isConnected) {
          _logger.i('Network connectivity restored: $results. Triggering outbox sync.');
          syncAllPending();
        }
      },
    );
  }

  /// Sinkronkan seluruh antrean tertunda
  Future<void> syncAllPending() async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      final connectivity = await Connectivity().checkConnectivity();
      if (!connectivity.any((r) => r != ConnectivityResult.none)) {
        _logger.d('Device is currently offline. Skipping sync.');
        return;
      }

      final pending = getPendingItems();
      if (pending.isEmpty) {
        return;
      }

      _logger.i('Starting sync for ${pending.length} pending report(s)...');

      for (var item in pending) {
        await syncItem(item);
      }
    } finally {
      _isSyncing = false;
      _updatePendingCount();
    }
  }

  /// Sinkronkan satu item laporan ke server backend (dengan Idempotency-Key)
  Future<bool> syncItem(ReportOutboxItem item) async {
    try {
      item.status = 'syncing';
      await _activeBox.put(item.uuid, item.toMap());

      // 1. Pastikan foto ter-upload ke Cloudinary jika belum
      final uploadedUrls = List<String>.from(item.remotePhotoUrls);

      if (uploadedUrls.isEmpty && item.localPhotoPaths.isNotEmpty) {
        for (var path in item.localPhotoPaths) {
          final file = File(path);
          if (await file.exists()) {
            final url = await uploadToCloudinary(path);
            if (url != null) {
              uploadedUrls.add(url);
            }
          }
        }
        item.remotePhotoUrls = uploadedUrls;
      }

      if (uploadedUrls.isEmpty && item.localPhotoPaths.isNotEmpty) {
        throw Exception('Gagal mengunggah foto laporan ke server penyimpanan.');
      }

      // 2. Kirim ke API Laravel dengan Header Idempotency-Key
      final uri = Uri.parse('${ApiClient.baseUrl}/reports');
      final request = http.MultipartRequest('POST', uri);

      final headers = Map<String, String>.from(ApiClient.headers);
      headers.remove('Content-Type');
      headers['Idempotency-Key'] = item.uuid; // 🛡️ Proteksi duplikasi
      request.headers.addAll(headers);

      request.fields['uuid'] = item.uuid;
      request.fields['latitude'] = item.latitude.toString();
      request.fields['longitude'] = item.longitude.toString();

      // Categories mapping
      request.fields['categories[0][id]'] = '1';
      request.fields['categories[0][available]'] = item.hasRamp ? '1' : '0';

      request.fields['categories[1][id]'] = '4';
      request.fields['categories[1][available]'] = item.hasElevator ? '1' : '0';

      request.fields['categories[2][id]'] = '2';
      request.fields['categories[2][available]'] = item.hasDisabledToilet ? '1' : '0';

      request.fields['categories[3][id]'] = '3';
      request.fields['categories[3][available]'] = item.hasDisabledParking ? '1' : '0';

      request.fields['photo_url'] = uploadedUrls.isNotEmpty
          ? uploadedUrls.join(',')
          : 'https://res.cloudinary.com/debmlrrkg/image/upload/v1779663916/IMG_2082-scaled_y65ag6.jpg';

      final streamedResponse = await request.send().timeout(const Duration(seconds: 30));

      if (streamedResponse.statusCode >= 200 && streamedResponse.statusCode < 300) {
        _logger.i('Successfully synced report ${item.uuid} (HTTP ${streamedResponse.statusCode})');
        item.status = 'synced';
        item.errorMessage = null;
        await _activeBox.put(item.uuid, item.toMap());
        _updatePendingCount();
        return true;
      } else {
        final respStr = await streamedResponse.stream.bytesToString();
        _logger.w('Sync failed for ${item.uuid}: HTTP ${streamedResponse.statusCode} - $respStr');
        item.status = 'failed';
        item.errorMessage = 'HTTP ${streamedResponse.statusCode}: $respStr';
        item.retryCount++;
        await _activeBox.put(item.uuid, item.toMap());
        return false;
      }
    } catch (e) {
      _logger.e('Exception syncing report ${item.uuid}: $e');
      item.status = 'failed';
      item.errorMessage = e.toString();
      item.retryCount++;
      await _activeBox.put(item.uuid, item.toMap());
      return false;
    }
  }

  /// Upload file foto ke Cloudinary
  Future<String?> uploadToCloudinary(String filePath) async {
    const cloudName = 'debmlrrkg';
    const apiKey = '195725588395627';
    const apiSecret = 'ic2RR5Cu9EqJmtQJSVQDDMk-X2M';

    final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final signatureString = 'timestamp=$timestamp$apiSecret';
    final bytes = utf8.encode(signatureString);
    final signature = sha1.convert(bytes).toString();

    final uri = Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload');
    final request = http.MultipartRequest('POST', uri)
      ..fields['api_key'] = apiKey
      ..fields['timestamp'] = timestamp.toString()
      ..fields['signature'] = signature
      ..files.add(await http.MultipartFile.fromPath('file', filePath));

    final response = await request.send().timeout(const Duration(seconds: 25));
    if (response.statusCode == 200) {
      final responseData = await response.stream.bytesToString();
      final jsonMap = jsonDecode(responseData);
      return jsonMap['secure_url'];
    }
    return null;
  }

  void dispose() {
    _connectivitySubscription?.cancel();
  }
}
