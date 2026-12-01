import 'dart:convert';

import '../../domain/models/chat_message.dart';
import '../../domain/models/conversation.dart';
import '../../domain/repositories/chat_repository.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';
import 'realtime_transport.dart';

class AwsChatRepository implements ChatRepository {
  AwsChatRepository(
    this._api, {
    RealtimeTransport realtime = const PollingRealtimeTransport(),
    this.chatPollInterval = const Duration(seconds: 3),
    this.listPollInterval = const Duration(seconds: 15),
  }) : _realtime = realtime;

  final AwsApiClient _api;
  final RealtimeTransport _realtime;
  final Duration chatPollInterval;
  final Duration listPollInterval;

  @override
  Future<List<Conversation>> getConversations(String studentId) async {
    await requireAwsActor(_api, studentId);
    return awsList(
      await _api.call('chat', 'getConversations', {'studentId': studentId}),
      decodeConversation,
    );
  }

  @override
  Future<Conversation?> getConversation(
    String conversationId, {
    String? readerId,
  }) async {
    await requireAwsActor(_api, readerId);
    return awsNullable(
      await _api.call('chat', 'getConversation', {
        'conversationId': conversationId,
        'readerId': readerId,
      }),
      decodeConversation,
    );
  }

  @override
  Future<Conversation?> findConversationBetween({
    required String studentId,
    required String coachId,
  }) async {
    await requireAwsActor(_api);
    return awsNullable(
      await _api.call('chat', 'findConversationBetween', {
        'studentId': studentId,
        'coachId': coachId,
      }),
      decodeConversation,
    );
  }

  @override
  Future<Conversation> openDirectConversation({
    required String studentId,
    required String coachId,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  }) async {
    await requireAwsActor(_api, studentId);
    return decodeConversation(
      await _api.call('chat', 'openDirectConversation', {
        'studentId': studentId,
        'coachId': coachId,
        'inquiredPlanId': inquiredPlanId,
        'inquiredPlanTitle': inquiredPlanTitle,
      }),
    );
  }

  @override
  Future<List<ConversationSummary>> getConversationSummaries(
    String profileId,
  ) async {
    await requireAwsActor(_api, profileId);
    return awsList(
      await _api.call('chat', 'getConversationSummaries', {
        'profileId': profileId,
      }),
      decodeConversationSummary,
    );
  }

  @override
  Future<List<ChatMessage>> getMessages(
    String conversationId, {
    String? readerId,
  }) => _messageSnapshot('getMessages', conversationId, readerId);

  Future<List<ChatMessage>> _messageSnapshot(
    String method,
    String conversationId,
    String? readerId,
  ) async {
    await requireAwsActor(_api, readerId);
    return awsList(
      await _api.call('chat', method, {
        'conversationId': conversationId,
        'readerId': readerId,
      }),
      decodeChatMessage,
    );
  }

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String senderId,
    String text = '',
    String? imageUrl,
  }) async {
    await requireAwsActor(_api, senderId);
    final body = text.trim();
    final image = awsOptionalText(imageUrl);
    if ((body.isEmpty && image == null) || body.length > 2000) {
      throw ArgumentError('Mensaje inválido');
    }
    if (image != null) validateAwsMediaReference(image, 'chat-media', senderId);
    return decodeChatMessage(
      await _api.call('chat', 'sendMessage', {
        'conversationId': conversationId,
        'senderId': senderId,
        'text': body,
        'imageUrl': image,
      }),
    );
  }

  @override
  Future<int> markMessagesAsRead({
    required String conversationId,
    required String readerId,
  }) async {
    await requireAwsActor(_api, readerId);
    return awsInt(
      await _api.call('chat', 'markMessagesAsRead', {
        'conversationId': conversationId,
        'readerId': readerId,
      }),
    );
  }

  @override
  Future<void> deleteConversationsForCoach(String coachId) async {
    await requireAwsActor(_api);
    await _api.call('chat', 'deleteConversationsForCoach', {
      'coachId': coachId,
    });
  }

  @override
  Stream<List<ChatMessage>> watchMessages(
    String conversationId, {
    String? readerId,
  }) => Stream.multi((out) {
    List<ChatMessage>? previous;
    DateTime? previousAt;
    final subscription = _realtime
        .watch(
          () => _messageSnapshot('watchMessages', conversationId, readerId),
          interval: chatPollInterval,
        )
        .listen(
          (messages) {
            final now = DateTime.now();
            final before = previous;
            final refreshImageUrls =
                previousAt == null ||
                now.difference(previousAt!) >= const Duration(seconds: 40);
            if (before != null &&
                _sameMessages(before, messages, refreshImageUrls)) {
              return;
            }
            previous = messages;
            previousAt = now;
            out.add(messages);
          },
          onError: (Object error, StackTrace stackTrace) {
            previous = null;
            out.addError(error, stackTrace);
          },
          onDone: out.close,
        );
    out.onPause = subscription.pause;
    out.onResume = subscription.resume;
    out.onCancel = subscription.cancel;
  });

  bool _sameMessages(
    List<ChatMessage> before,
    List<ChatMessage> after,
    bool refreshImageUrls,
  ) {
    if (before.length != after.length) return false;
    for (var i = 0; i < before.length; i++) {
      final a = before[i];
      final b = after[i];
      if ((a.id, a.senderId, a.text, a.sentAt, a.readAt) !=
          (b.id, b.senderId, b.text, b.sentAt, b.readAt)) {
        return false;
      }
      if (a.imageUrl != b.imageUrl &&
          (refreshImageUrls ||
              _imageObject(a.imageUrl) != _imageObject(b.imageUrl))) {
        return false;
      }
    }
    return true;
  }

  @override
  Stream<String> get onConversationsChanged async* {
    final actor = await _api.currentUserId;
    if (actor == null) return;
    Map<String, String>? previous;
    final snapshots = _realtime
        .watch(() async {
          if (await _api.currentUserId != actor) return null;
          final data = await _api.call('chat', 'getConversationSummaries', {
            'profileId': actor,
          });
          return Map.fromEntries(
            awsList(data, awsObject).map(
              (row) => MapEntry(
                awsString(row['conversationId']),
                _summarySnapshot(row),
              ),
            ),
          );
        }, interval: listPollInterval)
        .handleError((Object _) {});
    await for (final next in snapshots) {
      if (next == null) return;
      final before = previous;
      previous = next;
      if (before == null) continue;
      for (final id in {...before.keys, ...next.keys}) {
        if (before[id] != next[id]) yield id;
      }
    }
  }

  String _summarySnapshot(AwsJson row) {
    final message = row['lastMessage'];
    if (message is! AwsJson) return jsonEncode(row);
    return jsonEncode({
      ...row,
      'lastMessage': {
        ...message,
        'imageUrl': _imageObject(message['imageUrl'] as String?),
      },
    });
  }

  String? _imageObject(String? url) {
    final uri = url == null ? null : Uri.tryParse(url);
    if (uri == null || !uri.queryParameters.containsKey('X-Amz-Signature')) {
      return url;
    }
    return uri.replace(query: '').toString();
  }
}
