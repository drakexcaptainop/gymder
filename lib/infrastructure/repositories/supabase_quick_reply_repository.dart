import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/quick_reply_template.dart';
import '../../domain/repositories/quick_reply_repository.dart';
import '../supabase_chat_support.dart';

class SupabaseQuickReplyRepository implements QuickReplyRepository {
  final SupabaseClient client;
  SupabaseQuickReplyRepository(this.client);
  QuickReplyTemplate _map(Map<String, dynamic> row) => QuickReplyTemplate(
    id: row['id'],
    coachId: row['coach_id'],
    title: row['title'],
    body: row['body'],
    sortOrder: row['sort_order'],
    createdAt: chatDate(row['created_at']),
    updatedAt: chatDate(row['updated_at']),
  );
  ({String title, String body}) _validate(String title, String body) {
    title = title.trim();
    body = body.trim();
    if (title.isEmpty || title.length > 60 || body.isEmpty || body.length > 500)
      throw ArgumentError('Plantilla inválida');
    return (title: title, body: body);
  }

  @override
  Future<List<QuickReplyTemplate>> getTemplates(String coachId) =>
      chatRequest(() async {
        chatActor(client);
        final rows = <Map<String, dynamic>>[];
        const size = 500;
        while (true) {
          final page = await client
              .from('coach_quick_replies')
              .select()
              .eq('coach_id', coachId)
              .order('sort_order', ascending: true)
              .order('created_at', ascending: true)
              .order('id', ascending: true)
              .range(rows.length, rows.length + size - 1);
          rows.addAll(page);
          if (page.length < size) break;
        }
        return rows.map(_map).toList();
      });
  @override
  Future<QuickReplyTemplate> createTemplate({
    required String coachId,
    required String title,
    required String body,
  }) => chatRequest(() async {
    chatActor(client);
    final v = _validate(title, body);
    final rows = await client
        .from('coach_quick_replies')
        .select('sort_order')
        .eq('coach_id', coachId)
        .order('sort_order', ascending: false)
        .order('id', ascending: true)
        .limit(1);
    final row = await client
        .from('coach_quick_replies')
        .insert({
          'coach_id': coachId,
          'title': v.title,
          'body': v.body,
          'sort_order': rows.isEmpty
              ? 0
              : (rows.first['sort_order'] as int) + 1,
        })
        .select()
        .maybeSingle();
    if (row == null) throw StateError('Recurso no visible');
    return _map(row);
  });
  @override
  Future<QuickReplyTemplate> updateTemplate({
    required String coachId,
    required String templateId,
    required String title,
    required String body,
  }) => chatRequest(() async {
    chatActor(client);
    final v = _validate(title, body);
    final row = await client
        .from('coach_quick_replies')
        .update({'title': v.title, 'body': v.body})
        .eq('id', templateId)
        .eq('coach_id', coachId)
        .select()
        .maybeSingle();
    if (row == null) throw StateError('Plantilla no encontrada');
    return _map(row);
  });
  @override
  Future<void> deleteTemplate({
    required String coachId,
    required String templateId,
  }) => chatRequest(() async {
    chatActor(client);
    final rows = await client
        .from('coach_quick_replies')
        .delete()
        .eq('id', templateId)
        .eq('coach_id', coachId)
        .select('id');
    if (rows.isEmpty) throw StateError('Plantilla no encontrada');
  });
  @override
  Future<void> deleteAllTemplates(String coachId) => chatRequest(() async {
    chatActor(client);
    await client.from('coach_quick_replies').delete().eq('coach_id', coachId);
  });
}
