import 'dart:convert';

class ReportOutboxItem {
  final String uuid;
  final double latitude;
  final double longitude;
  final List<String> localPhotoPaths;
  List<String> remotePhotoUrls;
  final bool hasRamp;
  final bool hasElevator;
  final bool hasDisabledToilet;
  final bool hasDisabledParking;
  int crdtClock;
  String crdtNodeId;
  final DateTime createdAt;
  String status; // 'pending', 'syncing', 'synced', 'failed'
  String? errorMessage;
  int retryCount;

  ReportOutboxItem({
    required this.uuid,
    required this.latitude,
    required this.longitude,
    required this.localPhotoPaths,
    List<String>? remotePhotoUrls,
    required this.hasRamp,
    required this.hasElevator,
    required this.hasDisabledToilet,
    required this.hasDisabledParking,
    this.crdtClock = 0,
    this.crdtNodeId = '',
    DateTime? createdAt,
    this.status = 'pending',
    this.errorMessage,
    this.retryCount = 0,
  })  : remotePhotoUrls = remotePhotoUrls ?? [],
        createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'uuid': uuid,
      'latitude': latitude,
      'longitude': longitude,
      'localPhotoPaths': localPhotoPaths,
      'remotePhotoUrls': remotePhotoUrls,
      'hasRamp': hasRamp,
      'hasElevator': hasElevator,
      'hasDisabledToilet': hasDisabledToilet,
      'hasDisabledParking': hasDisabledParking,
      'crdtClock': crdtClock,
      'crdtNodeId': crdtNodeId,
      'createdAt': createdAt.toIso8601String(),
      'status': status,
      'errorMessage': errorMessage,
      'retryCount': retryCount,
    };
  }

  factory ReportOutboxItem.fromMap(Map<dynamic, dynamic> map) {
    return ReportOutboxItem(
      uuid: map['uuid'] as String? ?? '',
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
      localPhotoPaths: (map['localPhotoPaths'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      remotePhotoUrls: (map['remotePhotoUrls'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      hasRamp: map['hasRamp'] as bool? ?? false,
      hasElevator: map['hasElevator'] as bool? ?? false,
      hasDisabledToilet: map['hasDisabledToilet'] as bool? ?? false,
      hasDisabledParking: map['hasDisabledParking'] as bool? ?? false,
      crdtClock: (map['crdtClock'] as num?)?.toInt() ?? 0,
      crdtNodeId: map['crdtNodeId']?.toString() ?? '',
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      status: map['status'] as String? ?? 'pending',
      errorMessage: map['errorMessage'] as String?,
      retryCount: (map['retryCount'] as int?) ?? 0,
    );
  }

  String toJson() => jsonEncode(toMap());

  factory ReportOutboxItem.fromJson(String source) =>
      ReportOutboxItem.fromMap(jsonDecode(source) as Map<dynamic, dynamic>);
}
