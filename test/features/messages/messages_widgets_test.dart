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
import 'package:gymder/ui/ui.dart';
import 'package:provider/provider.dart';

import '../../support/fixtures.dart';

class _StubChatRepository implements ChatRepository {
  final Future<List<ConversationSummary>> Function(String)? onSummaries;
  final Future<Conversation?> Function(String)? onGetConv;

  _StubChatRepository({this.onSummaries, this.onGetConv});

  @override
  Future<List<ConversationSummary>> getConversationSummaries(String profileId) =>
      onSummaries != null ? onSummaries!(profileId) : Future.value(const []);

  @override
  Future<Conversation?> getConversation(
    String conversationId, {
    String? readerId,
  }) => onGetConv != null ? onGetConv!(conversationId) : Future.value(null);

  @override
  Future<Conversation?> findConversationBetween({
    required String studentId,
    required String coachId,
  }) async => null;

  @override
  Future<Conversation> openDirectConversation({
    required String studentId,
    required String coachId,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  }) => Future.error(UnimplementedError());

  @override
  Future<List<Conversation>> getConversations(String studentId) async =>
      const [];

  @override
  Future<List<ChatMessage>> getMessages(
    String conversationId, {
    String? readerId,
  }) async => const [];

  @override
  Future<int> markMessagesAsRead({
    required String conversationId,
    required String readerId,
  }) async => 0;

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String senderId,
    String text = '',
    String? imageUrl,
  }) => Future.error(Exception('fallo de red'));

  @override
  Stream<List<ChatMessage>> watchMessages(
    String conversationId, {
    String? readerId,
  }) => Stream.value(const []);

  @override
  Future<void> deleteConversationsForCoach(String coachId) async {}

  @override
  Stream<String> get onConversationsChanged => const Stream<String>.empty();
}

Widget _wrap(AppDependencies deps, Widget child) {
  return Provider<AppDependencies>.value(
    value: deps,
    child: MaterialApp(theme: buildAppTheme(), home: child),
  );
}

void main() {
  group('MessagesTab widget states', () {
    testWidgets('muestra esqueleto mientras carga', (tester) async {
      final completer = Completer<List<ConversationSummary>>();
      final deps = AppDependencies.forTesting(
        chatRepository: _StubChatRepository(
          onSummaries: (_) => completer.future,
        ),
      );

      await tester.pumpWidget(
        _wrap(deps, const MessagesTab(role: UserRole.student)),
      );
      await tester.pump();
      expect(find.byType(SkeletonBox), findsWidgets);

      completer.complete(const []);
      await tester.pumpAndSettle();
    });

    testWidgets('muestra estado vacío exacto cuando no hay conversaciones', (tester) async {
      final deps = AppDependencies.forTesting(
        chatRepository: _StubChatRepository(
          onSummaries: (_) async => const [],
        ),
      );

      await tester.pumpWidget(
        _wrap(deps, const MessagesTab(role: UserRole.student)),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Cuando haya match podrás escribir aquí'),
        findsOneWidget,
      );
    });

    testWidgets('muestra estado de error con Reintentar', (tester) async {
      var calls = 0;
      final deps = AppDependencies.forTesting(
        chatRepository: _StubChatRepository(
          onSummaries: (_) async {
            calls++;
            throw Exception('sin red');
          },
        ),
      );

      await tester.pumpWidget(
        _wrap(deps, const MessagesTab(role: UserRole.coach)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Reintentar'), findsOneWidget);
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(calls, greaterThanOrEqualTo(2));
    });

    testWidgets('muestra conversaciones del coach y abre ChatPage al tocar', (tester) async {
      final deps = AppDependencies.forTesting();

      await tester.pumpWidget(
        _wrap(deps, const MessagesTab(role: UserRole.coach)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Jorge Barahona'), findsOneWidget);
      await tester.tap(find.text('Jorge Barahona'));
      await tester.pumpAndSettle();

      expect(find.byType(ChatPage), findsOneWidget);
      expect(find.textContaining('Consultó: Plus'), findsOneWidget);
    });
  });

  group('ChatPage widget states', () {
    testWidgets(
      'muestra aviso de seguridad una vez, respuestas rápidas y envía texto e imagen',
      (tester) async {
        final prefs = InMemoryAppPreferences();
        final deps = AppDependencies.forTesting(preferences: prefs);

        await tester.pumpWidget(
          _wrap(
            deps,
            ChatPage(
              conversationId: convJorgeCarlos,
              role: UserRole.coach,
              inquiredPlanTitle: 'Plus',
              preferences: prefs,
              pickImage: () async =>
                  const PickedMediaFile(fileName: 'gym.jpg', bytes: [1, 2, 3]),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Aviso de seguridad visible la primera vez
        expect(find.textContaining('No compartas datos bancarios'), findsOneWidget);
        await tester.tap(find.text('Entendido'));
        await tester.pumpAndSettle();
        expect(find.textContaining('No compartas datos bancarios'), findsNothing);

        // Respuestas rápidas del coach
        expect(find.text('Saludo inicial'), findsOneWidget);
        await tester.tap(find.text('Saludo inicial'));
        await tester.pump();
        await tester.tap(find.byTooltip('Enviar mensaje'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Gracias por tu interés'),
          findsOneWidget,
        );

        // Envío de imagen
        await tester.tap(find.byTooltip('Enviar imagen'));
        await tester.pumpAndSettle();
        expect(find.text('Imagen adjunta'), findsOneWidget);
      },
    );

    testWidgets('muestra estado de error con Reintentar si falla la carga', (tester) async {
      final deps = AppDependencies.forTesting(
        chatRepository: _StubChatRepository(
          onGetConv: (_) async => throw Exception('offline'),
        ),
      );

      await tester.pumpWidget(
        _wrap(
          deps,
          const ChatPage(
            conversationId: convJorgeCarlos,
            role: UserRole.student,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Reintentar'), findsOneWidget);
    });
  });
}
