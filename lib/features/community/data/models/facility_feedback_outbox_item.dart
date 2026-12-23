class FacilityFeedbackOutboxItem {
  final String uuid;
  final int mapLocationId;
  final List<String> categories;
  final String? note;
  final String? localPhotoPath;
  String? remotePhotoUrl;
  final double? latitude;
  final double? longitude;
  final int crdtClock;
  final String crdtNodeId;
  final DateTime createdAt;
  String status;
  String? errorMessage;
  int retryCount;

  FacilityFeedbackOutboxItem({
    required this.uuid,
    required this.mapLocationId,
    required this.categories,
    this.note,
    this.localPhotoPath,
    this.remotePhotoUrl,
    this.latitude,
    this.longitude,
    required this.crdtClock,
    required this.crdtNodeId,
    DateTime? createdAt,
    this.status = 'pending',
    this.errorMessage,
    this.retryCount = 0,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'uuid': uuid,
      'mapLocationId': mapLocationId,
      'categories': categories,
      'note': note,
      'localPhotoPath': localPhotoPath,
      'remotePhotoUrl': remotePhotoUrl,
      'latitude': latitude,
      'longitude': longitude,
      'crdtClock': crdtClock,
      'crdtNodeId': crdtNodeId,
      'createdAt': createdAt.toIso8601String(),
      'status': status,
      'errorMessage': errorMessage,
      'retryCount': retryCount,
    };
  }

  factory FacilityFeedbackOutboxItem.fromMap(Map<dynamic, dynamic> map) {
    return FacilityFeedbackOutboxItem(
      uuid: map['uuid']?.toString() ?? '',
      mapLocationId: (map['mapLocationId'] as num?)?.toInt() ?? 0,
      categories: (map['categories'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      note: map['note']?.toString(),
      localPhotoPath: map['localPhotoPath']?.toString(),
      remotePhotoUrl: map['remotePhotoUrl']?.toString(),
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      crdtClock: (map['crdtClock'] as num?)?.toInt() ?? 0,
      crdtNodeId: map['crdtNodeId']?.toString() ?? '',
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      status: map['status']?.toString() ?? 'pending',
      errorMessage: map['errorMessage']?.toString(),
      retryCount: (map['retryCount'] as num?)?.toInt() ?? 0,
    );
  }
}
