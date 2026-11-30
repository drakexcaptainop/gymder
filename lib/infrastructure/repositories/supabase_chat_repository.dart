import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/chat_message.dart';
import '../../domain/models/conversation.dart';
import '../../domain/repositories/chat_repository.dart';
import '../../domain/services/media_storage.dart';
import '../supabase_chat_support.dart';

class SupabaseChatRepository implements ChatRepository {
  final SupabaseClient client;
  final MediaStorage mediaStorage;
  final DateTime Function() clock;
  SupabaseChatRepository(
    this.client,
    this.mediaStorage, {
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  Conversation _conversation(Map<String, dynamic> r) => Conversation(
    id: r['id'],
    studentId: r['student_id'],
    coachId: r['coach_id'],
    origin: r['origin'] == 'direct_message'
        ? ConversationOrigin.directMessage
        : ConversationOrigin.match,
    inquiredPlanId: r['inquired_plan_id'],
    inquiredPlanTitle: r['inquired_plan_title'],
    createdAt: chatDate(r['created_at']),
  );
  Future<ChatMessage> _message(Map<String, dynamic> r) async {
    final image = r['image_url'] as String?;
    String? resolved;
    if (image != null) {
      try {
        resolved = await mediaStorage.resolveDisplayUrl(image);
      } catch (_) {
        // Un objeto ausente o inaccesible no debe ocultar el mensaje.
        resolved = null;
      }
    }
    return ChatMessage(
      id: r['id'],
      conversationId: r['conversation_id'],
      senderId: r['sender_id'],
      text: r['body'] ?? '',
      imageUrl: resolved,
      sentAt: chatDate(r['created_at']),
      readAt: chatOptionalDate(r['read_at']),
    );
  }

  Future<List<Map<String, dynamic>>> _pages(
    Future<List<Map<String, dynamic>>> Function(int, int) fetch,
  ) async {
    final rows = <Map<String, dynamic>>[];
    const size = 500;
    while (true) {
      final page = await fetch(rows.length, rows.length + size - 1);
      rows.addAll(page);
      if (page.length < size) return rows;
    }
  }

  @override
  Future<List<Conversation>> getConversations(String studentId) =>
      chatRequest(() async {
        chatActor(client, studentId);
        final rows = await _pages(
          (a, b) => client
              .from('conversations')
              .select()
              .eq('student_id', studentId)
              .order('created_at', ascending: false)
              .order('id', ascending: false)
              .range(a, b),
        );
        return rows.map(_conversation).toList();
      });
  @override
  Future<Conversation?> getConversation(
    String conversationId, {
    String? readerId,
  }) => chatRequest(() async {
    chatActor(client, readerId);
    final row = await client
        .from('conversations')
        .select()
        .eq('id', conversationId)
        .maybeSingle();
    return row == null ? null : _conversation(row);
  });
  @override
  Future<Conversation?> findConversationBetween({
    required String studentId,
    required String coachId,
  }) => chatRequest(() async {
    final actor = chatActor(client);
    if (actor != studentId) {
      final owner = await client
          .from('coaches')
          .select('id')
          .eq('id', coachId)
          .eq('profile_id', actor)
          .maybeSingle();
      if (owner == null)
        throw StateError('No tienes permiso para consultar esta conversación');
    }
    final row = await client
        .from('conversations')
        .select()
        .eq('student_id', studentId)
        .eq('coach_id', coachId)
        .maybeSingle();
    return row == null ? null : _conversation(row);
  });
  @override
  Future<Conversation> openDirectConversation({
    required String studentId,
    required String coachId,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  }) => chatRequest(() async {
    chatActor(client, studentId);
    final row = await client.rpc(
      'open_direct_conversation',
      params: {
        'p_coach_id': coachId,
        'p_inquired_plan_id': inquiredPlanId,
        'p_inquired_plan_title': inquiredPlanTitle,
      },
    );
    if (row == null) throw StateError('Conversación no visible');
    return _conversation(Map<String, dynamic>.from(row as Map));
  });
  @override
  Future<List<ConversationSummary>> getConversationSummaries(
    String profileId,
  ) => chatRequest(() async {
    chatActor(client, profileId);
    final coach = await client
        .from('coaches')
        .select('id')
        .eq('profile_id', profileId)
        .maybeSingle();
    final coachId = coach?['id'];
    final rows = await _pages((a, b) {
      final query = client.from('conversations').select();
      final filtered = coachId == null
          ? query.eq('student_id', profileId)
          : query.or('student_id.eq.$profileId,coach_id.eq.$coachId');
      return filtered
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .range(a, b);
    });
    final conversations = rows.map(_conversation).toList();
    // Dividir los filtros evita URLs demasiado largas; cada lote también se pagina.
    Future<List<Map<String, dynamic>>> batch(
      String table,
      String columns,
      String key,
      Set<String> ids,
    ) async {
      final values = ids.toList();
      final batches = <Future<List<Map<String, dynamic>>>>[];
      const chunkSize = 100;
      for (var i = 0; i < values.length; i += chunkSize) {
        final chunk = values.skip(i).take(chunkSize).toList();
        batches.add(
          _pages(
            (a, b) => client
                .from(table)
                .select(columns)
                .inFilter(key, chunk)
                .order(key, ascending: true)
                .range(a, b),
          ),
        );
      }
      return (await Future.wait(batches)).expand((batch) => batch).toList();
    }

    final coachRows = await batch(
      'coaches',
      'id,profile_id',
      'id',
      conversations
          .where((c) => c.studentId == profileId)
          .map((c) => c.coachId)
          .toSet(),
    );
    final coachProfiles = {
      for (final r in coachRows) r['id'] as String: r['profile_id'] as String,
    };
    final otherIds = <String>{};
    for (final c in conversations) {
      final other = c.studentId == profileId
          ? coachProfiles[c.coachId]
          : c.studentId;
      if (other != null) otherIds.add(other);
    }
    final planIds = conversations
        .map((c) => c.inquiredPlanId)
        .whereType<String>()
        .toSet();
    final lookups = await Future.wait([
      batch('profiles', 'id,full_name,avatar_path', 'id', otherIds),
      batch('plans', 'id,title', 'id', planIds),
    ]);
    final profiles = {for (final r in lookups[0]) r['id'] as String: r};
    final plans = {for (final r in lookups[1]) r['id'] as String: r};
    final summaries = await Future.wait(
      conversations.map((c) async {
        final other = c.studentId == profileId
            ? coachProfiles[c.coachId]
            : c.studentId;
        final profile = profiles[other];
        if (other == null || profile == null) return null;
        final results = await Future.wait<Object>([
          client
              .from('messages')
              .select()
              .eq('conversation_id', c.id)
              .order('created_at', ascending: false)
              .order('id', ascending: false)
              .limit(1),
          client
              .from('messages')
              .count(CountOption.exact)
              .eq('conversation_id', c.id)
              .neq('sender_id', profileId)
              .isFilter('read_at', null),
        ]);
        final last = results[0] as List<Map<String, dynamic>>;
        final message = last.isEmpty ? null : await _message(last.first);
        return ConversationSummary(
          conversationId: c.id,
          otherProfileId: other,
          otherDisplayName: profile['full_name'] ?? 'Usuario',
          otherAvatarPath: profile['avatar_path'],
          inquiredPlanId: c.inquiredPlanId,
          inquiredPlanTitle:
              c.inquiredPlanTitle ??
              plans[c.inquiredPlanId]?['title'] as String?,
          lastMessage: message,
          unreadCount: results[1] as int,
          updatedAt: message?.sentAt ?? c.createdAt,
        );
      }),
    );
    final result = summaries.whereType<ConversationSummary>().toList();
    result.sort((a, b) {
      final cmp = b.updatedAt.compareTo(a.updatedAt);
      return cmp != 0 ? cmp : b.conversationId.compareTo(a.conversationId);
    });
    return result;
  });
  @override
  Future<List<ChatMessage>> getMessages(
    String conversationId, {
    String? readerId,
  }) => chatRequest(() async {
    chatActor(client, readerId);
    if (await getConversation(conversationId, readerId: readerId) == null)
      throw StateError('Conversación no visible');
    final rows = await _pages(
      (a, b) => client
          .from('messages')
          .select()
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: true)
          .order('id', ascending: true)
          .range(a, b),
    );
    return Future.wait(rows.map(_message));
  });
  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String senderId,
    String text = '',
    String? imageUrl,
  }) => chatRequest(() async {
    chatActor(client, senderId);
    final body = text.trim();
    final image = imageUrl?.trim();
    if ((body.isEmpty && (image == null || image.isEmpty)) ||
        body.length > 2000)
      throw ArgumentError('Mensaje inválido');
    if (image != null &&
        image.isNotEmpty &&
        (!image.startsWith('storage://chat-media/$senderId/') ||
            image.length == 'storage://chat-media/$senderId/'.length))
      throw ArgumentError('Ruta de imagen inválida');
    final row = await client
        .from('messages')
        .insert({
          'conversation_id': conversationId,
          'sender_id': senderId,
          'body': body,
          'image_url': image == null || image.isEmpty ? null : image,
        })
        .select()
        .maybeSingle();
    if (row == null) throw StateError('Recurso no visible');
    return _message(row);
  });
  @override
  Future<int> markMessagesAsRead({
    required String conversationId,
    required String readerId,
  }) => chatRequest(() async {
    chatActor(client, readerId);
    if (await getConversation(conversationId, readerId: readerId) == null)
      throw StateError('Conversación no visible');
    final rows = await client
        .from('messages')
        .update({'read_at': clock().toUtc().toIso8601String()})
        .eq('conversation_id', conversationId)
        .neq('sender_id', readerId)
        .isFilter('read_at', null)
        .select('id');
    return rows.length;
  });
  @override
  Stream<List<ChatMessage>> watchMessages(
    String conversationId, {
    String? readerId,
  }) => Stream.multi((out) {
    RealtimeChannel? channel;
    var closed = false;
    var subscribed = false;
    Future<void> pending = Future.value();
    void refresh() {
      pending = pending.then((_) async {
        if (closed) return;
        try {
          final rows = await getMessages(conversationId, readerId: readerId);
          if (!closed) out.add(rows);
        } catch (e, s) {
          if (!closed) out.addError(e, s);
        }
      });
    }

    try {
      chatActor(client, readerId);
      channel = client
          .channel('chat-messages-$conversationId-${identityHashCode(out)}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'messages',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'conversation_id',
              value: conversationId,
            ),
            callback: (_) => refresh(),
          )
          .subscribe((status, error) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              if (subscribed) refresh();
              subscribed = true;
            }
          });
      refresh();
    } catch (e, s) {
      out.addError(e, s);
    }
    out.onCancel = () async {
      closed = true;
      if (channel != null) await client.removeChannel(channel);
    };
  });
  @override
  Future<void> deleteConversationsForCoach(String coachId) =>
      chatRequest(() async {
        chatActor(client);
        await client.rpc(
          'delete_coach_conversations',
          params: {'p_coach_id': coachId},
        );
      });
  @override
  Stream<String> get onConversationsChanged => Stream.multi((out) {
    RealtimeChannel? channel;
    var closed = false;
    var subscribed = false;

    try {
      chatActor(client);
      channel = client
          .channel('chat-conversations-${identityHashCode(out)}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'conversations',
            callback: (payload) {
              final id = payload.newRecord['id'] ?? payload.oldRecord['id'];
              if (!closed && id is String) out.add(id);
            },
          )
          .subscribe((status, error) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              if (subscribed && !closed) out.add('');
              subscribed = true;
            }
          });
    } catch (e, s) {
      out.addError(e, s);
    }
    out.onCancel = () async {
      closed = true;
      if (channel != null) await client.removeChannel(channel);
    };
  });
}
