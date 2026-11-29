import '../../domain/models/quick_reply_template.dart';
import '../../domain/repositories/quick_reply_repository.dart';
import '../datasources/mock/mock_coaches_data.dart';

/// Implementación mock en memoria de [QuickReplyRepository].
class MockQuickReplyRepository implements QuickReplyRepository {
  final DateTime Function() _clock;
  final List<QuickReplyTemplate> _templates;
  int _sequence = 100;

  MockQuickReplyRepository({DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc()),
      _templates = [
        QuickReplyTemplate(
          id: 'qr_1',
          coachId: kMockCoachId,
          title: 'Saludo inicial',
          body:
              '¡Hola! Gracias por tu interés. ¿Cuál es tu objetivo principal?',
          sortOrder: 0,
          createdAt: DateTime.utc(2026, 11, 1, 10, 0),
          updatedAt: DateTime.utc(2026, 11, 1, 10, 0),
        ),
        QuickReplyTemplate(
          id: 'qr_2',
          coachId: kMockCoachId,
          title: 'Horarios disponibles',
          body: 'Te paso los horarios disponibles esta semana para coordinar.',
          sortOrder: 1,
          createdAt: DateTime.utc(2026, 11, 1, 10, 5),
          updatedAt: DateTime.utc(2026, 11, 1, 10, 5),
        ),
        QuickReplyTemplate(
          id: 'qr_3',
          coachId: kMockCoachId,
          title: 'Lesiones previas',
          body:
              '¿Tienes alguna lesión o molestia previa que deba tener en cuenta?',
          sortOrder: 2,
          createdAt: DateTime.utc(2026, 11, 1, 10, 10),
          updatedAt: DateTime.utc(2026, 11, 1, 10, 10),
        ),
      ];

  ({String title, String body}) _validate(String title, String body) {
    final trimmedTitle = title.trim();
    final trimmedBody = body.trim();
    if (trimmedTitle.isEmpty) {
      throw ArgumentError('El título de la plantilla es obligatorio');
    }
    if (trimmedTitle.length > QuickReplyTemplate.maxTitleLength) {
      throw ArgumentError(
        'El título no puede superar ${QuickReplyTemplate.maxTitleLength} caracteres',
      );
    }
    if (trimmedBody.isEmpty) {
      throw ArgumentError('El mensaje de la plantilla es obligatorio');
    }
    if (trimmedBody.length > QuickReplyTemplate.maxBodyLength) {
      throw ArgumentError(
        'El mensaje no puede superar ${QuickReplyTemplate.maxBodyLength} caracteres',
      );
    }
    return (title: trimmedTitle, body: trimmedBody);
  }

  @override
  Future<List<QuickReplyTemplate>> getTemplates(String coachId) async {
    await Future.delayed(const Duration(milliseconds: 30));
    final list = _templates.where((t) => t.coachId == coachId).toList()
      ..sort((a, b) {
        final orderCmp = a.sortOrder.compareTo(b.sortOrder);
        if (orderCmp != 0) return orderCmp;
        return a.createdAt.compareTo(b.createdAt);
      });
    return list;
  }

  @override
  Future<QuickReplyTemplate> createTemplate({
    required String coachId,
    required String title,
    required String body,
  }) async {
    await Future.delayed(const Duration(milliseconds: 40));
    final validated = _validate(title, body);
    _sequence++;
    final now = _clock().toUtc();
    final existing = _templates.where((t) => t.coachId == coachId);
    final nextOrder = existing.isEmpty
        ? 0
        : existing.map((t) => t.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
    final template = QuickReplyTemplate(
      id: 'qr_$_sequence',
      coachId: coachId,
      title: validated.title,
      body: validated.body,
      sortOrder: nextOrder,
      createdAt: now,
      updatedAt: now,
    );
    _templates.add(template);
    return template;
  }

  @override
  Future<QuickReplyTemplate> updateTemplate({
    required String coachId,
    required String templateId,
    required String title,
    required String body,
  }) async {
    await Future.delayed(const Duration(milliseconds: 40));
    final validated = _validate(title, body);
    final index = _templates.indexWhere((t) => t.id == templateId);
    if (index == -1) {
      throw StateError('Plantilla no encontrada');
    }
    if (_templates[index].coachId != coachId) {
      throw StateError('La plantilla no pertenece a este coach');
    }
    final updated = _templates[index].copyWith(
      title: validated.title,
      body: validated.body,
      updatedAt: _clock().toUtc(),
    );
    _templates[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteTemplate({
    required String coachId,
    required String templateId,
  }) async {
    await Future.delayed(const Duration(milliseconds: 40));
    final index = _templates.indexWhere((t) => t.id == templateId);
    if (index == -1) {
      throw StateError('Plantilla no encontrada');
    }
    if (_templates[index].coachId != coachId) {
      throw StateError('La plantilla no pertenece a este coach');
    }
    _templates.removeAt(index);
  }

  @override
  Future<void> deleteAllTemplates(String coachId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _templates.removeWhere((t) => t.coachId == coachId);
  }
}
