import '../../domain/models/student_profile.dart';
import '../../domain/repositories/student_profile_repository.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';

class AwsStudentProfileRepository implements StudentProfileRepository {
  AwsStudentProfileRepository(this._api);

  final AwsApiClient _api;

  @override
  Future<StudentProfile?> getStudentProfile(String userId) async {
    return awsNullable(
      await _api.call('student-profile', 'getStudentProfile', {
        'userId': userId,
      }),
      decodeStudentProfile,
    );
  }

  @override
  Future<StudentProfile> updateStudentProfile(StudentProfile profile) async {
    await requireAwsActor(_api, profile.userId);
    if (profile.radiusKm <= 0 ||
        !profile.budgetMin.isFinite ||
        !profile.budgetMax.isFinite ||
        profile.budgetMin < 0 ||
        profile.budgetMax < profile.budgetMin ||
        (profile.age != null && (profile.age! < 13 || profile.age! > 120)) ||
        (profile.name != null && profile.name!.trim().isEmpty)) {
      throw ArgumentError('Perfil inválido');
    }
    return decodeStudentProfile(
      await _api.call('student-profile', 'updateStudentProfile', {
        'profile': encodeStudentProfile(profile),
      }),
    );
  }
}
