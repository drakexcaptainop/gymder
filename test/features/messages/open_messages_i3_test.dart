import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/domain/auth/app_user.dart';
import 'package:gymder/domain/models/conversation.dart';
import 'package:gymder/features/messages/controllers/chat_controller.dart';

import '../../support/fixtures.dart';

void main() {
  group('I3: Mensajes abiertos permite iniciar conversación directa sin match', () {
    test('openDirectConversation abre chat sin match, respeta bloqueo bilateral y controla reseñas', () async {
      final deps = AppDependencies.forTesting();

      // Carlos tiene openMessages == true y Laura no tiene match con él
      expect(
        await deps.findConversationBetween(
          studentId: laura,
          coachId: carlosCoach,
        ),
        isNull,
      );

      final direct = await deps.openDirectConversation(
        studentId: laura,
        coachId: carlosCoach,
        inquiredPlanId: '30000000-0000-4000-8000-000000000002',
        inquiredPlanTitle: 'Plus',
      );
      expect(direct.origin, ConversationOrigin.directMessage);
      expect(direct.inquiredPlanTitle, 'Plus');

      // Reutiliza la misma conversación al llamarlo de nuevo
      final reused = await deps.openDirectConversation(
        studentId: laura,
        coachId: carlosCoach,
      );
      expect(reused.id, direct.id);

      // Laura puede enviar el primer mensaje directamente
      final firstMsg = await deps.sendChatMessage(
        conversationId: direct.id,
        senderId: laura,
        text: 'Hola Carlos, quiero consultar el plan Plus',
      );
      expect(firstMsg, isNotNull);

      // Sin respuesta del coach todavía, directMessage no habilita reseña
      await expectLater(
        deps.createReview(
          studentId: laura,
          coachId: carlosCoach,
          rating: 5,
        ),
        throwsA(isA<StateError>()),
      );

      // Tras respuesta del coach, la reseña queda habilitada
      await deps.sendChatMessage(
        conversationId: direct.id,
        senderId: carlosProfile,
        text: 'Hola Laura, con gusto te cuento los detalles.',
      );
      final review = await deps.createReview(
        studentId: laura,
        coachId: carlosCoach,
        rating: 5,
      );
      expect(review.rating, 5);

      // Coach sin openMessages rechaza openDirectConversation
      await expectLater(
        deps.openDirectConversation(
          studentId: laura,
          coachId: '20000000-0000-4000-8000-000000000005',
        ),
        throwsA(isA<StateError>()),
      );

      // Bloqueo bilateral impide abrir conversación directa
      await deps.blockUser(blockerId: anaProfile, blockedUserId: laura);
      await expectLater(
        deps.openDirectConversation(studentId: laura, coachId: anaCoach),
        throwsA(isA<StateError>()),
      );
    });

    test('ChatController con coach de mensajes abiertos crea la conversación al enviar', () async {
      final deps = AppDependencies.forTesting();
      final prefs = InMemoryAppPreferences();

      final ctrl = ChatController(
        conversationId: 'direct-draft',
        role: UserRole.student,
        currentProfileId: laura,
        coachId: carlosCoach,
        inquiredPlanId: '30000000-0000-4000-8000-000000000002',
        inquiredPlanTitle: 'Plus',
        getConversation: deps.getConversation,
        openDirectConversation: deps.openDirectConversation,
        getSummaries: deps.getConversationSummaries,
        getCoachDetail: deps.getCoachDetail,
        watchMessages: deps.watchChatMessages,
        sendChatMessage: deps.sendChatMessage,
        sendChatImageMessage: deps.sendChatImageMessage,
        markMessagesRead: deps.markChatMessagesRead,
        reportContent: deps.reportContent,
        blockUser: deps.blockUser,
        getBlockedUsers: deps.getBlockedUsers,
        isBlockedBetween: deps.isBlockedBetween,
        preferences: prefs,
      );

      await ctrl.init();
      expect(ctrl.canSend, isTrue);
      expect(await ctrl.sendText('Hola, me interesa el plan Plus'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(ctrl.conversation, isNotNull);
      expect(ctrl.conversation!.origin, ConversationOrigin.directMessage);
      expect(ctrl.conversation!.inquiredPlanTitle, 'Plus');
      expect(ctrl.messages, hasLength(1));
      ctrl.dispose();
    });
  });
}
