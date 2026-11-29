import 'dart:async';

import '../../domain/models/chat_message.dart';
import '../../domain/models/coach.dart';
import '../../domain/models/conversation.dart';
import '../../domain/repositories/chat_repository.dart';
import '../../domain/services/moderation_service.dart';
import '../datasources/mock/mock_catalog_data.dart';
import '../datasources/mock/mock_coaches_data.dart';
import 'mock_coach_repository.dart';
import 'mock_student_profile_repository.dart';

class MockChatRepository implements ChatRepository {
  final List<Conversation> _conversations = List.of(kMockConversations);
  final List<ChatMessage> _messages = List.of(kMockMessages);
  MockCoachRepository? _coaches;
  MockStudentProfileRepository? _studentProfiles;
  ModerationService? _moderation;

  // Emite el id de la conversación que cambió.
  final StreamController<String> _changes =
      StreamController<String>.broadcast();

  @override
  Stream<String> get onConversationsChanged => _changes.stream;

  /// Conecta repositorios vivos para resolver coaches recién provisionados,
  /// reflejar nombres/avatares actualizados y validar bloqueos bilaterales.
  void attachRepositories({
    MockCoachRepository? coaches,
    MockStudentProfileRepository? studentProfiles,
    ModerationService? moderation,
  }) {
    _coaches = coaches;
    _studentProfiles = studentProfiles;
    _moderation = moderation;
  }

  Coach? _findCoach(String coachId) {
    final live = _coaches?.findRawById(coachId);
    if (live != null) return live;
    for (final c in kMockCoaches) {
      if (c.id == coachId) return c;
    }
    return null;
  }

  /// Lo usa MockContactRequestRepository cuando el coach "acepta" (como el trigger
  /// contact_requests_open_conversation de la migración). Reutiliza si ya existe.
  Conversation openConversation(
    String studentId,
    String coachId, {
    ConversationOrigin origin = ConversationOrigin.match,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  }) {
    for (var i = 0; i < _conversations.length; i++) {
      final c = _conversations[i];
      if (c.studentId == studentId && c.coachId == coachId) {
        final nextOrigin = origin == ConversationOrigin.match
            ? ConversationOrigin.match
            : c.origin;
        final needsPlan =
            (inquiredPlanId != null && c.inquiredPlanId == null) ||
            (inquiredPlanTitle != null && c.inquiredPlanTitle == null);
        if (needsPlan || nextOrigin != c.origin) {
          final updated = c.copyWith(
            origin: nextOrigin,
            inquiredPlanId: inquiredPlanId,
            inquiredPlanTitle: inquiredPlanTitle,
          );
          _conversations[i] = updated;
          _changes.add(updated.id);
          return updated;
        }
        return c;
      }
    }
    final conversation = Conversation(
      id: 'conv_${DateTime.now().microsecondsSinceEpoch}',
      studentId: studentId,
      coachId: coachId,
      origin: origin,
      inquiredPlanId: inquiredPlanId,
      inquiredPlanTitle: inquiredPlanTitle,
      createdAt: DateTime.now().toUtc(),
    );
    _conversations.add(conversation);
    _changes.add(conversation.id);
    return conversation;
  }

  @override
  Future<Conversation> openDirectConversation({
    required String studentId,
    required String coachId,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  }) async {
    await Future.delayed(const Duration(milliseconds: 30));
    final coach = _findCoach(coachId);
    if (coach == null || !coach.isAvailable || coach.isPaused) {
      throw StateError('El coach no existe o no está disponible');
    }
    if (studentId == coach.profileId) {
      throw ArgumentError('No puedes abrir una conversación contigo mismo');
    }
    if (_moderation != null) {
      final blocked = await _moderation!.isBlockedBetween(
        userA: studentId,
        userB: coach.profileId,
      );
      if (blocked) {
        throw StateError(
          'No es posible iniciar conversación porque existe un bloqueo activo',
        );
      }
    }
    final existing = await findConversationBetween(
      studentId: studentId,
      coachId: coachId,
    );
    if (existing != null) {
      return openConversation(
        studentId,
        coachId,
        origin: existing.origin,
        inquiredPlanId: inquiredPlanId,
        inquiredPlanTitle: inquiredPlanTitle,
      );
    }
    if (!coach.openMessages) {
      throw StateError(
        'Este coach solo acepta mensajes tras aceptar un match',
      );
    }
    final created = openConversation(
      studentId,
      coachId,
      origin: ConversationOrigin.directMessage,
      inquiredPlanId: inquiredPlanId,
      inquiredPlanTitle: inquiredPlanTitle,
    );
    _changes.add(created.id);
    return created;
  }

  @override
  Future<List<Conversation>> getConversations(String studentId) async {
    await Future.delayed(const Duration(milliseconds: 50));
    return _conversations.where((c) => c.studentId == studentId).toList();
  }

  @override
  Future<Conversation?> getConversation(
    String conversationId, {
    String? readerId,
  }) async {
    await Future.delayed(const Duration(milliseconds: 30));
    for (final c in _conversations) {
      if (c.id == conversationId) {
        if (readerId != null && !_isParticipant(conversationId, readerId)) {
          throw StateError('No tienes permiso para acceder a esta conversación');
        }
        return c;
      }
    }
    return null;
  }

  @override
  Future<Conversation?> findConversationBetween({
    required String studentId,
    required String coachId,
  }) async {
    await Future.delayed(const Duration(milliseconds: 30));
    for (final c in _conversations) {
      if (c.studentId == studentId && c.coachId == coachId) return c;
    }
    return null;
  }

  @override
  Future<List<ConversationSummary>> getConversationSummaries(
    String profileId,
  ) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final summaries = <ConversationSummary>[];
    for (final conversation in _conversations) {
      final coach = _findCoach(conversation.coachId);
      if (coach == null) continue;
      final isStudent = conversation.studentId == profileId;
      final isCoach = coach.profileId == profileId;
      if (!isStudent && !isCoach) continue;

      final otherProfileId = isStudent
          ? coach.profileId
          : conversation.studentId;
      final studentProfile = isStudent
          ? null
          : await _studentProfiles?.getStudentProfile(conversation.studentId);
      final otherDisplayName = isStudent
          ? coach.name
          : (studentProfile?.name ??
                kMockProfileNames[otherProfileId] ??
                'Usuario');
      final otherAvatarPath = isStudent
          ? (coach.coverPhoto ?? kMockProfileAvatars[otherProfileId])
          : (studentProfile?.photoUrl ?? kMockProfileAvatars[otherProfileId]);
      final messages = _forConversation(conversation.id);
      final lastMessage = messages.isEmpty ? null : messages.last;
      summaries.add(
        ConversationSummary(
          conversationId: conversation.id,
          otherProfileId: otherProfileId,
          otherDisplayName: otherDisplayName,
          otherAvatarPath: otherAvatarPath,
          inquiredPlanId: conversation.inquiredPlanId,
          inquiredPlanTitle: conversation.inquiredPlanTitle,
          lastMessage: lastMessage,
          unreadCount: messages
              .where((m) => m.senderId != profileId && m.readAt == null)
              .length,
          updatedAt: lastMessage?.sentAt ?? conversation.createdAt,
        ),
      );
    }
    summaries.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return summaries;
  }

  @override
  Future<List<ChatMessage>> getMessages(
    String conversationId, {
    String? readerId,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));
    if (readerId != null && !_isParticipant(conversationId, readerId)) {
      throw StateError('No tienes permiso para leer esta conversación');
    }
    return _forConversation(conversationId);
  }

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String senderId,
    String text = '',
    String? imageUrl,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));

    final body = text.trim();
    final trimmedImage = imageUrl?.trim();
    final hasImage = trimmedImage != null && trimmedImage.isNotEmpty;
    if (body.isEmpty && !hasImage) {
      throw ArgumentError('El mensaje debe incluir texto o una imagen');
    }
    if (body.length > 2000) {
      throw ArgumentError('El mensaje no puede superar 2000 caracteres');
    }
    if (!_isParticipant(conversationId, senderId)) {
      throw StateError('El remitente no pertenece a esta conversación');
    }
    final otherProfileId = _otherParticipantProfileId(conversationId, senderId);
    if (otherProfileId != null && _moderation != null) {
      final blocked = await _moderation!.isBlockedBetween(
        userA: senderId,
        userB: otherProfileId,
      );
      if (blocked) {
        throw StateError(
          'No puedes enviar mensajes en esta conversación por un bloqueo activo',
        );
      }
    }

    final message = ChatMessage(
      id: 'msg_${DateTime.now().microsecondsSinceEpoch}',
      conversationId: conversationId,
      senderId: senderId,
      text: body,
      imageUrl: hasImage ? trimmedImage : null,
      sentAt: DateTime.now().toUtc(),
    );
    _messages.add(message);
    _changes.add(conversationId);
    return message;
  }

  @override
  Future<int> markMessagesAsRead({
    required String conversationId,
    required String readerId,
  }) async {
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_isParticipant(conversationId, readerId)) {
      throw StateError('El lector no pertenece a esta conversación');
    }

    final readAt = DateTime.now().toUtc();
    var count = 0;
    for (var i = 0; i < _messages.length; i++) {
      final message = _messages[i];
      if (message.conversationId == conversationId &&
          message.senderId != readerId &&
          message.readAt == null) {
        _messages[i] = message.copyWith(readAt: readAt);
        count++;
      }
    }
    if (count > 0) _changes.add(conversationId);
    return count;
  }

  @override
  Stream<List<ChatMessage>> watchMessages(
    String conversationId, {
    String? readerId,
  }) {
    if (readerId != null && !_isParticipant(conversationId, readerId)) {
      return Stream<List<ChatMessage>>.error(
        StateError('No tienes permiso para leer esta conversación'),
      );
    }
    return Stream.multi((controller) {
      if (readerId != null && !_isParticipant(conversationId, readerId)) {
        controller.addError(
          StateError('No tienes permiso para leer esta conversación'),
        );
        controller.close();
        return;
      }
      controller.add(_forConversation(conversationId));
      final subscription = _changes.stream
          .where((changedId) => changedId == conversationId)
          .listen((_) {
            if (readerId != null && !_isParticipant(conversationId, readerId)) {
              controller.addError(
                StateError('No tienes permiso para leer esta conversación'),
              );
              controller.close();
              return;
            }
            controller.add(_forConversation(conversationId));
          });
      controller.onCancel = subscription.cancel;
    });
  }

  List<ChatMessage> _forConversation(String conversationId) {
    final list = _messages
        .where((m) => m.conversationId == conversationId)
        .toList();
    list.sort((a, b) => a.sentAt.compareTo(b.sentAt));
    return list;
  }

  // Remitente válido: el estudiante o el perfil del coach de la conversación
  // (regla del trigger messages_sender_in_conversation).
  bool _isParticipant(String conversationId, String senderId) {
    for (final c in _conversations) {
      if (c.id != conversationId) continue;
      if (c.studentId == senderId) return true;
      final coach = _findCoach(c.coachId);
      if (coach != null && coach.profileId == senderId) return true;
    }
    return false;
  }

  String? _otherParticipantProfileId(String conversationId, String profileId) {
    for (final c in _conversations) {
      if (c.id != conversationId) continue;
      final coach = _findCoach(c.coachId);
      if (c.studentId == profileId) return coach?.profileId;
      if (coach != null && coach.profileId == profileId) return c.studentId;
    }
    return null;
  }

  /// Verifica si existe un mensaje con el identificador dado (para moderación).
  bool hasMessage(String messageId) => _messages.any((m) => m.id == messageId);

  /// Verifica si existe una conversación con el identificador dado.
  bool hasConversation(String conversationId) =>
      _conversations.any((c) => c.id == conversationId);

  @override
  Future<void> deleteConversationsForCoach(String coachId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final removedIds = _conversations
        .where((c) => c.coachId == coachId)
        .map((c) => c.id)
        .toList();
    if (removedIds.isEmpty) return;
    _conversations.removeWhere((c) => c.coachId == coachId);
    _messages.removeWhere((m) => removedIds.contains(m.conversationId));
    for (final id in removedIds) {
      _changes.add(id);
    }
  }
}
