import 'coach.dart';

/// Nivel de entrenamiento del estudiante (§6.1).
enum StudentLevel { beginner, intermediate, advanced }

/// Perfil del estudiante (§6.1, §7.7, §10).
/// Alimenta el ordenamiento del feed y el cálculo de compatibilidad.
class StudentProfile {
  final String userId; // profiles.id
  final String? name;
  final List<String> goals; // objetivos[]
  final StudentLevel level;
  final CoachModality modality;
  final int radiusKm;
  final double budgetMin;
  final double budgetMax;
  final String currencyCode;
  final int? age;
  final String? gender; // opcional
  final String? city;
  final String? photoUrl;
  final bool adFree; // flag futuro "Sin anuncios" (§7.1)
  final bool onboardingCompleted;

  const StudentProfile({
    required this.userId,
    this.name,
    this.goals = const [],
    this.level = StudentLevel.beginner,
    this.modality = CoachModality.hybrid,
    this.radiusKm = 10,
    this.budgetMin = 0,
    this.budgetMax = 300,
    this.currencyCode = 'BOB',
    this.age,
    this.gender,
    this.city,
    this.photoUrl,
    this.adFree = false,
    this.onboardingCompleted = false,
  });

  StudentProfile copyWith({
    String? name,
    List<String>? goals,
    StudentLevel? level,
    CoachModality? modality,
    int? radiusKm,
    double? budgetMin,
    double? budgetMax,
    String? currencyCode,
    int? age,
    String? gender,
    String? city,
    String? photoUrl,
    bool? adFree,
    bool? onboardingCompleted,
  }) {
    return StudentProfile(
      userId: userId,
      name: name ?? this.name,
      goals: goals ?? this.goals,
      level: level ?? this.level,
      modality: modality ?? this.modality,
      radiusKm: radiusKm ?? this.radiusKm,
      budgetMin: budgetMin ?? this.budgetMin,
      budgetMax: budgetMax ?? this.budgetMax,
      currencyCode: currencyCode ?? this.currencyCode,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      city: city ?? this.city,
      photoUrl: photoUrl ?? this.photoUrl,
      adFree: adFree ?? this.adFree,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
    );
  }
}
