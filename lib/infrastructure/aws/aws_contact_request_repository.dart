import '../../domain/models/contact_request.dart';
import '../../domain/repositories/contact_request_repository.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';

class AwsContactRequestRepository implements ContactRequestRepository {
  AwsContactRequestRepository(this._api);

  final AwsApiClient _api;

  @override
  Future<ContactRequest> createRequest({
    required String studentId,
    required String coachId,
    String? message,
    bool isSuperInterest = false,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
    String? studentGoal,
  }) async {
    await requireAwsActor(_api, studentId);
    return decodeContactRequest(
      await _api.call('contact-requests', 'createRequest', {
        'studentId': studentId,
        'coachId': coachId,
        'message': awsOptionalText(message),
        'inquiredPlanId': inquiredPlanId,
        'inquiredPlanTitle': inquiredPlanTitle,
        'studentGoal': studentGoal,
      }),
    );
  }

  @override
  Future<List<ContactRequest>> getStudentRequests(String studentId) async {
    await requireAwsActor(_api, studentId);
    return awsList(
      await _api.call('contact-requests', 'getStudentRequests', {
        'studentId': studentId,
      }),
      decodeContactRequest,
    );
  }

  @override
  Future<List<ContactRequest>> getCoachRequests(String coachId) async {
    await requireAwsActor(_api);
    return awsList(
      await _api.call('contact-requests', 'getCoachRequests', {
        'coachId': coachId,
      }),
      decodeContactRequest,
    );
  }

  @override
  Future<ContactRequest> resolveRequest({
    required String requestId,
    required String coachId,
    required ContactRequestStatus status,
  }) async {
    await requireAwsActor(_api);
    if (status != ContactRequestStatus.accepted &&
        status != ContactRequestStatus.declined) {
      throw ArgumentError('Estado inválido');
    }
    return decodeContactRequest(
      await _api.call('contact-requests', 'resolveRequest', {
        'requestId': requestId,
        'coachId': coachId,
        'status': status.name,
      }),
    );
  }

  @override
  Future<ContactRequest> cancelRequest(String requestId) async {
    await requireAwsActor(_api);
    return decodeContactRequest(
      await _api.call('contact-requests', 'cancelRequest', {
        'requestId': requestId,
      }),
    );
  }

  @override
  Future<void> deleteRequestsForCoach(String coachId) async {
    await requireAwsActor(_api);
    await _api.call('contact-requests', 'deleteRequestsForCoach', {
      'coachId': coachId,
    });
  }
}
