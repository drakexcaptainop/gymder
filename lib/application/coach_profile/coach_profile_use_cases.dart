import '../../domain/models/coach_profile.dart';
import '../../domain/repositories/chat_repository.dart';
import '../../domain/repositories/coach_profile_repository.dart';
import '../../domain/repositories/contact_request_repository.dart';
import '../../domain/repositories/plan_repository.dart';
import '../../domain/repositories/quick_reply_repository.dart';
import '../../domain/services/media_storage.dart';
import '../../domain/services/push_notification_service.dart';

/// Resuelve el `coachId` asociado a un `profileId` autenticado, o `null` si no existe.
class GetCoachIdForProfile {
  final CoachProfileRepository _repository;

  const GetCoachIdForProfile(this._repository);

  Future<String?> call(String profileId) =>
      _repository.getCoachIdForProfile(profileId);
}

/// Provisiona de forma idempotente la ficha profesional de un perfil de coach
/// y devuelve su `coachId`.
class EnsureCoachProfile {
  final CoachProfileRepository _repository;

  const EnsureCoachProfile(this._repository);

  Future<String> call({
    required String profileId,
    required String displayName,
    String? city,
  }) => _repository.ensureCoachProfile(
    profileId: profileId,
    displayName: displayName,
    city: city,
  );
}

/// Obtiene el perfil editable del coach (§8.4).
class GetCoachProfile {
  final CoachProfileRepository _repository;

  const GetCoachProfile(this._repository);

  Future<CoachProfile?> call(String coachId) =>
      _repository.getCoachProfile(coachId);
}

/// Actualiza los datos editables del coach (valida bio <= 300 y máx. 5 especialidades).
class UpdateCoachProfile {
  final CoachProfileRepository _repository;

  const UpdateCoachProfile(this._repository);

  Future<CoachProfile> call(CoachProfile profile) =>
      _repository.updateCoachProfile(profile);
}

/// Reordena la galería del coach; la primera foto pasa a ser portada.
class ReorderCoachGallery {
  final CoachProfileRepository _repository;

  const ReorderCoachGallery(this._repository);

  Future<CoachProfile> call({
    required String coachId,
    required List<String> orderedUrls,
  }) => _repository.reorderGallery(coachId: coachId, orderedUrls: orderedUrls);
}

/// Activa u oculta la visibilidad pública del perfil del coach (§8.1).
class SetCoachVisibility {
  final CoachProfileRepository _repository;

  const SetCoachVisibility(this._repository);

  Future<CoachProfile> call({
    required String coachId,
    required bool visible,
  }) => _repository.setVisibility(coachId: coachId, visible: visible);
}

/// Pausa o reanuda el perfil del coach (§8.4).
class SetCoachPaused {
  final CoachProfileRepository _repository;

  const SetCoachPaused(this._repository);

  Future<CoachProfile> call({
    required String coachId,
    required bool isPaused,
  }) => _repository.setPaused(coachId: coachId, isPaused: isPaused);
}

/// Porcentaje de completitud, pendientes y elegibilidad para el feed (§6.2, §8.1).
class GetCoachProfileCompletion {
  final CoachProfileRepository _repository;

  const GetCoachProfileCompletion(this._repository);

  Future<CoachProfileCompletion> call(String coachId) =>
      _repository.getProfileCompletion(coachId);
}

/// Envía documentos para obtener el badge "Verificado" (§8.4).
class SubmitCoachVerification {
  final CoachProfileRepository _repository;

  const SubmitCoachVerification(this._repository);

  Future<CoachProfile> call({
    required String coachId,
    required String idDocumentUrl,
    required String certificationDocumentUrl,
  }) => _repository.submitVerification(
    coachId: coachId,
    idDocumentUrl: idDocumentUrl,
    certificationDocumentUrl: certificationDocumentUrl,
  );
}

/// Elimina de forma idempotente la ficha pública, planes, plantillas,
/// solicitudes, conversaciones y archivos vinculados de una cuenta de coach (§8.4).
class DeleteCoachAccountData {
  final CoachProfileRepository _coachProfiles;
  final PlanRepository _plans;
  final QuickReplyRepository _quickReplies;
  final ContactRequestRepository _contactRequests;
  final ChatRepository _chat;
  final MediaStorage _mediaStorage;
  final PushNotificationService _pushService;

  const DeleteCoachAccountData({
    required CoachProfileRepository coachProfiles,
    required PlanRepository plans,
    required QuickReplyRepository quickReplies,
    required ContactRequestRepository contactRequests,
    required ChatRepository chat,
    required MediaStorage mediaStorage,
    required PushNotificationService pushService,
  }) : _coachProfiles = coachProfiles,
       _plans = plans,
       _quickReplies = quickReplies,
       _contactRequests = contactRequests,
       _chat = chat,
       _mediaStorage = mediaStorage,
       _pushService = pushService;

  Future<void> call({
    required String coachId,
    required String profileId,
  }) async {
    final profile = await _coachProfiles.getCoachProfile(coachId);
    if (profile != null) {
      final urls = <String>[
        if (profile.avatarUrl != null) profile.avatarUrl!,
        ...profile.gallery,
        if (profile.shortVideoUrl != null) profile.shortVideoUrl!,
      ];
      for (final url in urls) {
        if (url.startsWith('local://media/')) {
          final path = url.substring('local://media/'.length);
          try {
            await _mediaStorage.deleteMedia(path);
          } catch (_) {
            // Limpieza best-effort de medios locales.
          }
        }
      }
    }

    await _plans.deleteAllCoachPlans(coachId);
    await _quickReplies.deleteAllTemplates(coachId);
    await _contactRequests.deleteRequestsForCoach(coachId);
    await _chat.deleteConversationsForCoach(coachId);
    await _coachProfiles.deleteCoachProfile(coachId);

    try {
      final token = await _pushService.getRegisteredToken(profileId);
      if (token != null) {
        await _pushService.unregisterToken(userId: profileId, token: token);
      }
    } catch (_) {
      // No bloquear la eliminación por fallo en revocación de push.
    }
  }
}
