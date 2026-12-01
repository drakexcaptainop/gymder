import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/coach.dart';
import '../../domain/models/student_profile.dart';
import '../../domain/repositories/student_profile_repository.dart';
import '../supabase_student_support.dart';

class SupabaseStudentProfileRepository implements StudentProfileRepository {
  SupabaseStudentProfileRepository(this._client);
  final SupabaseClient _client;
  @override
  Future<StudentProfile?> getStudentProfile(
    String userId,
  ) => studentGuard(() async {
    final row = await _client
        .from('student_profiles')
        .select('*,profiles!student_profiles_user_id_fkey(full_name)')
        .eq('user_id', userId)
        .maybeSingle();
    if (row == null) return null;
    return StudentProfile(
      userId: row['user_id'] as String,
      name: (row['profiles'] as Map<String, dynamic>?)?['full_name'] as String?,
      goals: List<String>.from(row['goals'] as List),
      level: StudentLevel.values.byName(row['level'] as String),
      modality: CoachModality.values.byName(
        row['modality'] == 'in_person' ? 'inPerson' : row['modality'] as String,
      ),
      radiusKm: row['radius_km'] as int,
      budgetMin: (row['budget_min'] as num).toDouble(),
      budgetMax: (row['budget_max'] as num).toDouble(),
      currencyCode: row['currency_code'] as String,
      age: row['age'] as int?,
      gender: row['gender'] as String?,
      city: row['city'] as String?,
      photoUrl: row['photo_url'] as String?,
      adFree: row['ad_free'] as bool,
      onboardingCompleted: row['onboarding_completed'] as bool,
    );
  });
  @override
  Future<StudentProfile> updateStudentProfile(StudentProfile profile) =>
      studentGuard(() async {
        studentActor(_client, profile.userId);
        if (profile.radiusKm <= 0 ||
            profile.budgetMin < 0 ||
            profile.budgetMax < profile.budgetMin ||
            (profile.age != null &&
                (profile.age! < 13 || profile.age! > 120)) ||
            (profile.name != null && profile.name!.trim().isEmpty)) {
          throw ArgumentError('Perfil inválido');
        }
        if (profile.name != null) {
          final updated = await _client
              .from('profiles')
              .update({'full_name': profile.name!.trim()})
              .eq('id', profile.userId)
              .select('id');
          if (updated.isEmpty) throw StateError('Perfil no encontrado');
        }
        await _client.from('student_profiles').upsert({
          'user_id': profile.userId,
          'goals': profile.goals
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList(),
          'level': profile.level.name,
          'modality': profile.modality == CoachModality.inPerson
              ? 'in_person'
              : profile.modality.name,
          'radius_km': profile.radiusKm,
          'budget_min': profile.budgetMin,
          'budget_max': profile.budgetMax,
          'currency_code': profile.currencyCode,
          'age': profile.age,
          'gender': profile.gender,
          'city': profile.city?.trim(),
          'photo_url': profile.photoUrl,
          'onboarding_completed': profile.onboardingCompleted,
        }, onConflict: 'user_id');
        return await getStudentProfile(profile.userId) ??
            (throw StateError('Perfil no encontrado'));
      });
}
