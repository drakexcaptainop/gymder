import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/chat/chat_use_cases.dart';
import 'package:gymder/application/coach/coach_use_cases.dart';
import 'package:gymder/application/moderation/moderation_use_cases.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/domain/auth/app_user.dart';
import 'package:gymder/features/messages/controllers/chat_controller.dart';

import '../../support/fixtures.dart';

void main() {
  group('C2: autorización por participante en lectura y stream de chat', () {
    test('MockChatRepository rechaza getConversation, getMessages y watchMessages para no participantes', () async {
      final f = Fixture();

      await expectLater(
        f.chat.getConversation(convJorgeCarlos, readerId: mateo),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        f.chat.getMessages(convJorgeCarlos, readerId: mateo),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        f.chat.watchMessages(convJorgeCarlos, readerId: mateo).first,
        throwsA(isA<StateError>()),
      );

      // Participantes válidos siguen pudiendo leer
      expect(
        await f.chat.getConversation(convJorgeCarlos, readerId: jorge),
        isNotNull,
      );
      expect(
        await f.chat.getMessages(convJorgeCarlos, readerId: carlosProfile),
        hasLength(3),
      );
      expect(
        await f.chat.watchMessages(convJorgeCarlos, readerId: jorge).first,
        hasLength(3),
      );
    });

    test('ChatController deniega acceso, vacía historial y deshabilita envío a un tercero', () async {
      final f = Fixture();
      final prefs = InMemoryAppPreferences();

      final intruder = ChatController(
        conversationId: convJorgeCarlos,
        role: UserRole.student,
        currentProfileId: mateo,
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
        preferences: prefs,
      );

      await intruder.init();
      expect(intruder.isLoading, isFalse);
      expect(intruder.errorMessage, isNotNull);
      expect(intruder.messages, isEmpty);
      expect(intruder.canSend, isFalse);
      expect(await intruder.sendText('Intento no autorizado'), isFalse);
      intruder.dispose();
    });
  });
}
