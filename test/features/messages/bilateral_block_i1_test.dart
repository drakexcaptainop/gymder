import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/chat/chat_use_cases.dart';
import 'package:gymder/application/coach/coach_use_cases.dart';
import 'package:gymder/application/moderation/moderation_use_cases.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/domain/auth/app_user.dart';
import 'package:gymder/features/messages/controllers/chat_controller.dart';
import 'package:gymder/features/messages/controllers/messages_list_controller.dart';

import '../../support/fixtures.dart';

void main() {
  group('I1: bloqueo bilateral en chat y bandeja', () {
    ChatController buildChat(
      Fixture f,
      InMemoryAppPreferences prefs, {
      required UserRole role,
      required String profileId,
      String? coachId,
      String conversationId = convJorgeCarlos,
    }) => ChatController(
      conversationId: conversationId,
      role: role,
      currentProfileId: profileId,
      coachId: coachId,
      getConversation: GetConversation(f.chat),
      getSummaries: GetConversationSummaries(f.chat),
      getCoachDetail: GetCoachDetail(f.coaches),
      watchMessages: WatchChatMessages(f.chat),
      sendChatMessage: SendChatMessage(f.chat),
      sendChatImageMessage: SendChatImageMessage(f.chat, f.mediaStorage),
      markMessagesRead: MarkChatMessagesRead(f.chat),
      reportContent: ReportContent(f.moderation),
      blockUser: BlockUser(f.moderation),
      getBlockedUsers: GetBlockedUsers(f.moderation),
      isBlockedBetween: IsBlockedBetween(f.moderation),
      onBlocksChanged: f.moderation.onBlocksChanged,
      preferences: prefs,
    );

    test('bloquear como coach deshabilita el chat y rechaza envíos también para el estudiante', () async {
      final f = Fixture();
      final prefs = InMemoryAppPreferences();

      final carlosChat = buildChat(
        f,
        prefs,
        role: UserRole.coach,
        profileId: carlosProfile,
        coachId: carlosCoach,
      );
      final jorgeChat = buildChat(
        f,
        prefs,
        role: UserRole.student,
        profileId: jorge,
      );
      final jorgeInbox = MessagesListController(
        getSummaries: GetConversationSummaries(f.chat),
        getBlockedUsers: GetBlockedUsers(f.moderation),
        getMutuallyBlockedUsers: GetMutuallyBlockedUsers(f.moderation),
        onBlocksChanged: f.moderation.onBlocksChanged,
        profileId: jorge,
      );

      await Future.wait([carlosChat.init(), jorgeChat.init(), jorgeInbox.load()]);
      expect(carlosChat.canSend, isTrue);
      expect(jorgeChat.canSend, isTrue);
      expect(jorgeInbox.summaries, hasLength(1));

      // Carlos bloquea a Jorge
      expect(await carlosChat.blockOtherUser(), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(carlosChat.canSend, isFalse);
      expect(jorgeChat.canSend, isFalse);
      expect(jorgeChat.isBlocked, isTrue);
      expect(await jorgeChat.sendText('Hola'), isFalse);

      // El repositorio también rechaza el envío directo en ambos sentidos
      await expectLater(
        f.chat.sendMessage(
          conversationId: convJorgeCarlos,
          senderId: jorge,
          text: 'Intento tras bloqueo',
        ),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        f.chat.sendMessage(
          conversationId: convJorgeCarlos,
          senderId: carlosProfile,
          text: 'Intento propio tras bloqueo',
        ),
        throwsA(isA<StateError>()),
      );

      // La bandeja de Jorge también oculta la conversación
      expect(jorgeInbox.summaries, isEmpty);

      carlosChat.dispose();
      jorgeChat.dispose();
      jorgeInbox.dispose();
    });

    test('blockOtherUser devuelve false y canBlock es false sin contraparte resuelta', () async {
      final f = Fixture();
      final prefs = InMemoryAppPreferences();
      final chat = buildChat(
        f,
        prefs,
        role: UserRole.student,
        profileId: laura,
        conversationId: 'conv-sin-contraparte',
      );
      await chat.init();
      expect(chat.canBlock, isFalse);
      expect(await chat.blockOtherUser(), isFalse);
      chat.dispose();
    });
  });
}
