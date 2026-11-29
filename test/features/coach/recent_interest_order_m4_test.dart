import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/coach_dashboard/coach_dashboard_use_cases.dart';
import 'package:gymder/application/coach_profile/coach_profile_use_cases.dart';
import 'package:gymder/application/chat/chat_use_cases.dart';
import 'package:gymder/application/contact/contact_use_cases.dart';
import 'package:gymder/application/moderation/moderation_use_cases.dart';
import 'package:gymder/application/plans/plan_use_cases.dart';
import 'package:gymder/domain/models/contact_request.dart';
import 'package:gymder/domain/repositories/contact_request_repository.dart';
import 'package:gymder/features/coach/controllers/coach_dashboard_controller.dart';
import 'package:gymder/features/coach/controllers/coach_interested_controller.dart';

import '../../support/fixtures.dart';

class _FourPendingRequestsRepo implements ContactRequestRepository {
  final List<ContactRequest> items;
  _FourPendingRequestsRepo(this.items);

  @override
  Future<List<ContactRequest>> getCoachRequests(String coachId) async => items;

  @override
  Future<ContactRequest> cancelRequest(String requestId) =>
      throw UnimplementedError();
  @override
  Future<ContactRequest> createRequest({
    required String studentId,
    required String coachId,
    String? message,
    bool isSuperInterest = false,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
    String? studentGoal,
  }) => throw UnimplementedError();
  @override
  Future<void> deleteRequestsForCoach(String coachId) async {}
  @override
  Future<List<ContactRequest>> getStudentRequests(String studentId) async =>
      const [];
  @override
  Future<ContactRequest> resolveRequest({
    required String requestId,
    required String coachId,
    required ContactRequestStatus status,
  }) => throw UnimplementedError();
}

void main() {
  test(
    'M4: Panel ordena Interés reciente por fecha descendente mientras Interesados mantiene prioridad',
    () async {
      final f = Fixture();
      final now = DateTime.now().toUtc();
      final repo = _FourPendingRequestsRepo([
        ContactRequest(
          id: 'req_old_super',
          studentId: 'user_martin',
          coachId: carlosCoach,
          status: ContactRequestStatus.pending,
          isSuperInterest: true,
          createdAt: now.subtract(const Duration(days: 5)),
        ),
        ContactRequest(
          id: 'req_mid_1',
          studentId: 'user_camila',
          coachId: carlosCoach,
          status: ContactRequestStatus.pending,
          isSuperInterest: false,
          createdAt: now.subtract(const Duration(days: 2)),
        ),
        ContactRequest(
          id: 'req_mid_2',
          studentId: 'user_diego',
          coachId: carlosCoach,
          status: ContactRequestStatus.pending,
          isSuperInterest: false,
          createdAt: now.subtract(const Duration(days: 1)),
        ),
        ContactRequest(
          id: 'req_newest_regular',
          studentId: 'user_laura',
          coachId: carlosCoach,
          status: ContactRequestStatus.pending,
          isSuperInterest: false,
          createdAt: now.subtract(const Duration(minutes: 5)),
        ),
      ]);

      final getInterested = GetInterestedStudents(
        contactRequests: repo,
        coaches: f.coaches,
        studentProfiles: f.studentProfiles,
        moderation: f.moderation,
        distanceLookup: (_, _) => 2.0,
      );

      final dashCtrl = CoachDashboardController(
        coachId: carlosCoach,
        coachProfileId: carlosProfile,
        getCoachProfile: GetCoachProfile(f.coachProfiles),
        setCoachVisibility: SetCoachVisibility(f.coachProfiles),
        setCoachPaused: SetCoachPaused(f.coachProfiles),
        getMetrics: GetCoachDashboardMetrics(f.coachAnalytics),
        getInterestedStudents: getInterested,
        resolveContactRequest: ResolveContactRequest(repo),
        findConversation: FindConversationBetween(f.chat),
        analytics: f.analytics,
      );
      final intCtrl = CoachInterestedController(
        coachId: carlosCoach,
        coachProfileId: carlosProfile,
        getInterestedStudents: getInterested,
        getAllCoachPlans: GetAllCoachPlans(f.plans),
        resolveContactRequest: ResolveContactRequest(repo),
        findConversation: FindConversationBetween(f.chat),
        reportContent: ReportContent(f.moderation),
        blockUser: BlockUser(f.moderation),
        analytics: f.analytics,
      );

      await dashCtrl.load();
      await intCtrl.load();

      // Panel: 3 más recientes por fecha (req_newest_regular primero, req_old_super fuera del top 3)
      expect(
        dashCtrl.recentInterested.map((s) => s.requestId).toList(),
        ['req_newest_regular', 'req_mid_2', 'req_mid_1'],
      );

      // Interesados: mantiene Super interés primero
      expect(intCtrl.students.first.requestId, 'req_old_super');

      dashCtrl.dispose();
      intCtrl.dispose();
    },
  );
}
