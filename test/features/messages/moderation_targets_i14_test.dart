import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/domain/services/moderation_service.dart';
import 'package:gymder/features/coach/coach.dart';
import 'package:gymder/features/messages/messages.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:provider/provider.dart';

import '../../support/fixtures.dart';

void main() {
  group('I14: reportes de mensaje/conversación con entidad exacta y moderación en Panel', () {
    test('reportConversation identifica la conversación y reportMessage identifica ChatMessage.id', () async {
      final deps = AppDependencies.forTesting();
      final prefs = InMemoryAppPreferences();

      // MockModerationService rechaza reportar un profileId como si fuera un mensaje
      await expectLater(
        deps.reportContent(
          reporterId: carlosProfile,
          targetId: jorge,
          targetType: ReportTargetType.message,
          reason: ReportReason.harassment,
        ),
        throwsA(isA<ArgumentError>()),
      );

      final ctrl = ChatController(
        conversationId: convJorgeCarlos,
        role: UserRole.coach,
        currentProfileId: carlosProfile,
        coachId: carlosCoach,
        getConversation: deps.getConversation,
        getSummaries: deps.getConversationSummaries,
        getCoachDetail: deps.getCoachDetail,
        watchMessages: deps.watchChatMessages,
        sendChatMessage: deps.sendChatMessage,
        sendChatImageMessage: deps.sendChatImageMessage,
        markMessagesRead: deps.markChatMessagesRead,
        reportContent: deps.reportContent,
        blockUser: deps.blockUser,
        getBlockedUsers: deps.getBlockedUsers,
        preferences: prefs,
      );
      await ctrl.init();
      expect(ctrl.messages, isNotEmpty);
      final targetMsg = ctrl.messages.first;

      await ctrl.reportConversation(reason: ReportReason.spam);
      await ctrl.reportMessage(
        messageId: targetMsg.id,
        reason: ReportReason.inappropriateContent,
      );

      final reports = await deps.moderationService.getReportsByUser(
        carlosProfile,
      );
      expect(reports, hasLength(2));
      expect(
        reports.any(
          (r) =>
              r.targetType == ReportTargetType.conversation &&
              r.targetId == convJorgeCarlos,
        ),
        isTrue,
      );
      expect(
        reports.any(
          (r) =>
              r.targetType == ReportTargetType.message &&
              r.targetId == targetMsg.id,
        ),
        isTrue,
      );
      ctrl.dispose();
    });

    testWidgets('la hoja de estudiante desde Panel ofrece Reportar y Bloquear igual que Interesados', (tester) async {
      final deps = AppDependencies.forTesting();
      final auth = MockAuthRepository(latency: Duration.zero);
      addTearDown(auth.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<AppDependencies>.value(value: deps),
            Provider<AuthRepository>.value(value: auth),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const CoachDashboardTab(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Favoritos recientes'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.scrollUntilVisible(
        find.text('Martín Gutiérrez'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Martín Gutiérrez'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Martín Gutiérrez'));
      await tester.pumpAndSettle();

      // El menú de moderación está presente en la hoja abierta desde Panel
      expect(find.byTooltip('Más opciones'), findsOneWidget);
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      expect(find.text('Reportar perfil'), findsOneWidget);
      expect(find.text('Bloquear usuario'), findsOneWidget);
    });
  });
}
