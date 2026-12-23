class CommunityComment {
  const CommunityComment({
    required this.id,
    required this.status,
    this.comment,
    this.photoUrl,
    required this.authorName,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final String status;
  final String? comment;
  final String? photoUrl;
  final String authorName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory CommunityComment.fromJson(Map<String, dynamic> json) {
    return CommunityComment(
      id: (json['id'] as num?)?.toInt() ?? 0,
      status: (json['status'] ?? '').toString(),
      comment: json['comment']?.toString(),
      photoUrl: json['photo_url']?.toString(),
      authorName: (json['author_name'] ?? 'Pengguna').toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }
}

class CommunityData {
  const CommunityData({
    required this.stillValidCount,
    required this.changedCount,
    required this.commentCount,
    required this.totalConfirmations,
    required this.comments,
  });

  final int stillValidCount;
  final int changedCount;
  final int commentCount;
  final int totalConfirmations;
  final List<CommunityComment> comments;

  factory CommunityData.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] is Map<String, dynamic>
        ? json['summary'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawComments = json['comments'];
    final comments = <CommunityComment>[];

    if (rawComments is List) {
      for (final item in rawComments) {
        if (item is Map<String, dynamic>) {
          comments.add(CommunityComment.fromJson(item));
        }
      }
    }

    return CommunityData(
      stillValidCount: (summary['still_valid_count'] as num?)?.toInt() ?? 0,
      changedCount: (summary['changed_count'] as num?)?.toInt() ?? 0,
      commentCount: (summary['comment_count'] as num?)?.toInt() ?? 0,
      totalConfirmations:
          (summary['total_confirmations'] as num?)?.toInt() ?? 0,
      comments: comments,
    );
  }
}
