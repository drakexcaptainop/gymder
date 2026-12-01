import '../../domain/models/quick_reply_template.dart';
import '../../domain/repositories/quick_reply_repository.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';

class AwsQuickReplyRepository implements QuickReplyRepository {
  AwsQuickReplyRepository(this._api);

  final AwsApiClient _api;

  @override
  Future<List<QuickReplyTemplate>> getTemplates(String coachId) async {
    await requireAwsActor(_api);
    return awsList(
      await _api.call('quick-replies', 'getTemplates', {'coachId': coachId}),
      decodeQuickReplyTemplate,
    );
  }

  @override
  Future<QuickReplyTemplate> createTemplate({
    required String coachId,
    required String title,
    required String body,
  }) async {
    await requireAwsActor(_api);
    _validateTemplate(title.trim(), body.trim());
    return decodeQuickReplyTemplate(
      await _api.call('quick-replies', 'createTemplate', {
        'coachId': coachId,
        'title': title.trim(),
        'body': body.trim(),
      }),
    );
  }

  @override
  Future<QuickReplyTemplate> updateTemplate({
    required String coachId,
    required String templateId,
    required String title,
    required String body,
  }) async {
    await requireAwsActor(_api);
    _validateTemplate(title.trim(), body.trim());
    return decodeQuickReplyTemplate(
      await _api.call('quick-replies', 'updateTemplate', {
        'coachId': coachId,
        'templateId': templateId,
        'title': title.trim(),
        'body': body.trim(),
      }),
    );
  }

  @override
  Future<void> deleteTemplate({
    required String coachId,
    required String templateId,
  }) async {
    await requireAwsActor(_api);
    await _api.call('quick-replies', 'deleteTemplate', {
      'coachId': coachId,
      'templateId': templateId,
    });
  }

  @override
  Future<void> deleteAllTemplates(String coachId) async {
    await requireAwsActor(_api);
    await _api.call('quick-replies', 'deleteAllTemplates', {
      'coachId': coachId,
    });
  }

  void _validateTemplate(String title, String body) {
    if (title.isEmpty ||
        title.length > 60 ||
        body.isEmpty ||
        body.length > 500) {
      throw ArgumentError('Plantilla inválida');
    }
  }
}
