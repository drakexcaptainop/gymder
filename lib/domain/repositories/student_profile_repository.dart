import '../models/student_profile.dart';

/// Puerto de perfil del estudiante (§6.1, §7.7).
/// Supabase: tablas `profiles` y `student_profiles` (SELECT, UPSERT/UPDATE por `user_id`).
abstract class StudentProfileRepository {
  /// Obtiene el perfil del estudiante o `null` si no existe.
  Future<StudentProfile?> getStudentProfile(String userId);

  /// Crea o actualiza el perfil del estudiante y devuelve la versión guardada.
  Future<StudentProfile> updateStudentProfile(StudentProfile profile);
}
