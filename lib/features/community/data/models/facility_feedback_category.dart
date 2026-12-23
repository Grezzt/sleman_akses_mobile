class FacilityFeedbackCategory {
  const FacilityFeedbackCategory({
    required this.code,
    required this.label,
    required this.actionType,
  });

  final String code;
  final String label;
  final String actionType;

  factory FacilityFeedbackCategory.fromJson(Map<String, dynamic> json) {
    return FacilityFeedbackCategory(
      code: (json['code'] ?? '').toString(),
      label: (json['label'] ?? '').toString(),
      actionType: (json['action_type'] ?? 'review').toString(),
    );
  }
}
