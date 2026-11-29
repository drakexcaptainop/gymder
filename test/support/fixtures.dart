import 'package:gymder/domain/services/ad_feed_inserter.dart';
import 'package:gymder/infrastructure/datasources/mock/mock_profiles_data.dart';
import 'package:gymder/infrastructure/repositories/mock_ad_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_chat_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_coach_analytics_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_coach_profile_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_coach_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_contact_request_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_favorite_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_notification_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_plan_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_quick_reply_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_review_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_student_profile_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_swipe_repository.dart';
import 'package:gymder/infrastructure/services/mock_analytics_service.dart';
import 'package:gymder/infrastructure/services/mock_consent_service.dart';
import 'package:gymder/infrastructure/services/mock_media_storage.dart';
import 'package:gymder/infrastructure/services/mock_moderation_service.dart';
import 'package:gymder/infrastructure/services/mock_push_notification_service.dart';

// Ids del seed (seed/seed.sql), compartidos por todos los tests.
const jorge = '10000000-0000-4000-8000-000000000005'; // estudiante con datos
const laura =
    '10000000-0000-4000-8000-000000000006'; // estudiante sin conversaciones
const mateo = '10000000-0000-4000-8000-000000000007';

const carlosCoach = '20000000-0000-4000-8000-000000000001';
const anaCoach = '20000000-0000-4000-8000-000000000002';
const diegoCoach = '20000000-0000-4000-8000-000000000003'; // inactivo
const valeriaCoach = '20000000-0000-4000-8000-000000000004';

const carlosProfile = '10000000-0000-4000-8000-000000000002';
const anaProfile = '10000000-0000-4000-8000-000000000003';

const convJorgeCarlos = '60000000-0000-4000-8000-000000000001';

/// Un juego de mocks nuevo (estado limpio) por test, conectados entre sí
/// igual que en AppDependencies, con reloj inyectable opcional.
class Fixture {
  DateTime now;

  final MockChatRepository chat = MockChatRepository();
  final MockNotificationRepository notifications = MockNotificationRepository();
  late final MockReviewRepository reviews = MockReviewRepository(
    chat,
    notifications,
    clock: () => now,
  );
  late final MockCoachRepository coaches = MockCoachRepository(reviews);
  late final MockFavoriteRepository favorites = MockFavoriteRepository(reviews);
  final MockPlanRepository plans = MockPlanRepository();
  late final MockQuickReplyRepository quickReplies = MockQuickReplyRepository(
    clock: () => now,
  );
  late final MockAdRepository ads = MockAdRepository(clock: () => now);
  late final MockContactRequestRepository contacts =
      MockContactRequestRepository(
        chat,
        notifications,
        coaches: coaches,
        clock: () => now,
      );
  final MockStudentProfileRepository studentProfiles =
      MockStudentProfileRepository();
  late final MockCoachProfileRepository coachProfiles =
      MockCoachProfileRepository(coaches);
  late final MockSwipeRepository swipes = MockSwipeRepository(
    coaches: coaches,
    favorites: favorites,
    contactRequests: contacts,
    clock: () => now,
  );
  late final MockCoachAnalyticsRepository coachAnalytics =
      MockCoachAnalyticsRepository(
        contactRequests: contacts,
        clock: () => now,
      );
  final AdFeedInserter adInserter = const AdFeedInserter();
  late final MockAnalyticsService analytics = MockAnalyticsService(
    clock: () => now,
  );
  final MockMediaStorage mediaStorage = MockMediaStorage();
  late final MockModerationService moderation = MockModerationService(
    clock: () => now,
  );
  final MockPushNotificationService push = MockPushNotificationService();
  late final MockConsentService consent = MockConsentService(clock: () => now);

  double? distanceLookup(String studentId, String _) =>
      kMockStudentDistancesKm[studentId];

  Fixture({DateTime? initialNow})
    : now = (initialNow ?? DateTime.utc(2026, 11, 28, 12, 0)).toUtc() {
    chat.attachRepositories(
      coaches: coaches,
      studentProfiles: studentProfiles,
      moderation: moderation,
    );
    moderation.attachValidators(
      messageExists: chat.hasMessage,
      conversationExists: chat.hasConversation,
    );
  }
}
