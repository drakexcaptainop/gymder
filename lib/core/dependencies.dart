import 'package:supabase_flutter/supabase_flutter.dart';

import '../infrastructure/aws/aws_ad_repository.dart';
import '../infrastructure/aws/aws_analytics_service.dart';
import '../infrastructure/aws/aws_auth_repository.dart';
import '../infrastructure/aws/aws_chat_repository.dart';
import '../infrastructure/aws/aws_coach_analytics_repository.dart';
import '../infrastructure/aws/aws_coach_profile_repository.dart';
import '../infrastructure/aws/aws_coach_repository.dart';
import '../infrastructure/aws/aws_config.dart';
import '../infrastructure/aws/aws_consent_service.dart';
import '../infrastructure/aws/aws_contact_request_repository.dart';
import '../infrastructure/aws/aws_favorite_repository.dart';
import '../infrastructure/aws/aws_media_storage.dart';
import '../infrastructure/aws/aws_moderation_service.dart';
import '../infrastructure/aws/aws_notification_repository.dart';
import '../infrastructure/aws/aws_plan_repository.dart';
import '../infrastructure/aws/aws_push_notification_service.dart';
import '../infrastructure/aws/aws_quick_reply_repository.dart';
import '../infrastructure/aws/aws_review_repository.dart';
import '../infrastructure/aws/aws_student_profile_repository.dart';
import '../infrastructure/aws/aws_swipe_repository.dart';
import '../infrastructure/repositories/supabase_ad_repository.dart';
import '../infrastructure/repositories/supabase_chat_repository.dart';
import '../infrastructure/repositories/supabase_coach_analytics_repository.dart';
import '../infrastructure/repositories/supabase_coach_profile_repository.dart';
import '../infrastructure/repositories/supabase_coach_repository.dart';
import '../infrastructure/repositories/supabase_contact_request_repository.dart';
import '../infrastructure/repositories/supabase_favorite_repository.dart';
import '../infrastructure/repositories/supabase_notification_repository.dart';
import '../infrastructure/repositories/supabase_plan_repository.dart';
import '../infrastructure/repositories/supabase_quick_reply_repository.dart';
import '../infrastructure/repositories/supabase_review_repository.dart';
import '../infrastructure/repositories/supabase_student_profile_repository.dart';
import '../infrastructure/repositories/supabase_swipe_repository.dart';
import '../infrastructure/services/supabase_analytics_service.dart';
import '../infrastructure/services/supabase_consent_service.dart';
import '../infrastructure/services/supabase_media_storage.dart';
import '../infrastructure/services/supabase_moderation_service.dart';
import '../infrastructure/services/supabase_push_notification_service.dart';
import '../application/ads/ad_use_cases.dart';
import '../application/chat/chat_use_cases.dart';
import '../application/coach/coach_use_cases.dart';
import '../application/coach_dashboard/coach_dashboard_use_cases.dart';
import '../application/coach_profile/coach_profile_use_cases.dart';
import '../application/contact/contact_use_cases.dart';
import '../application/favorites/favorite_use_cases.dart';
import '../application/moderation/moderation_use_cases.dart';
import '../application/notifications/notification_use_cases.dart';
import '../application/plans/plan_use_cases.dart';
import '../application/quick_replies/quick_reply_use_cases.dart';
import '../application/reviews/review_use_cases.dart';
import '../application/student_profile/student_profile_use_cases.dart';
import '../application/swipes/swipe_use_cases.dart';
import '../domain/repositories/ad_repository.dart';
import '../domain/models/conversation.dart';
import '../domain/auth/app_user.dart';
import '../domain/repositories/chat_repository.dart';
import '../domain/repositories/coach_analytics_repository.dart';
import '../domain/repositories/coach_profile_repository.dart';
import '../domain/repositories/coach_repository.dart';
import '../domain/repositories/contact_request_repository.dart';
import '../domain/repositories/favorite_repository.dart';
import '../domain/repositories/notification_repository.dart';
import '../domain/repositories/plan_repository.dart';
import '../domain/repositories/quick_reply_repository.dart';
import '../domain/repositories/review_repository.dart';
import '../domain/repositories/student_profile_repository.dart';
import '../domain/repositories/swipe_repository.dart';
import '../domain/services/ad_feed_inserter.dart';
import '../domain/services/analytics_service.dart';
import '../domain/services/consent_service.dart';
import '../domain/services/media_storage.dart';
import '../domain/services/moderation_service.dart';
import '../domain/services/push_notification_service.dart';
import '../infrastructure/datasources/mock/mock_coaches_data.dart';
import '../infrastructure/datasources/mock/mock_profiles_data.dart';
import '../infrastructure/repositories/mock_ad_repository.dart';
import '../infrastructure/repositories/mock_chat_repository.dart';
import '../infrastructure/repositories/mock_coach_analytics_repository.dart';
import '../infrastructure/repositories/mock_coach_profile_repository.dart';
import '../infrastructure/repositories/mock_coach_repository.dart';
import '../infrastructure/repositories/mock_contact_request_repository.dart';
import '../infrastructure/repositories/mock_favorite_repository.dart';
import '../infrastructure/repositories/mock_notification_repository.dart';
import '../infrastructure/repositories/mock_plan_repository.dart';
import '../infrastructure/repositories/mock_quick_reply_repository.dart';
import '../infrastructure/repositories/mock_review_repository.dart';
import '../infrastructure/repositories/mock_student_profile_repository.dart';
import '../infrastructure/repositories/mock_swipe_repository.dart';
import '../infrastructure/services/mock_analytics_service.dart';
import '../infrastructure/services/mock_consent_service.dart';
import '../infrastructure/services/mock_media_storage.dart';
import '../infrastructure/services/mock_moderation_service.dart';
import '../infrastructure/services/mock_push_notification_service.dart';
import 'preferences/app_preferences.dart';

typedef OpenStudentConversation =
    Future<Conversation> Function({
      required String studentId,
      required String coachId,
      String? inquiredPlanId,
      String? inquiredPlanTitle,
    });

/// Composition root: el ÚNICO lugar que decide Mock o real.
class AppDependencies {
  static final AppDependencies _instance = AppDependencies._internal();
  factory AppDependencies() => _instance;
  AppDependencies.supabase(SupabaseClient client, {AppPreferences? preferences})
    : this._internal(preferences: preferences, client: client);

  AppDependencies.aws(AwsConfig config, {AppPreferences? preferences})
    : this._internal(preferences: preferences, awsConfig: config);

  AwsAuthRepository? get awsAuthRepository => _awsAuth;

  AppDependencies.withPreferences(AppPreferences preferences)
    : this._internal(preferences: preferences);

  /// Crea una instancia con puertos explícitos (seam para composición remota
  /// futura con Supabase o suites de integración con dobles coherentes).
  AppDependencies.withPorts({
    AppPreferences? preferences,
    CoachRepository? coachRepository,
    StudentProfileRepository? studentProfileRepository,
    ChatRepository? chatRepository,
    CoachProfileRepository? coachProfileRepository,
    CoachAnalyticsRepository? coachAnalyticsRepository,
    ContactRequestRepository? contactRequestRepository,
    PlanRepository? planRepository,
    ReviewRepository? reviewRepository,
    QuickReplyRepository? quickReplyRepository,
    OpenStudentConversation? openStudentConversation,
    PersonalizedAdInventory? personalizedAdInventory,
    MediaStorage? mediaStorage,
    ModerationService? moderationService,
    AnalyticsService? analyticsService,
    PushNotificationService? pushNotificationService,
    ConsentService? consentService,
    double? Function(String studentId, String coachId)? distanceLookup,
  }) : this._internal(
         preferences: preferences,
         coachRepositoryOverride: coachRepository,
         studentProfileRepositoryOverride: studentProfileRepository,
         chatRepositoryOverride: chatRepository,
         coachProfileRepositoryOverride: coachProfileRepository,
         coachAnalyticsRepositoryOverride: coachAnalyticsRepository,
         contactRequestRepositoryOverride: contactRequestRepository,
         planRepositoryOverride: planRepository,
         reviewRepositoryOverride: reviewRepository,
         quickReplyRepositoryOverride: quickReplyRepository,
         mediaStorageOverride: mediaStorage,
         moderationServiceOverride: moderationService,
         analyticsServiceOverride: analyticsService,
         pushNotificationServiceOverride: pushNotificationService,
         consentServiceOverride: consentService,
         distanceLookupOverride: distanceLookup,
         openStudentConversationOverride: openStudentConversation,
         personalizedAdInventory: personalizedAdInventory,
       );

  /// Crea una instancia aislada para tests con mocks frescos, preferencias
  /// en memoria y puertos sobreescribibles para simular estados de carga/vacío/error.
  AppDependencies.forTesting({
    AppPreferences? preferences,
    CoachRepository? coachRepository,
    StudentProfileRepository? studentProfileRepository,
    ChatRepository? chatRepository,
    CoachProfileRepository? coachProfileRepository,
    CoachAnalyticsRepository? coachAnalyticsRepository,
    ContactRequestRepository? contactRequestRepository,
    PlanRepository? planRepository,
    ReviewRepository? reviewRepository,
    QuickReplyRepository? quickReplyRepository,
    MediaStorage? mediaStorage,
    ModerationService? moderationService,
    AnalyticsService? analyticsService,
    PushNotificationService? pushNotificationService,
    ConsentService? consentService,
    double? Function(String studentId, String coachId)? distanceLookup,
    OpenStudentConversation? openStudentConversation,
    PersonalizedAdInventory? personalizedAdInventory,
  }) : this._internal(
         preferences: preferences ?? InMemoryAppPreferences(),
         coachRepositoryOverride: coachRepository,
         studentProfileRepositoryOverride: studentProfileRepository,
         chatRepositoryOverride: chatRepository,
         coachProfileRepositoryOverride: coachProfileRepository,
         coachAnalyticsRepositoryOverride: coachAnalyticsRepository,
         contactRequestRepositoryOverride: contactRequestRepository,
         planRepositoryOverride: planRepository,
         reviewRepositoryOverride: reviewRepository,
         quickReplyRepositoryOverride: quickReplyRepository,
         mediaStorageOverride: mediaStorage,
         moderationServiceOverride: moderationService,
         analyticsServiceOverride: analyticsService,
         pushNotificationServiceOverride: pushNotificationService,
         consentServiceOverride: consentService,
         distanceLookupOverride: distanceLookup,
         openStudentConversationOverride: openStudentConversation,
         personalizedAdInventory: personalizedAdInventory,
       );

  // Repositorios (puertos)
  late final CoachRepository coachRepository;
  late final FavoriteRepository favoriteRepository;
  late final ChatRepository chatRepository;
  late final ContactRequestRepository contactRequestRepository;
  late final PlanRepository planRepository;
  late final QuickReplyRepository quickReplyRepository;
  late final ReviewRepository reviewRepository;
  late final NotificationRepository notificationRepository;
  late final AdRepository adRepository;
  late final SwipeRepository swipeRepository;
  late final StudentProfileRepository studentProfileRepository;
  late final CoachProfileRepository coachProfileRepository;
  late final CoachAnalyticsRepository coachAnalyticsRepository;

  // Preferencias locales de UI (lazy para no exigir plataforma nativa en unit tests).
  AppPreferences? _preferences;
  AppPreferences get preferences {
    final existing = _preferences;
    if (existing != null) return existing;
    try {
      return _preferences = SharedAppPreferences();
    } catch (_) {
      return _preferences = InMemoryAppPreferences();
    }
  }

  // Servicios transversales (puertos)
  late final AdFeedInserter adFeedInserter;
  late final AnalyticsService analyticsService;
  late final MediaStorage mediaStorage;
  late final ModerationService moderationService;
  late final PushNotificationService pushNotificationService;
  late final ConsentService consentService;

  // Casos de uso — Coaches & Discovery
  late final GetDiscoveryCoaches getDiscoveryCoaches;
  late final GetCoachDetail getCoachDetail;
  late final GetCoachesBySpecialty getCoachesBySpecialty;

  // Casos de uso — Swipes & Feed con compatibilidad y anuncios
  late final GetDiscoveryFeed getDiscoveryFeed;
  late final RecordSwipe recordSwipe;
  late final UndoLastSwipe undoLastSwipe;
  late final GetSessionSwipes getSessionSwipes;
  late final GetPassedCoaches getPassedCoaches;
  late final ResetPassedCoaches resetPassedCoaches;
  late final GetSwipeLimits getSwipeLimits;

  // Casos de uso — Perfiles
  late final GetStudentProfile getStudentProfile;
  late final UpdateStudentProfile updateStudentProfile;
  late final GetCoachIdForProfile getCoachIdForProfile;
  late final EnsureCoachProfile ensureCoachProfile;
  late final GetCoachProfile getCoachProfile;
  late final UpdateCoachProfile updateCoachProfile;
  late final ReorderCoachGallery reorderCoachGallery;
  late final SetCoachVisibility setCoachVisibility;
  late final SetCoachPaused setCoachPaused;
  late final GetCoachProfileCompletion getCoachProfileCompletion;
  late final SubmitCoachVerification submitCoachVerification;
  late final DeleteCoachAccountData deleteCoachAccountData;

  // Casos de uso — Favoritos
  late final ToggleFavorite toggleFavorite;
  late final IsFavorite isFavorite;
  late final RemoveFavorite removeFavorite;
  late final GetFavoriteCoaches getFavoriteCoaches;

  // Casos de uso — Solicitudes / Match
  late final RequestContact requestContact;
  late final GetMyContactRequests getMyContactRequests;
  late final GetCoachContactRequests getCoachContactRequests;
  late final ResolveContactRequest resolveContactRequest;
  late final CancelContactRequest cancelContactRequest;

  // Casos de uso — Panel del coach e Interesados
  late final GetCoachDashboardMetrics getCoachDashboardMetrics;
  late final RecordCoachProfileView recordCoachProfileView;
  late final GetInterestedStudents getInterestedStudents;

  // Casos de uso — Chat
  late final GetConversations getConversations;
  late final GetConversation getConversation;
  late final FindConversationBetween findConversationBetween;
  late final OpenDirectConversation openDirectConversation;
  late final GetConversationSummaries getConversationSummaries;
  late final GetChatMessages getChatMessages;
  late final SendChatMessage sendChatMessage;
  late final SendChatImageMessage sendChatImageMessage;
  late final MarkChatMessagesRead markChatMessagesRead;
  late final WatchChatMessages watchChatMessages;
  late final OpenStudentConversation openStudentConversation;

  // Casos de uso — Plantillas rápidas del coach
  late final GetQuickReplyTemplates getQuickReplyTemplates;
  late final CreateQuickReplyTemplate createQuickReplyTemplate;
  late final UpdateQuickReplyTemplate updateQuickReplyTemplate;
  late final DeleteQuickReplyTemplate deleteQuickReplyTemplate;

  // Casos de uso — Planes (lectura + CRUD del coach)
  late final GetCoachPlans getCoachPlans;
  late final GetAllCoachPlans getAllCoachPlans;
  late final GetPlanDetail getPlanDetail;
  late final CreateCoachPlan createCoachPlan;
  late final UpdateCoachPlan updateCoachPlan;
  late final SetPlanActive setPlanActive;
  late final SetPopularPlan setPopularPlan;
  late final ReorderCoachPlans reorderCoachPlans;
  late final DeleteCoachPlan deleteCoachPlan;

  // Casos de uso — Reseñas
  late final GetCoachReviews getCoachReviews;
  late final CreateReview createReview;
  late final ReplyToReview replyToReview;

  // Casos de uso — Notificaciones
  late final GetNotifications getNotifications;
  late final GetUnreadNotificationCount getUnreadNotificationCount;
  late final MarkNotificationRead markNotificationRead;

  // Casos de uso — Anuncios
  late final GetActiveAds getActiveAds;
  late final TrackAdEvent trackAdEvent;

  // Casos de uso — Moderación
  late final ReportContent reportContent;
  late final BlockUser blockUser;
  late final UnblockUser unblockUser;
  late final GetBlockedUsers getBlockedUsers;
  late final GetMutuallyBlockedUsers getMutuallyBlockedUsers;
  late final IsBlockedBetween isBlockedBetween;

  // Estudiante en sesión (simulado: Jorge Barahona del seed). Luego vendrá del login.
  String get currentStudentId => _mockIdentity(kMockStudentId);
  // Coach simulado para desarrollar las pantallas del segundo rol.
  String get currentCoachId => _mockIdentity(kMockCoachId);
  String get currentCoachProfileId => _mockIdentity(kMockCoachProfileId);
  SupabaseClient? _client;
  AwsAuthRepository? _awsAuth;
  bool get supportsRoleSwitch => _client != null || _awsAuth != null;

  Future<void> switchRole(UserRole role) async {
    final aws = _awsAuth;
    if (aws != null) return aws.switchRole(role);
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) {
      throw StateError('Inicia sesión para cambiar de rol.');
    }
    final metadata =
        client.auth.currentUser?.userMetadata ?? const <String, dynamic>{};
    if (metadata['onboarding_completed'] == true &&
        metadata['onboarding_origin_role'] == null &&
        metadata['role'] == null) {
      final profile = await client
          .from('profiles')
          .select('role')
          .eq('id', userId)
          .single();
      await client.auth.updateUser(
        UserAttributes(data: {'onboarding_origin_role': profile['role']}),
      );
      if (client.auth.currentUser?.id != userId)
        throw StateError('La sesión cambió.');
    }
    final row = await client
        .from('profiles')
        .update({'role': role.name})
        .eq('id', userId)
        .select('id')
        .maybeSingle();
    if (row == null || client.auth.currentUser?.id != userId) {
      throw StateError('No se pudo cambiar el rol de la sesión.');
    }
  }

  bool _realMode = false;
  String _mockIdentity(String value) {
    if (_realMode) throw StateError('Se requiere una identidad de sesión.');
    return value;
  }

  AppDependencies._internal({
    SupabaseClient? client,
    AwsConfig? awsConfig,
    AppPreferences? preferences,
    CoachRepository? coachRepositoryOverride,
    StudentProfileRepository? studentProfileRepositoryOverride,
    ChatRepository? chatRepositoryOverride,
    CoachProfileRepository? coachProfileRepositoryOverride,
    CoachAnalyticsRepository? coachAnalyticsRepositoryOverride,
    ContactRequestRepository? contactRequestRepositoryOverride,
    PlanRepository? planRepositoryOverride,
    ReviewRepository? reviewRepositoryOverride,
    QuickReplyRepository? quickReplyRepositoryOverride,
    OpenStudentConversation? openStudentConversationOverride,
    PersonalizedAdInventory? personalizedAdInventory,
    MediaStorage? mediaStorageOverride,
    ModerationService? moderationServiceOverride,
    AnalyticsService? analyticsServiceOverride,
    PushNotificationService? pushNotificationServiceOverride,
    ConsentService? consentServiceOverride,
    double? Function(String studentId, String coachId)? distanceLookupOverride,
  }) {
    _preferences = preferences;
    _realMode = client != null || awsConfig != null;
    _client = client;
    adFeedInserter = const AdFeedInserter();
    if (awsConfig != null) {
      final auth = AwsAuthRepository(awsConfig);
      _awsAuth = auth;
      final api = auth.apiClient;
      coachRepository = AwsCoachRepository(api);
      favoriteRepository = AwsFavoriteRepository(api);
      chatRepository = AwsChatRepository(
        api,
        chatPollInterval: awsConfig.chatPollInterval,
        listPollInterval: awsConfig.listPollInterval,
      );
      contactRequestRepository = AwsContactRequestRepository(api);
      planRepository = AwsPlanRepository(api);
      quickReplyRepository = AwsQuickReplyRepository(api);
      reviewRepository = AwsReviewRepository(api);
      notificationRepository = AwsNotificationRepository(api);
      adRepository = AwsAdRepository(api);
      swipeRepository = AwsSwipeRepository(api);
      studentProfileRepository = AwsStudentProfileRepository(api);
      coachProfileRepository = AwsCoachProfileRepository(
        api,
        listPollInterval: awsConfig.listPollInterval,
      );
      coachAnalyticsRepository = AwsCoachAnalyticsRepository(api);
      analyticsService = AwsAnalyticsService(api);
      mediaStorage = AwsMediaStorage(
        api,
        uploadTimeout: awsConfig.uploadTimeout,
      );
      moderationService = AwsModerationService(
        api,
        listPollInterval: awsConfig.listPollInterval,
      );
      pushNotificationService = AwsPushNotificationService(api);
      consentService = AwsConsentService(api);
    } else if (client != null) {
      final coaches = SupabaseCoachRepository(client);
      final storage = SupabaseMediaStorage(client);
      coachRepository = coaches;
      favoriteRepository = SupabaseFavoriteRepository(client, coaches);
      chatRepository = SupabaseChatRepository(client, storage);
      contactRequestRepository = SupabaseContactRequestRepository(client);
      planRepository = SupabasePlanRepository(client);
      quickReplyRepository = SupabaseQuickReplyRepository(client);
      reviewRepository = SupabaseReviewRepository(client);
      notificationRepository = SupabaseNotificationRepository(client);
      adRepository = SupabaseAdRepository(client);
      swipeRepository = SupabaseSwipeRepository(client, coaches: coaches);
      studentProfileRepository = SupabaseStudentProfileRepository(client);
      coachProfileRepository = SupabaseCoachProfileRepository(client);
      coachAnalyticsRepository = SupabaseCoachAnalyticsRepository(client);
      analyticsService = SupabaseAnalyticsService(client);
      mediaStorage = storage;
      moderationService = SupabaseModerationService(client);
      pushNotificationService = SupabasePushNotificationService(client);
      consentService = SupabaseConsentService(client);
    } else {
      // Los mocks comparten estado entre sí para imitar los triggers de la base.
      final chat = MockChatRepository();
      final notifications = MockNotificationRepository();
      final reviews = MockReviewRepository(chat, notifications);
      final coaches = MockCoachRepository(reviews);
      final favorites = MockFavoriteRepository(reviews, coaches: coaches);
      final contacts = MockContactRequestRepository(
        chat,
        notifications,
        coaches: coaches,
      );
      final plans = MockPlanRepository();
      final quickReplies = MockQuickReplyRepository();
      final ads = MockAdRepository();
      final studentProfiles = MockStudentProfileRepository();
      final coachProfiles = MockCoachProfileRepository(coaches);
      final swipes = MockSwipeRepository(
        coaches: coaches,
        favorites: favorites,
        contactRequests: contacts,
      );

      coachRepository = coachRepositoryOverride ?? coaches;
      favoriteRepository = favorites;
      chatRepository = chatRepositoryOverride ?? chat;
      contactRequestRepository = contactRequestRepositoryOverride ?? contacts;
      planRepository = planRepositoryOverride ?? plans;
      quickReplyRepository = quickReplyRepositoryOverride ?? quickReplies;
      reviewRepository = reviewRepositoryOverride ?? reviews;
      notificationRepository = notifications;
      adRepository = ads;
      swipeRepository = swipes;
      studentProfileRepository =
          studentProfileRepositoryOverride ?? studentProfiles;
      coachProfileRepository = coachProfileRepositoryOverride ?? coachProfiles;
      coachAnalyticsRepository =
          coachAnalyticsRepositoryOverride ??
          MockCoachAnalyticsRepository(
            contactRequests: contactRequestRepository,
          );

      analyticsService = analyticsServiceOverride ?? MockAnalyticsService();
      mediaStorage = mediaStorageOverride ?? MockMediaStorage();
      final defaultModeration = MockModerationService()
        ..attachValidators(
          messageExists: chat.hasMessage,
          conversationExists: chat.hasConversation,
        );
      moderationService = moderationServiceOverride ?? defaultModeration;
      pushNotificationService =
          pushNotificationServiceOverride ?? MockPushNotificationService();
      consentService = consentServiceOverride ?? MockConsentService();
      chat.attachRepositories(
        coaches: coaches,
        studentProfiles: studentProfiles,
        moderation: moderationService,
      );
    }

    getDiscoveryCoaches = GetDiscoveryCoaches(coachRepository);
    getCoachDetail = GetCoachDetail(coachRepository);
    getCoachesBySpecialty = GetCoachesBySpecialty(coachRepository);

    getDiscoveryFeed = GetDiscoveryFeed(
      coaches: coachRepository,
      studentProfiles: studentProfileRepository,
      swipes: swipeRepository,
      moderation: moderationService,
      ads: adRepository,
      adInserter: adFeedInserter,
      contacts: contactRequestRepository,
    );
    recordSwipe = RecordSwipe(swipeRepository, analytics: analyticsService);
    undoLastSwipe = UndoLastSwipe(swipeRepository);
    getSessionSwipes = GetSessionSwipes(swipeRepository);
    getPassedCoaches = GetPassedCoaches(swipeRepository);
    resetPassedCoaches = ResetPassedCoaches(swipeRepository);
    getSwipeLimits = GetSwipeLimits(swipeRepository);

    getStudentProfile = GetStudentProfile(studentProfileRepository);
    updateStudentProfile = UpdateStudentProfile(studentProfileRepository);

    getCoachIdForProfile = GetCoachIdForProfile(coachProfileRepository);
    ensureCoachProfile = EnsureCoachProfile(coachProfileRepository);
    getCoachProfile = GetCoachProfile(coachProfileRepository);
    updateCoachProfile = UpdateCoachProfile(coachProfileRepository);
    reorderCoachGallery = ReorderCoachGallery(coachProfileRepository);
    setCoachVisibility = SetCoachVisibility(coachProfileRepository);
    setCoachPaused = SetCoachPaused(coachProfileRepository);
    getCoachProfileCompletion = GetCoachProfileCompletion(
      coachProfileRepository,
    );
    submitCoachVerification = SubmitCoachVerification(coachProfileRepository);
    deleteCoachAccountData = DeleteCoachAccountData(
      coachProfiles: coachProfileRepository,
      plans: planRepository,
      quickReplies: quickReplyRepository,
      contactRequests: contactRequestRepository,
      chat: chatRepository,
      mediaStorage: mediaStorage,
      pushService: pushNotificationService,
    );

    isFavorite = IsFavorite(favoriteRepository);
    removeFavorite = RemoveFavorite(
      favoriteRepository,
      contactRequestRepository,
    );
    toggleFavorite = ToggleFavorite(favoriteRepository, remove: removeFavorite);
    getFavoriteCoaches = GetFavoriteCoaches(favoriteRepository);

    requestContact = RequestContact(contactRequestRepository);
    getMyContactRequests = GetMyContactRequests(contactRequestRepository);
    getCoachContactRequests = GetCoachContactRequests(contactRequestRepository);
    resolveContactRequest = ResolveContactRequest(contactRequestRepository);
    cancelContactRequest = CancelContactRequest(contactRequestRepository);

    getCoachDashboardMetrics = GetCoachDashboardMetrics(
      coachAnalyticsRepository,
    );
    recordCoachProfileView = RecordCoachProfileView(coachAnalyticsRepository);
    getInterestedStudents = GetInterestedStudents(
      contactRequests: contactRequestRepository,
      coaches: coachRepository,
      studentProfiles: studentProfileRepository,
      moderation: moderationService,
      distanceLookup:
          distanceLookupOverride ??
          (!_realMode
              ? (studentId, _) => kMockStudentDistancesKm[studentId]
              : (_, _) => null),
    );

    getConversations = GetConversations(chatRepository);
    getConversation = GetConversation(chatRepository);
    findConversationBetween = FindConversationBetween(chatRepository);
    // El adaptador real debe validar mensajes abiertos, moderación y el
    // participante autenticado en la misma operación que crea la conversación.
    openStudentConversation =
        openStudentConversationOverride ??
        ({
          required studentId,
          required coachId,
          inquiredPlanId,
          inquiredPlanTitle,
        }) async {
          if (_realMode) {
            return chatRepository.openDirectConversation(
              studentId: studentId,
              coachId: coachId,
              inquiredPlanId: inquiredPlanId,
              inquiredPlanTitle: inquiredPlanTitle,
            );
          }
          if (chatRepositoryOverride != null) {
            throw UnsupportedError(
              'El adaptador debe abrir la conversación directa.',
            );
          }
          final coach = await getCoachDetail(coachId);
          if (coach == null ||
              !coach.isAvailable ||
              coach.isPaused ||
              !coach.openMessages) {
            throw StateError('Este coach no admite mensajes directos.');
          }
          final blocked = await (
            getBlockedUsers(studentId),
            getBlockedUsers(coach.profileId),
          ).wait;
          if (blocked.$1.contains(coachId) ||
              blocked.$1.contains(coach.profileId) ||
              blocked.$2.contains(studentId)) {
            throw StateError('Esta conversación no está disponible.');
          }
          return (chatRepository as MockChatRepository).openConversation(
            studentId,
            coachId,
            inquiredPlanId: inquiredPlanId,
            inquiredPlanTitle: inquiredPlanTitle,
          );
        };
    openDirectConversation = OpenDirectConversation(chatRepository);
    getConversationSummaries = GetConversationSummaries(chatRepository);
    getChatMessages = GetChatMessages(chatRepository);
    sendChatMessage = SendChatMessage(chatRepository);
    sendChatImageMessage = SendChatImageMessage(chatRepository, mediaStorage);
    markChatMessagesRead = MarkChatMessagesRead(chatRepository);
    watchChatMessages = WatchChatMessages(chatRepository);

    getQuickReplyTemplates = GetQuickReplyTemplates(quickReplyRepository);
    createQuickReplyTemplate = CreateQuickReplyTemplate(quickReplyRepository);
    updateQuickReplyTemplate = UpdateQuickReplyTemplate(quickReplyRepository);
    deleteQuickReplyTemplate = DeleteQuickReplyTemplate(quickReplyRepository);

    getCoachPlans = GetCoachPlans(planRepository);
    getAllCoachPlans = GetAllCoachPlans(planRepository);
    getPlanDetail = GetPlanDetail(planRepository);
    createCoachPlan = CreateCoachPlan(planRepository);
    updateCoachPlan = UpdateCoachPlan(planRepository);
    setPlanActive = SetPlanActive(planRepository);
    setPopularPlan = SetPopularPlan(planRepository);
    reorderCoachPlans = ReorderCoachPlans(planRepository);
    deleteCoachPlan = DeleteCoachPlan(planRepository);

    getCoachReviews = GetCoachReviews(reviewRepository);
    createReview = CreateReview(reviewRepository);
    replyToReview = ReplyToReview(reviewRepository);

    getNotifications = GetNotifications(notificationRepository);
    getUnreadNotificationCount = GetUnreadNotificationCount(
      notificationRepository,
    );
    markNotificationRead = MarkNotificationRead(notificationRepository);

    getActiveAds = GetActiveAds(
      adRepository,
      personalized: personalizedAdInventory,
    );
    trackAdEvent = TrackAdEvent(adRepository);

    reportContent = ReportContent(moderationService);
    blockUser = BlockUser(moderationService);
    unblockUser = UnblockUser(moderationService);
    getBlockedUsers = GetBlockedUsers(moderationService);
    getMutuallyBlockedUsers = GetMutuallyBlockedUsers(moderationService);
    isBlockedBetween = IsBlockedBetween(moderationService);
  }
}
