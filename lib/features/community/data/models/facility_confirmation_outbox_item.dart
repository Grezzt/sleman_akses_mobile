class FacilityConfirmationOutboxItem {
  final String uuid;
  final int mapLocationId;
  final String status; // still_valid | changed
  final String? comment;
  final String? localPhotoPath;
  String? remotePhotoUrl;
  final int crdtClock;
  final String crdtNodeId;
  final DateTime createdAt;
  String syncState;
  String? errorMessage;
  int retryCount;

  FacilityConfirmationOutboxItem({
    required this.uuid,
    required this.mapLocationId,
    required this.status,
    this.comment,
    this.localPhotoPath,
    this.remotePhotoUrl,
    required this.crdtClock,
    required this.crdtNodeId,
    DateTime? createdAt,
    this.syncState = 'pending',
    this.errorMessage,
    this.retryCount = 0,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'uuid': uuid,
      'mapLocationId': mapLocationId,
      'status': status,
      'comment': comment,
      'localPhotoPath': localPhotoPath,
      'remotePhotoUrl': remotePhotoUrl,
      'crdtClock': crdtClock,
      'crdtNodeId': crdtNodeId,
      'createdAt': createdAt.toIso8601String(),
      'syncState': syncState,
      'errorMessage': errorMessage,
      'retryCount': retryCount,
    };
  }

  factory FacilityConfirmationOutboxItem.fromMap(Map<dynamic, dynamic> map) {
    return FacilityConfirmationOutboxItem(
      uuid: map['uuid']?.toString() ?? '',
      mapLocationId: (map['mapLocationId'] as num?)?.toInt() ?? 0,
      status: map['status']?.toString() ?? 'still_valid',
      comment: map['comment']?.toString(),
      localPhotoPath: map['localPhotoPath']?.toString(),
      remotePhotoUrl: map['remotePhotoUrl']?.toString(),
      crdtClock: (map['crdtClock'] as num?)?.toInt() ?? 0,
      crdtNodeId: map['crdtNodeId']?.toString() ?? '',
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      syncState: map['syncState']?.toString() ?? 'pending',
      errorMessage: map['errorMessage']?.toString(),
      retryCount: (map['retryCount'] as num?)?.toInt() ?? 0,
    );
  }
}
