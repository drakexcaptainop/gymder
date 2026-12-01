import '../../domain/models/coach.dart';
import '../../domain/repositories/coach_repository.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';

class AwsCoachRepository implements CoachRepository {
  AwsCoachRepository(this._api);

  final AwsApiClient _api;

  @override
  Future<List<Coach>> getDiscoveryCoaches() async {
    return awsList(
      await _api.call('coaches', 'getDiscoveryCoaches'),
      decodeCoach,
    );
  }

  @override
  Future<Coach?> getCoachById(String id) async {
    return awsNullable(
      await _api.call('coaches', 'getCoachById', {'id': id}),
      decodeCoach,
    );
  }

  @override
  Future<List<Coach>> getCoachesBySpecialty(String specialty) async {
    return awsList(
      await _api.call('coaches', 'getCoachesBySpecialty', {
        'specialty': specialty,
      }),
      decodeCoach,
    );
  }
}
