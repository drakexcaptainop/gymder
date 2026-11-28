/// Roles públicos de la aplicación.
enum UserRole { student, coach }

/// Perfil autenticado. [id] identifica a la persona (profiles.id).
class AppUser {
  const AppUser({
    required this.id,
    required this.role,
    required this.name,
    required this.email,
    required this.createdAt,
    this.photoUrl,
    this.city,
    this.adFree = false,
    this.onboardingCompleted = false,
  });

  final String id;
  final UserRole role;
  final String name;
  final String email;
  final String? photoUrl;
  final String? city;
  final bool adFree;
  final bool onboardingCompleted;
  final DateTime createdAt;

  AppUser withEmail(String value) => AppUser(
    id: id,
    role: role,
    name: name,
    email: value,
    createdAt: createdAt,
    photoUrl: photoUrl,
    city: city,
    adFree: adFree,
    onboardingCompleted: onboardingCompleted,
  );

  /// Actualiza el estado de incorporación conservando la identidad.
  AppUser completeOnboarding() => AppUser(
    id: id,
    role: role,
    name: name,
    email: email,
    photoUrl: photoUrl,
    city: city,
    adFree: adFree,
    onboardingCompleted: true,
    createdAt: createdAt,
  );
}
