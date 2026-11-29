import '../models/quick_reply_template.dart';

/// Puerto de plantillas de respuesta rápida del coach (§8.3).
/// Supabase: tabla `coach_quick_replies` (RLS por `coach_id`).
abstract class QuickReplyRepository {
  /// Lista ordenada por `sortOrder` ascendente y fecha de creación.
  Future<List<QuickReplyTemplate>> getTemplates(String coachId);

  /// Crea una nueva plantilla. Valida título y cuerpo no vacíos y límites.
  Future<QuickReplyTemplate> createTemplate({
    required String coachId,
    required String title,
    required String body,
  });

  /// Edita título y cuerpo de una plantilla existente del coach.
  Future<QuickReplyTemplate> updateTemplate({
    required String coachId,
    required String templateId,
    required String title,
    required String body,
  });

  /// Elimina una plantilla existente del coach.
  Future<void> deleteTemplate({
    required String coachId,
    required String templateId,
  });

  /// Elimina de forma idempotente todas las plantillas de un coach.
  Future<void> deleteAllTemplates(String coachId);
}
