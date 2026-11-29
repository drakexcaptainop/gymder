import '../models/contact_request.dart';

/// Puerto de solicitudes de contacto / matches (§7.5, §8.2, §9).
/// Supabase: tabla `contact_requests` (INSERT, SELECT, UPDATE con triggers de
/// apertura de conversación y notificación).
abstract class ContactRequestRepository {
  /// Envía una solicitud. Lanza StateError si ya hay una pendiente con ese coach
  /// o si el coach no existe / está inactivo.
  Future<ContactRequest> createRequest({
    required String studentId,
    required String coachId,
    String? message,
    bool isSuperInterest = false,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
    String? studentGoal,
  });

  Future<List<ContactRequest>> getStudentRequests(String studentId);

  /// Solicitudes recibidas por un coach, más recientes primero.
  Future<List<ContactRequest>> getCoachRequests(String coachId);

  /// El coach acepta o rechaza una solicitud pendiente.
  Future<ContactRequest> resolveRequest({
    required String requestId,
    required String coachId,
    required ContactRequestStatus status,
  });

  /// Solo se puede cancelar una solicitud pendiente.
  Future<ContactRequest> cancelRequest(String requestId);

  /// Elimina de forma idempotente todas las solicitudes asociadas a un coach.
  Future<void> deleteRequestsForCoach(String coachId);
}
