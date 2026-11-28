import '../models/coach.dart';
import '../models/swipe.dart';

/// Puerto de swipes del estudiante.
/// Supabase: tabla `swipes` (INSERT, SELECT, DELETE para deshacer) +
/// coordinación transaccional con `favorites` y `contact_requests`
/// ("Me interesa" / "Super interés" => favorito + solicitud pendiente;
/// el coach la resuelve con `resolveContactRequest` para crear el match).
abstract class SwipeRepository {
  /// Registra un swipe (`like | pass | superInterest`) para [studentId] y [coachId].
  /// Lanza `StateError` si el coach no existe/está inactivo o si se supera el
  /// límite gratuito de 1 super interés por día.
  Future<SwipeResult> recordSwipe({
    required String studentId,
    required String coachId,
    required SwipeType type,
    required String sessionId,
    String? message,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  });

  /// Deshace el último swipe de la sesión actual (máximo 1 por sesión en cuenta
  /// gratuita). Lanza `StateError` si ya se usó el deshacer en la sesión.
  /// Devuelve `null` si no hay swipes previos en la sesión.
  Future<Swipe?> undoLastSwipe({
    required String studentId,
    required String sessionId,
  });

  /// Swipes registrados durante [sessionId], en orden cronológico.
  Future<List<Swipe>> getSessionSwipes({
    required String studentId,
    required String sessionId,
  });

  /// IDs de coaches ya vistos por [studentId] en [sessionId] (para excluirlos del feed).
  Future<Set<String>> getSeenCoachIds({
    required String studentId,
    required String sessionId,
  });

  /// Coaches que el estudiante marcó como `pass` y aún no volvió a evaluar,
  /// más recientes primero ("Revisar los que pasaste").
  Future<List<Coach>> getPassedCoaches(String studentId);

  /// Permite que los coaches pasados vuelvan a aparecer en el feed al elegir
  /// "Revisar los que pasaste" (§7.1, §9).
  Future<void> resetPassedCoaches({
    required String studentId,
    required String sessionId,
  });

  /// Consulta los límites vigentes (super interés diario y deshacer por sesión).
  Future<SwipeLimits> getSwipeLimits({
    required String studentId,
    required String sessionId,
  });
}
