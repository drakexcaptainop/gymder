import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/chat/chat_use_cases.dart';
import 'package:gymder/application/coach_dashboard/coach_dashboard_use_cases.dart';
import 'package:gymder/application/contact/contact_use_cases.dart';
import 'package:gymder/application/moderation/moderation_use_cases.dart';
import 'package:gymder/application/plans/plan_use_cases.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/models/chat_message.dart';
import 'package:gymder/domain/models/coach.dart';
import 'package:gymder/domain/models/coach_dashboard.dart';
import 'package:gymder/domain/models/coach_profile.dart';
import 'package:gymder/domain/models/contact_request.dart';
import 'package:gymder/domain/models/conversation.dart';
import 'package:gymder/domain/models/student_profile.dart';
import 'package:gymder/domain/repositories/chat_repository.dart';
import 'package:gymder/domain/services/analytics_service.dart';
import 'package:gymder/features/coach/coach.dart';
import 'package:gymder/features/coach/widgets/interested_student_sheet.dart';

import '../../support/fixtures.dart';

class _ThrowingAnalytics implements AnalyticsService {
  @override
  Future<void> track({
    required AnalyticsEventName name,
    String? userId,
    Map<String, Object?> properties = const {},
  }) async => throw StateError('analítica caída');

  @override
  Future<List<AnalyticsEvent>> getTrackedEvents() async => const [];
}

class _ThrowingFindChatRepo implements ChatRepository {
  @override
  Future<Conversation?> findConversationBetween({
    required String studentId,
    required String coachId,
  }) async => throw StateError('consulta de chat caída');

  @override
  Future<Conversation?> getConversation(String id, {String? readerId}) async => null;
  @override
  Future<List<Conversation>> getConversations(String studentId) async => const [];
  @override
  Future<List<ConversationSummary>> getConversationSummaries(String profileId) async => const [];
  @override
  Future<List<ChatMessage>> getMessages(String conversationId, {String? readerId}) async => const [];
  @override
  Future<int> markMessagesAsRead({required String conversationId, required String readerId}) async => 0;
  @override
  Future<Conversation> openDirectConversation({required String studentId, required String coachId, String? inquiredPlanId, String? inquiredPlanTitle}) => throw UnimplementedError();
  @override
  Future<ChatMessage> sendMessage({required String conversationId, required String senderId, String text = '', String? imageUrl}) => throw UnimplementedError();
  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId, {String? readerId}) => const Stream.empty();
  @override
  Future<void> deleteConversationsForCoach(String coachId) async {}
  @override
  Stream<String> get onConversationsChanged => const Stream.empty();
}

void main() {
  group('I10: match confirmado no se presenta como fallo y hojas muestran error/reintento', () {
    test('accept devuelve conversationId de resolveRequest aunque fallen analítica y findConversation', () async {
      final f = Fixture();
      final ctrl = CoachInterestedController(
        coachId: carlosCoach,
        coachProfileId: carlosProfile,
        getInterestedStudents: GetInterestedStudents(
          contactRequests: f.contacts,
          coaches: f.coaches,
          studentProfiles: f.studentProfiles,
          moderation: f.moderation,
        ),
        getAllCoachPlans: GetAllCoachPlans(f.plans),
        resolveContactRequest: ResolveContactRequest(f.contacts),
        findConversation: FindConversationBetween(_ThrowingFindChatRepo()),
        reportContent: ReportContent(f.moderation),
        blockUser: BlockUser(f.moderation),
        analytics: _ThrowingAnalytics(),
      );

      await ctrl.load();
      final student = ctrl.students.first;
      final convId = await ctrl.accept(student);
      expect(convId, isNotNull);
      expect(ctrl.students.any((s) => s.requestId == student.requestId), isFalse);
      ctrl.dispose();
    });

    testWidgets('InterestedStudentSheet permanece abierta con error y permite reintentar', (tester) async {
      var attempts = 0;
      final student = InterestedStudent(
        requestId: 'req-1',
        studentId: laura,
        studentName: 'Laura Camacho',
        goal: 'Fuerza',
        level: StudentLevel.beginner,
        modality: CoachModality.hybrid,
        budgetMin: 100,
        budgetMax: 200,
        currencyCode: 'BOB',
        compatibilityScore: 90,
        isSuperInterest: false,
        status: ContactRequestStatus.pending,
        createdAt: DateTime.utc(2026, 11, 28),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showInterestedStudentSheet(
                  context,
                  student: student,
                  onAccept: () async {
                    attempts++;
                    if (attempts == 1) throw StateError('red caída');
                  },
                  onDecline: () async {},
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();

      // Primer intento falla: la hoja sigue abierta con feedback
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No pudimos completar'), findsOneWidget);
      expect(find.text('Laura Camacho'), findsOneWidget);

      // Reintento triunfa y cierra la hoja
      await tester.ensureVisible(find.text('Aceptar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      expect(find.text('Laura Camacho'), findsNothing);
      expect(attempts, 2);
    });

    testWidgets('CoachProfileReviewPage no cierra si falla Mostrar y permite reintentar', (tester) async {
      var attempts = 0;
      final hiddenProfile = const CoachProfile(
        coachId: carlosCoach,
        profileId: carlosProfile,
        publicName: 'Carlos Mendoza',
        city: 'La Paz',
        experienceYears: 8,
        specialties: ['Fuerza'],
        bio: 'Entreno fuerza.',
        languages: ['Español'],
        gallery: ['a', 'b', 'c'],
        visible: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<bool>(
                    builder: (_) => CoachProfileReviewPage(
                      profile: hiddenProfile,
                      onResumeOrShow: () async {
                        attempts++;
                        return attempts >= 2;
                      },
                    ),
                  ),
                ),
                child: const Text('Ir a estado'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Ir a estado'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Mostrar perfil en el feed'),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      // Primer intento devuelve false: sigue en la página y muestra error
      await tester.tap(find.text('Mostrar perfil en el feed'));
      await tester.pumpAndSettle();
      expect(find.text('Estado de tu perfil'), findsOneWidget);
      expect(find.textContaining('No pudimos cambiar la visibilidad'), findsOneWidget);

      // Segundo intento devuelve true: cierra correctamente
      await tester.ensureVisible(find.text('Mostrar perfil en el feed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mostrar perfil en el feed'));
      await tester.pumpAndSettle();
      expect(find.text('Estado de tu perfil'), findsNothing);
    });
  });
}
