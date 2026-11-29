import '../../domain/models/quick_reply_template.dart';
import '../../domain/repositories/quick_reply_repository.dart';

/// Lista las plantillas de respuesta rápida del coach (§8.3).
class GetQuickReplyTemplates {
  final QuickReplyRepository _repository;

  const GetQuickReplyTemplates(this._repository);

  Future<List<QuickReplyTemplate>> call(String coachId) =>
      _repository.getTemplates(coachId);
}

/// Crea una plantilla de respuesta rápida para el coach (§8.3).
class CreateQuickReplyTemplate {
  final QuickReplyRepository _repository;

  const CreateQuickReplyTemplate(this._repository);

  Future<QuickReplyTemplate> call({
    required String coachId,
    required String title,
    required String body,
  }) => _repository.createTemplate(coachId: coachId, title: title, body: body);
}

/// Edita una plantilla de respuesta rápida existente (§8.3).
class UpdateQuickReplyTemplate {
  final QuickReplyRepository _repository;

  const UpdateQuickReplyTemplate(this._repository);

  Future<QuickReplyTemplate> call({
    required String coachId,
    required String templateId,
    required String title,
    required String body,
  }) => _repository.updateTemplate(
    coachId: coachId,
    templateId: templateId,
    title: title,
    body: body,
  );
}

/// Elimina una plantilla de respuesta rápida del coach (§8.3).
class DeleteQuickReplyTemplate {
  final QuickReplyRepository _repository;

  const DeleteQuickReplyTemplate(this._repository);

  Future<void> call({required String coachId, required String templateId}) =>
      _repository.deleteTemplate(coachId: coachId, templateId: templateId);
}
