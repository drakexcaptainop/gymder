import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/app_user.dart';
import 'package:gymder/domain/models/chat_message.dart';
import 'package:gymder/domain/models/conversation.dart';
import 'package:gymder/domain/repositories/chat_repository.dart';
import 'package:gymder/features/messages/messages.dart';
import 'package:gymder/features/messages/utils/adaptive_route.dart';
import 'package:gymder/infrastructure/repositories/mock_chat_repository.dart';
import 'package:gymder/ui/busy_indicator.dart';
import 'package:provider/provider.dart';

import '../../support/fixtures.dart';

class _SlowSendChatRepo implements ChatRepository {
  final MockChatRepository inner;
  Completer<ChatMessage>? pendingSend;

  _SlowSendChatRepo(this.inner);

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String senderId,
    String text = '',
    String? imageUrl,
  }) {
    if (pendingSend != null) return pendingSend!.future;
    return inner.sendMessage(
      conversationId: conversationId,
      senderId: senderId,
      text: text,
      imageUrl: imageUrl,
    );
  }

  @override
  Future<void> deleteConversationsForCoach(String coachId) =>
      inner.deleteConversationsForCoach(coachId);
  @override
  Future<Conversation?> findConversationBetween({
    required String studentId,
    required String coachId,
  }) => inner.findConversationBetween(studentId: studentId, coachId: coachId);
  @override
  Future<Conversation?> getConversation(
    String conversationId, {
    String? readerId,
  }) => inner.getConversation(conversationId, readerId: readerId);
  @override
  Future<List<ConversationSummary>> getConversationSummaries(
    String profileId,
  ) => inner.getConversationSummaries(profileId);
  @override
  Future<List<Conversation>> getConversations(String studentId) =>
      inner.getConversations(studentId);
  @override
  Future<List<ChatMessage>> getMessages(
    String conversationId, {
    String? readerId,
  }) => inner.getMessages(conversationId, readerId: readerId);
  @override
  Future<int> markMessagesAsRead({
    required String conversationId,
    required String readerId,
  }) => inner.markMessagesAsRead(
    conversationId: conversationId,
    readerId: readerId,
  );
  @override
  Stream<String> get onConversationsChanged => inner.onConversationsChanged;
  @override
  Future<Conversation> openDirectConversation({
    required String studentId,
    required String coachId,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  }) => inner.openDirectConversation(
    studentId: studentId,
    coachId: coachId,
    inquiredPlanId: inquiredPlanId,
    inquiredPlanTitle: inquiredPlanTitle,
  );
  @override
  Stream<List<ChatMessage>> watchMessages(
    String conversationId, {
    String? readerId,
  }) => inner.watchMessages(conversationId, readerId: readerId);
}

void main() {
  group('M2: semántica de lectura, BusyIndicator y rutas sin animación', () {
    testWidgets(
      'burbujas propias exponen semántica Leído/Enviado y compositor usa BusyIndicator en envío lento',
      (tester) async {
        final f = Fixture();
        final slowRepo = _SlowSendChatRepo(f.chat);
        final prefs = InMemoryAppPreferences();
        await prefs.setBool(PrefKeys.chatSafetyNoticeSeen, true);
        final deps = AppDependencies.forTesting(
          preferences: prefs,
          chatRepository: slowRepo,
        );

        await tester.pumpWidget(
          Provider<AppDependencies>.value(
            value: deps,
            child: MaterialApp(
              theme: buildAppTheme(),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(390, 844),
                  disableAnimations: true,
                ),
                child: ChatPage(
                  conversationId: convJorgeCarlos,
                  role: UserRole.coach,
                  profileId: carlosProfile,
                  coachId: carlosCoach,
                  preferences: prefs,
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();

        final handle = tester.ensureSemantics();
        expect(
          find.bySemanticsLabel(RegExp(r'^(Leído|Enviado)$')),
          findsWidgets,
        );
        handle.dispose();

        // Iniciar envío lento y comprobar BusyIndicator estático con disableAnimations
        slowRepo.pendingSend = Completer<ChatMessage>();
        await tester.enterText(find.byType(TextField), 'Hola lento');
        await tester.pump();
        await tester.tap(find.byTooltip('Enviar mensaje'));
        await tester.pump();

        expect(find.byType(BusyIndicator), findsOneWidget);
        final progress = tester.widget<CircularProgressIndicator>(
          find.descendant(
            of: find.byType(BusyIndicator),
            matching: find.byType(CircularProgressIndicator),
          ),
        );
        expect(progress.value, 0.75);

        slowRepo.pendingSend!.complete(
          ChatMessage(
            id: 'm_done',
            conversationId: convJorgeCarlos,
            senderId: carlosProfile,
            text: 'Hola lento',
            sentAt: DateTime.now().toUtc(),
          ),
        );
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'adaptivePageRoute usa transición de duración cero cuando disableAnimations es true',
      (tester) async {
        Route<void>? builtRoute;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Builder(
                builder: (context) {
                  builtRoute = adaptivePageRoute<void>(
                    context,
                    (_) => const SizedBox(),
                  );
                  return const SizedBox();
                },
              ),
            ),
          ),
        );

        expect(builtRoute, isA<PageRouteBuilder<void>>());
        final pageRoute = builtRoute as PageRouteBuilder<void>;
        expect(pageRoute.transitionDuration, Duration.zero);
        expect(pageRoute.reverseTransitionDuration, Duration.zero);
      },
    );
  });
}
