import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/chat/chat_use_cases.dart';
import 'package:gymder/domain/models/chat_message.dart';
import 'package:gymder/application/coach/coach_use_cases.dart';
import 'package:gymder/application/moderation/moderation_use_cases.dart';
import 'package:gymder/application/quick_replies/quick_reply_use_cases.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/domain/auth/app_user.dart';
import 'package:gymder/features/messages/controllers/chat_controller.dart';
import 'package:gymder/features/messages/controllers/messages_list_controller.dart';
import 'package:gymder/features/messages/utils/media_picker_helper.dart';

import '../../support/fixtures.dart';

class _FailingGetMessages implements GetChatMessages {
  @override
  Future<List<ChatMessage>> call(String conversationId, {String? readerId}) =>
      throw Exception('sin red');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Fixture f;
  late InMemoryAppPreferences prefs;

  setUp(() {
    f = Fixture();
    prefs = InMemoryAppPreferences();
  });

  ChatController buildChat({
    required String conversationId,
    required UserRole role,
    required String profileId,
    String? coachId,
    String? planTitle,
    GetChatMessages? getMessages,
  }) => ChatController(
    conversationId: conversationId,
    role: role,
    currentProfileId: profileId,
    coachId: coachId,
    inquiredPlanTitle: planTitle,
    getConversation: GetConversation(f.chat),
    getSummaries: GetConversationSummaries(f.chat),
    getCoachDetail: GetCoachDetail(f.coaches),
    watchMessages: WatchChatMessages(f.chat),
    getMessages: getMessages,
    sendChatMessage: SendChatMessage(f.chat),
    sendChatImageMessage: SendChatImageMessage(f.chat, f.mediaStorage),
    markMessagesRead: MarkChatMessagesRead(f.chat),
    getQuickReplies: role == UserRole.coach
        ? GetQuickReplyTemplates(f.quickReplies)
        : null,
    createQuickReply: role == UserRole.coach
        ? CreateQuickReplyTemplate(f.quickReplies)
        : null,
    updateQuickReply: role == UserRole.coach
        ? UpdateQuickReplyTemplate(f.quickReplies)
        : null,
    deleteQuickReply: role == UserRole.coach
        ? DeleteQuickReplyTemplate(f.quickReplies)
        : null,
    reportContent: ReportContent(f.moderation),
    blockUser: BlockUser(f.moderation),
    getBlockedUsers: GetBlockedUsers(f.moderation),
    preferences: prefs,
  );

  group('MessagesListController', () {
    test('carga conversaciones y oculta usuarios bloqueados', () async {
      final ctrl = MessagesListController(
        getSummaries: GetConversationSummaries(f.chat),
        getBlockedUsers: GetBlockedUsers(f.moderation),
        profileId: carlosProfile,
      );
      await ctrl.load();
      expect(ctrl.summaries, hasLength(1));
      expect(ctrl.summaries.first.otherDisplayName, 'Jorge Barahona');

      await f.moderation.blockUser(
        blockerId: carlosProfile,
        blockedUserId: jorge,
      );
      await ctrl.load();
      expect(ctrl.summaries, isEmpty);
      ctrl.dispose();
    });
  });

  group('ChatController', () {
    test('muestra el aviso de seguridad solo una vez y lo persiste', () async {
      final ctrl1 = buildChat(
        conversationId: convJorgeCarlos,
        role: UserRole.student,
        profileId: jorge,
        coachId: carlosCoach,
      );
      await ctrl1.init();
      expect(ctrl1.showSafetyNotice, isTrue);

      await ctrl1.dismissSafetyNotice();
      expect(ctrl1.showSafetyNotice, isFalse);
      expect(await prefs.getBool(PrefKeys.chatSafetyNoticeSeen), isTrue);
      ctrl1.dispose();

      final ctrl2 = buildChat(
        conversationId: convJorgeCarlos,
        role: UserRole.student,
        profileId: jorge,
        coachId: carlosCoach,
      );
      await ctrl2.init();
      expect(ctrl2.showSafetyNotice, isFalse);
      ctrl2.dispose();
    });

    test('un fallo al renovar imágenes no inutiliza el chat', () async {
      final ctrl = buildChat(
        conversationId: convJorgeCarlos,
        role: UserRole.student,
        profileId: jorge,
        coachId: carlosCoach,
        getMessages: _FailingGetMessages(),
      );
      await ctrl.init();
      await ctrl.sendImage(
        const PickedMediaFile(fileName: 'foto.jpg', bytes: [1, 2, 3]),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final before = ctrl.messages.length;

      await ctrl.refreshMedia();

      expect(ctrl.messages, hasLength(before));
      expect(ctrl.canSend, isTrue);
      expect(ctrl.errorMessage, isNull);
      ctrl.dispose();
    });

    test('envía mensajes de texto e imagen y marca leídos en tiempo real', () async {
      final ctrl = buildChat(
        conversationId: convJorgeCarlos,
        role: UserRole.student,
        profileId: jorge,
        coachId: carlosCoach,
      );
      await ctrl.init();
      expect(ctrl.messages, hasLength(3));

      expect(await ctrl.sendText('¡Nos vemos a las 18:00!'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ctrl.messages.last.text, '¡Nos vemos a las 18:00!');

      expect(
        await ctrl.sendImage(
          const PickedMediaFile(fileName: 'foto.jpg', bytes: [1, 2, 3]),
        ),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ctrl.messages.last.hasImage, isTrue);
      expect(ctrl.messages.last.imageUrl, contains('chat-media'));
      ctrl.dispose();
    });

    test('coach ve plan consultado y gestiona plantillas rápidas', () async {
      final ctrl = buildChat(
        conversationId: convJorgeCarlos,
        role: UserRole.coach,
        profileId: carlosProfile,
        coachId: carlosCoach,
      );
      await ctrl.init();

      expect(ctrl.inquiredPlanTitle, 'Plus');
      expect(ctrl.quickReplies, hasLength(3));

      final created = await ctrl.createQuickReply(
        title: 'Ubicación',
        body: 'Entrenamos en Sopocachi, zona central.',
      );
      expect(created, isNotNull);
      expect(ctrl.quickReplies, hasLength(4));

      await ctrl.updateQuickReply(
        templateId: created!.id,
        title: 'Zona de entreno',
        body: 'Zona Sopocachi, lunes a viernes.',
      );
      expect(
        ctrl.quickReplies.any((t) => t.title == 'Zona de entreno'),
        isTrue,
      );

      await ctrl.deleteQuickReply(created.id);
      expect(ctrl.quickReplies, hasLength(3));
      ctrl.dispose();
    });

    test('deshabilita el envío sin match cuando el coach no tiene mensajes abiertos', () async {
      // Mateo Salas (coach ...05) tiene openMessages == false y no tiene conversación
      final ctrl = buildChat(
        conversationId: 'conv-inexistente',
        role: UserRole.student,
        profileId: laura,
        coachId: '20000000-0000-4000-8000-000000000005',
      );
      await ctrl.init();

      expect(ctrl.canSend, isFalse);
      expect(ctrl.disabledReason, isNotNull);
      expect(await ctrl.sendText('Hola'), isFalse);
      ctrl.dispose();
    });
  });
}
