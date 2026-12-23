import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:logger/logger.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/services/crdt_clock_service.dart';
import '../../../report/data/services/report_sync_service.dart';
import '../models/facility_confirmation_outbox_item.dart';
import '../models/facility_feedback_outbox_item.dart';
import '../community_repository.dart';
import '../datasources/community_remote_data_source.dart';

enum CommunitySubmitResult { synced, queuedOffline }

class CommunitySyncService {
  CommunitySyncService._internal();
  static final CommunitySyncService _instance =
      CommunitySyncService._internal();
  factory CommunitySyncService() => _instance;

  static const String feedbackBoxName = 'facility_feedback_outbox_box';
  static const String confirmationBoxName =
      'facility_confirmation_outbox_box';

  final CommunityRepository _repository = CommunityRepository();
  final Logger _logger = Logger();

  Box? _feedbackBox;
  Box? _confirmationBox;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool _isSyncing = false;

  final ValueNotifier<int> pendingCountNotifier = ValueNotifier<int>(0);
  final ValueNotifier<int> dataVersionNotifier = ValueNotifier<int>(0);

  Future<void> init() async {
    try {
      await _ensureBoxes();
      _updatePendingCount();
      _connectivitySubscription?.cancel();
      _connectivitySubscription =
          Connectivity().onConnectivityChanged.listen((results) {
        final online = results.any((r) => r != ConnectivityResult.none);
        if (online) {
          syncAllPending();
        }
      });
      _logger.i('CommunitySyncService initialized');
    } catch (error) {
      _logger.w('CommunitySyncService init skipped: $error');
    }
  }

  Future<void> _ensureBoxes() async {
    if (_feedbackBox == null || !_feedbackBox!.isOpen) {
      _feedbackBox = Hive.isBoxOpen(feedbackBoxName)
          ? Hive.box(feedbackBoxName)
          : await Hive.openBox(feedbackBoxName);
    }
    if (_confirmationBox == null || !_confirmationBox!.isOpen) {
      _confirmationBox = Hive.isBoxOpen(confirmationBoxName)
          ? Hive.box(confirmationBoxName)
          : await Hive.openBox(confirmationBoxName);
    }
  }

  Future<bool> _isOnline() async {
    try {
      final result = await Connectivity().checkConnectivity();
      return result.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      return true;
    }
  }

  void _updatePendingCount() {
    final feedbackCount = _feedbackBox?.length ?? 0;
    final confirmationCount = _confirmationBox?.length ?? 0;
    pendingCountNotifier.value = feedbackCount + confirmationCount;
  }

  Future<CommunitySubmitResult> submitFeedback({
    required int mapLocationId,
    required List<String> categories,
    String? note,
    String? localPhotoPath,
    double? latitude,
    double? longitude,
  }) async {
    final stamp = await CrdtClockService().tick();
    final item = FacilityFeedbackOutboxItem(
      uuid: const Uuid().v4(),
      mapLocationId: mapLocationId,
      categories: categories,
      note: note,
      localPhotoPath: localPhotoPath,
      latitude: latitude,
      longitude: longitude,
      crdtClock: stamp.clock,
      crdtNodeId: stamp.nodeId,
    );

    if (!await _isOnline()) {
      await _saveFeedback(item);
      return CommunitySubmitResult.queuedOffline;
    }

    try {
      await _syncFeedbackItem(item);
      return CommunitySubmitResult.synced;
    } on CommunityApiException catch (error) {
      if (!error.retryable) rethrow;
      item.status = 'failed';
      item.errorMessage = error.message;
      await _saveFeedback(item);
      return CommunitySubmitResult.queuedOffline;
    } catch (error) {
      item.status = 'failed';
      item.errorMessage = error.toString();
      await _saveFeedback(item);
      return CommunitySubmitResult.queuedOffline;
    }
  }

  Future<CommunitySubmitResult> submitConfirmation({
    required int mapLocationId,
    required String status,
    String? comment,
    String? localPhotoPath,
  }) async {
    final stamp = await CrdtClockService().tick();
    final item = FacilityConfirmationOutboxItem(
      uuid: const Uuid().v4(),
      mapLocationId: mapLocationId,
      status: status,
      comment: comment,
      localPhotoPath: localPhotoPath,
      crdtClock: stamp.clock,
      crdtNodeId: stamp.nodeId,
    );

    if (!await _isOnline()) {
      await _saveConfirmation(item);
      return CommunitySubmitResult.queuedOffline;
    }

    try {
      await _syncConfirmationItem(item);
      return CommunitySubmitResult.synced;
    } on CommunityApiException catch (error) {
      if (!error.retryable) rethrow;
      item.syncState = 'failed';
      item.errorMessage = error.message;
      await _saveConfirmation(item);
      return CommunitySubmitResult.queuedOffline;
    } catch (error) {
      item.syncState = 'failed';
      item.errorMessage = error.toString();
      await _saveConfirmation(item);
      return CommunitySubmitResult.queuedOffline;
    }
  }

  Future<void> _saveFeedback(FacilityFeedbackOutboxItem item) async {
    await _ensureBoxes();
    await _feedbackBox!.put(item.uuid, item.toMap());
    _updatePendingCount();
  }

  Future<void> _saveConfirmation(FacilityConfirmationOutboxItem item) async {
    await _ensureBoxes();
    await _confirmationBox!.put(item.uuid, item.toMap());
    _updatePendingCount();
  }

  Future<void> _syncFeedbackItem(FacilityFeedbackOutboxItem item) async {
    if ((item.remotePhotoUrl == null || item.remotePhotoUrl!.isEmpty) &&
        item.localPhotoPath != null &&
        item.localPhotoPath!.isNotEmpty) {
      final uploaded =
          await ReportSyncService().uploadReportPhoto(item.localPhotoPath!);
      if (uploaded == null || uploaded.isEmpty) {
        throw const CommunityApiException(
          'Gagal mengunggah foto pengaduan.',
          retryable: true,
        );
      }
      item.remotePhotoUrl = uploaded;
    }

    await _repository.submitFeedback(item);
    await _ensureBoxes();
    await _feedbackBox!.delete(item.uuid);
    _updatePendingCount();
    dataVersionNotifier.value++;
  }

  Future<void> _syncConfirmationItem(
      FacilityConfirmationOutboxItem item) async {
    if ((item.remotePhotoUrl == null || item.remotePhotoUrl!.isEmpty) &&
        item.localPhotoPath != null &&
        item.localPhotoPath!.isNotEmpty) {
      final uploaded =
          await ReportSyncService().uploadReportPhoto(item.localPhotoPath!);
      if (uploaded == null || uploaded.isEmpty) {
        throw const CommunityApiException(
          'Gagal mengunggah foto komunitas.',
          retryable: true,
        );
      }
      item.remotePhotoUrl = uploaded;
    }

    await _repository.submitConfirmation(item);
    await _ensureBoxes();
    await _confirmationBox!.delete(item.uuid);
    _updatePendingCount();
    dataVersionNotifier.value++;
  }

  Future<void> syncAllPending() async {
    if (_isSyncing) return;
    await _ensureBoxes();
    if (!await _isOnline()) return;

    _isSyncing = true;
    try {
      final feedbackItems = _feedbackBox!.values
          .whereType<Map>()
          .map(FacilityFeedbackOutboxItem.fromMap)
          .toList();

      for (final item in feedbackItems) {
        try {
          await _syncFeedbackItem(item);
        } catch (error) {
          item.status = 'failed';
          item.errorMessage = error.toString();
          item.retryCount++;
          await _feedbackBox!.put(item.uuid, item.toMap());
        }
      }

      final confirmationItems = _confirmationBox!.values
          .whereType<Map>()
          .map(FacilityConfirmationOutboxItem.fromMap)
          .toList();

      for (final item in confirmationItems) {
        try {
          await _syncConfirmationItem(item);
        } catch (error) {
          item.syncState = 'failed';
          item.errorMessage = error.toString();
          item.retryCount++;
          await _confirmationBox!.put(item.uuid, item.toMap());
        }
      }
    } finally {
      _isSyncing = false;
      _updatePendingCount();
    }
  }

  int get pendingFeedbackCount => _feedbackBox?.length ?? 0;

  int get pendingConfirmationCount => _confirmationBox?.length ?? 0;

  void dispose() {
    _connectivitySubscription?.cancel();
    pendingCountNotifier.dispose();
    dataVersionNotifier.dispose();
  }
}
