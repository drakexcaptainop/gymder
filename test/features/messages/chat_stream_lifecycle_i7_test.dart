import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/chat/chat_use_cases.dart';
import 'package:gymder/application/coach/coach_use_cases.dart';
import 'package:gymder/application/moderation/moderation_use_cases.dart';
import 'package:gymder/application/quick_replies/quick_reply_use_cases.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/domain/auth/app_user.dart';
import 'package:gymder/domain/models/chat_message.dart';
import 'package:gymder/domain/models/conversation.dart';
import 'package:gymder/domain/models/quick_reply_template.dart';
import 'package:gymder/domain/repositories/chat_repository.dart';
import 'package:gymder/domain/repositories/quick_reply_repository.dart';
import 'package:gymder/features/messages/controllers/chat_controller.dart';

import '../../support/fixtures.dart';

class _CustomStreamChatRepo implements ChatRepository {
  final Future<Conversation?> Function(String) onGetConversation;
  final Stream<List<ChatMessage>> Function(String) onWatch;
  int watchCalls = 0;

  _CustomStreamChatRepo({
    required this.onGetConversation,
    required this.onWatch,
  });

  @override
  Future<Conversation?> getConversation(String id, {String? readerId}) =>
      onGetConversation(id);

  @override
  Future<List<ConversationSummary>> getConversationSummaries(String profileId) async => [
    ConversationSummary(
      conversationId: convJorgeCarlos,
      otherProfileId: carlosProfile,
      otherDisplayName: 'Carlos Mendoza',
      unreadCount: 0,
      updatedAt: DateTime.utc(2026, 11, 28),
    ),
  ];

  @override
  Stream<List<ChatMessage>> watchMessages(String id, {String? readerId}) {
    watchCalls++;
    return onWatch(id);
  }

  @override
  Future<Conversation?> findConversationBetween({required String studentId, required String coachId}) async => null;
  @override
  Future<Conversation> openDirectConversation({required String studentId, required String coachId, String? inquiredPlanId, String? inquiredPlanTitle}) => throw UnimplementedError();
  @override
  Future<List<Conversation>> getConversations(String studentId) async => const [];
  @override
  Future<List<ChatMessage>> getMessages(String conversationId, {String? readerId}) async => const [];
  @override
  Future<int> markMessagesAsRead({required String conversationId, required String readerId}) async => 0;
  @override
  Future<ChatMessage> sendMessage({required String conversationId, required String senderId, String text = '', String? imageUrl}) => throw UnimplementedError();
  @override
  Future<void> deleteConversationsForCoach(String coachId) async {}

  @override
  Stream<String> get onConversationsChanged => const Stream<String>.empty();
}

class _FailingQuickReplyRepo implements QuickReplyRepository {
  @override
  Future<List<QuickReplyTemplate>> getTemplates(String coachId) async =>
      throw StateError('Fallo plantillas');
  @override
  Future<QuickReplyTemplate> createTemplate({required String coachId, required String title, required String body}) => throw UnimplementedError();
  @override
  Future<QuickReplyTemplate> updateTemplate({required String coachId, required String templateId, required String title, required String body}) => throw UnimplementedError();
  @override
  Future<void> deleteTemplate({required String coachId, required String templateId}) => throw UnimplementedError();
  @override
  Future<void> deleteAllTemplates(String coachId) async {}
}

void main() {
  final sampleConv = Conversation(
    id: convJorgeCarlos,
    studentId: jorge,
    coachId: carlosCoach,
    createdAt: DateTime.utc(2026, 11, 28),
  );

  group('I7: ciclo de vida del stream de chat, estados y aislamiento de plantillas', () {
    test('el compositor inicia deshabilitado y un stream que cierra sin emitir termina en error recuperable', () async {
      final f = Fixture();
      final prefs = InMemoryAppPreferences();
      final repo = _CustomStreamChatRepo(
        onGetConversation: (_) async => sampleConv,
        onWatch: (_) => const Stream<List<ChatMessage>>.empty(),
      );

      final ctrl = ChatController(
        conversationId: convJorgeCarlos,
        role: UserRole.student,
        currentProfileId: jorge,
        getConversation: GetConversation(repo),
        getSummaries: GetConversationSummaries(repo),
        getCoachDetail: GetCoachDetail(f.coaches),
        watchMessages: WatchChatMessages(repo),
        sendChatMessage: SendChatMessage(repo),
        sendChatImageMessage: SendChatImageMessage(repo, f.mediaStorage),
        markMessagesRead: MarkChatMessagesRead(repo),
        reportContent: ReportContent(f.moderation),
        blockUser: BlockUser(f.moderation),
        getBlockedUsers: GetBlockedUsers(f.moderation),
        preferences: prefs,
      );

      expect(ctrl.canSend, isFalse);
      await ctrl.init();
      expect(ctrl.isLoading, isFalse);
      expect(ctrl.errorMessage, isNotNull);
      expect(ctrl.canSend, isFalse);
      ctrl.dispose();
    });

    test('un evento válido tras un error limpia errorMessage y habilita envío', () async {
      final f = Fixture();
      final prefs = InMemoryAppPreferences();
      final streamCtrl = StreamController<List<ChatMessage>>();
      addTearDown(streamCtrl.close);
      final repo = _CustomStreamChatRepo(
        onGetConversation: (_) async => sampleConv,
        onWatch: (_) => streamCtrl.stream,
      );

      final ctrl = ChatController(
        conversationId: convJorgeCarlos,
        role: UserRole.student,
        currentProfileId: jorge,
        getConversation: GetConversation(repo),
        getSummaries: GetConversationSummaries(repo),
        getCoachDetail: GetCoachDetail(f.coaches),
        watchMessages: WatchChatMessages(repo),
        sendChatMessage: SendChatMessage(repo),
        sendChatImageMessage: SendChatImageMessage(repo, f.mediaStorage),
        markMessagesRead: MarkChatMessagesRead(repo),
        reportContent: ReportContent(f.moderation),
        blockUser: BlockUser(f.moderation),
        getBlockedUsers: GetBlockedUsers(f.moderation),
        preferences: prefs,
      );

      final initFuture = ctrl.init();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      streamCtrl.addError(Exception('corte temporal'));
      await initFuture;
      expect(ctrl.errorMessage, isNotNull);
      expect(ctrl.canSend, isFalse);

      // Llega un dato válido: se limpia el error y se habilita el compositor
      streamCtrl.add(const []);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ctrl.errorMessage, isNull);
      expect(ctrl.canSend, isTrue);
      ctrl.dispose();
    });

    test('salir (dispose) durante getConversation evita crear suscripciones tardías', () async {
      final f = Fixture();
      final prefs = InMemoryAppPreferences();
      final pendingConv = Completer<Conversation?>();
      final repo = _CustomStreamChatRepo(
        onGetConversation: (_) => pendingConv.future,
        onWatch: (_) => Stream.value(const []),
      );

      final ctrl = ChatController(
        conversationId: convJorgeCarlos,
        role: UserRole.student,
        currentProfileId: jorge,
        getConversation: GetConversation(repo),
        getSummaries: GetConversationSummaries(repo),
        getCoachDetail: GetCoachDetail(f.coaches),
        watchMessages: WatchChatMessages(repo),
        sendChatMessage: SendChatMessage(repo),
        sendChatImageMessage: SendChatImageMessage(repo, f.mediaStorage),
        markMessagesRead: MarkChatMessagesRead(repo),
        reportContent: ReportContent(f.moderation),
        blockUser: BlockUser(f.moderation),
        getBlockedUsers: GetBlockedUsers(f.moderation),
        preferences: prefs,
      );

      final initFuture = ctrl.init();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      ctrl.dispose();
      pendingConv.complete(sampleConv);
      await initFuture;

      expect(repo.watchCalls, 0);
    });

    test('timeout de conexión y fallo de plantillas se manejan de forma aislada', () async {
      final f = Fixture();
      final prefs = InMemoryAppPreferences();

      // 1) Timeout de conexión
      final neverEmits = StreamController<List<ChatMessage>>();
      addTearDown(neverEmits.close);
      final slowRepo = _CustomStreamChatRepo(
        onGetConversation: (_) async => sampleConv,
        onWatch: (_) => neverEmits.stream,
      );
      final timeoutCtrl = ChatController(
        conversationId: convJorgeCarlos,
        role: UserRole.student,
        currentProfileId: jorge,
        getConversation: GetConversation(slowRepo),
        getSummaries: GetConversationSummaries(slowRepo),
        getCoachDetail: GetCoachDetail(f.coaches),
        watchMessages: WatchChatMessages(slowRepo),
        sendChatMessage: SendChatMessage(slowRepo),
        sendChatImageMessage: SendChatImageMessage(slowRepo, f.mediaStorage),
        markMessagesRead: MarkChatMessagesRead(slowRepo),
        reportContent: ReportContent(f.moderation),
        blockUser: BlockUser(f.moderation),
        getBlockedUsers: GetBlockedUsers(f.moderation),
        preferences: prefs,
        initialLoadTimeout: const Duration(milliseconds: 40),
      );
      await timeoutCtrl.init();
      expect(timeoutCtrl.isLoading, isFalse);
      expect(timeoutCtrl.errorMessage, isNotNull);
      expect(timeoutCtrl.canSend, isFalse);
      timeoutCtrl.dispose();

      // 2) Fallo en plantillas no impide abrir historial del coach
      final coachCtrl = ChatController(
        conversationId: convJorgeCarlos,
        role: UserRole.coach,
        currentProfileId: carlosProfile,
        coachId: carlosCoach,
        getConversation: GetConversation(f.chat),
        getSummaries: GetConversationSummaries(f.chat),
        getCoachDetail: GetCoachDetail(f.coaches),
        watchMessages: WatchChatMessages(f.chat),
        sendChatMessage: SendChatMessage(f.chat),
        sendChatImageMessage: SendChatImageMessage(f.chat, f.mediaStorage),
        markMessagesRead: MarkChatMessagesRead(f.chat),
        getQuickReplies: GetQuickReplyTemplates(_FailingQuickReplyRepo()),
        reportContent: ReportContent(f.moderation),
        blockUser: BlockUser(f.moderation),
        getBlockedUsers: GetBlockedUsers(f.moderation),
        preferences: prefs,
      );
      await coachCtrl.init();
      expect(coachCtrl.errorMessage, isNull);
      expect(coachCtrl.messages, hasLength(3));
      expect(coachCtrl.canSend, isTrue);
      expect(coachCtrl.quickRepliesError, isNotNull);
      coachCtrl.dispose();
    });
  });
}
