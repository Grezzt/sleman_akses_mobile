import 'datasources/community_remote_data_source.dart';
import 'models/community_data.dart';
import 'models/facility_confirmation_outbox_item.dart';
import 'models/facility_feedback_category.dart';
import 'models/facility_feedback_outbox_item.dart';

class CommunityRepository {
  CommunityRepository({CommunityRemoteDataSource? remote})
      : _remote = remote ?? CommunityRemoteDataSource();

  final CommunityRemoteDataSource _remote;

  Future<List<FacilityFeedbackCategory>> getFeedbackCategories() =>
      _remote.getFeedbackCategories();

  Future<CommunityData> getCommunity(int mapLocationId) =>
      _remote.getCommunity(mapLocationId);

  Future<void> submitFeedback(FacilityFeedbackOutboxItem item) =>
      _remote.submitFeedback(item);

  Future<void> submitConfirmation(FacilityConfirmationOutboxItem item) =>
      _remote.submitConfirmation(item);
}
