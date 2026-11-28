import '../../domain/models/student_profile.dart';
import '../../domain/repositories/student_profile_repository.dart';

/// Obtiene el perfil del estudiante (§6.1, §7.7).
class GetStudentProfile {
  final StudentProfileRepository _repository;

  const GetStudentProfile(this._repository);

  Future<StudentProfile?> call(String userId) =>
      _repository.getStudentProfile(userId);
}

/// Actualiza el perfil y preferencias de búsqueda del estudiante (§6.1, §7.7).
class UpdateStudentProfile {
  final StudentProfileRepository _repository;

  const UpdateStudentProfile(this._repository);

  Future<StudentProfile> call(StudentProfile profile) =>
      _repository.updateStudentProfile(profile);
}
