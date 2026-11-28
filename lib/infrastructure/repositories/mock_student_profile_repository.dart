import '../../domain/models/student_profile.dart';
import '../../domain/repositories/student_profile_repository.dart';
import '../datasources/mock/mock_profiles_data.dart';

class MockStudentProfileRepository implements StudentProfileRepository {
  final Map<String, StudentProfile> _profiles = {
    for (final profile in kMockStudentProfiles) profile.userId: profile,
  };

  @override
  Future<StudentProfile?> getStudentProfile(String userId) async {
    await Future.delayed(const Duration(milliseconds: 40));
    return _profiles[userId];
  }

  @override
  Future<StudentProfile> updateStudentProfile(StudentProfile profile) async {
    await Future.delayed(const Duration(milliseconds: 40));
    if (profile.userId.trim().isEmpty) {
      throw ArgumentError('userId es obligatorio');
    }
    if (profile.radiusKm <= 0) {
      throw ArgumentError('El radio de búsqueda debe ser mayor a 0 km');
    }
    if (profile.budgetMin < 0 || profile.budgetMax < profile.budgetMin) {
      throw ArgumentError('El rango de presupuesto no es válido');
    }
    if (profile.age != null && (profile.age! < 13 || profile.age! > 120)) {
      throw ArgumentError('La edad debe estar entre 13 y 120 años');
    }

    final normalized = profile.copyWith(
      name: profile.name?.trim(),
      city: profile.city?.trim(),
      goals: List.unmodifiable(
        profile.goals.map((g) => g.trim()).where((g) => g.isNotEmpty),
      ),
    );
    _profiles[normalized.userId] = normalized;
    return normalized;
  }
}
