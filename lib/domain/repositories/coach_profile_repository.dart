import '../models/coach_profile.dart';

/// Puerto de edición y publicación del perfil del coach (§6.2, §8.1, §8.4).
/// Supabase: tablas `coaches`, `profiles`, `coach_media` (orden de galería),
/// `coach_certifications` y `coach_verifications` (SELECT, UPDATE, UPSERT).
abstract class CoachProfileRepository {
  /// Obtiene el `coachId` asociado a un `profileId`, o `null` si aún no existe ficha.
  Future<String?> getCoachIdForProfile(String profileId);

  /// Provisiona de forma idempotente la ficha profesional de un perfil de coach
  /// y devuelve su `coachId`. Si ya existe una ficha para [profileId], la reutiliza.
  Future<String> ensureCoachProfile({
    required String profileId,
    required String displayName,
    String? city,
  });

  /// Obtiene el perfil editable del coach o `null` si no existe.
  Future<CoachProfile?> getCoachProfile(String coachId);

  /// Guarda los cambios del perfil del coach.
  /// Valida bio <= 300 caracteres y especialidades <= 5 (lanza `ArgumentError`).
  Future<CoachProfile> updateCoachProfile(CoachProfile profile);

  /// Reordena la galería del coach. El primer elemento pasa a ser la portada.
  Future<CoachProfile> reorderGallery({
    required String coachId,
    required List<String> orderedUrls,
  });

  /// Activa u oculta el perfil del coach en el feed.
  Future<CoachProfile> setVisibility({
    required String coachId,
    required bool visible,
  });

  /// Pausa o reanuda la aparición del coach en el feed.
  Future<CoachProfile> setPaused({
    required String coachId,
    required bool isPaused,
  });

  /// Calcula el porcentaje de completitud, la lista de pendientes y si el
  /// perfil ya cumple los requisitos para aparecer en el feed (pasos 1–3 y >=3 fotos).
  Future<CoachProfileCompletion> getProfileCompletion(String coachId);

  /// Envía documentos de identidad y certificación para verificación (§8.4).
  Future<CoachProfile> submitVerification({
    required String coachId,
    required String idDocumentUrl,
    required String certificationDocumentUrl,
  });

  /// Elimina de forma idempotente la ficha del coach y la retira del catálogo.
  Future<void> deleteCoachProfile(String coachId);

  /// Emite el `coachId` cada vez que cambia una ficha profesional.
  Stream<String> get onProfileChanged => const Stream<String>.empty();
}
