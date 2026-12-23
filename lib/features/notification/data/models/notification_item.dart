class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    this.reportId,
    this.status,
    this.evaluationNote,
    required this.isRead,
    this.readAt,
    this.createdAt,
  });

  final String id;
  final String type;
  final String title;
  final String message;
  final int? reportId;
  final String? status;
  final String? evaluationNote;
  final bool isRead;
  final DateTime? readAt;
  final DateTime? createdAt;

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    return NotificationItem(
      id: (json['id'] ?? '').toString(),
      type: (json['type'] ?? 'general').toString(),
      title: (json['title'] ?? 'Notifikasi').toString(),
      message: (json['message'] ?? '').toString(),
      reportId: json['report_id'] is num
          ? (json['report_id'] as num).toInt()
          : int.tryParse('${json['report_id']}'),
      status: json['status']?.toString(),
      evaluationNote: json['evaluation_note']?.toString(),
      isRead: json['is_read'] == true,
      readAt: json['read_at'] != null
          ? DateTime.tryParse(json['read_at'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }

  NotificationItem copyWith({bool? isRead, DateTime? readAt}) {
    return NotificationItem(
      id: id,
      type: type,
      title: title,
      message: message,
      reportId: reportId,
      status: status,
      evaluationNote: evaluationNote,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt,
    );
  }
}
