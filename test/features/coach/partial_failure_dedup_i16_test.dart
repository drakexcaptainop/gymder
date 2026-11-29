import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/chat/chat_use_cases.dart';
import 'package:gymder/application/coach/coach_use_cases.dart';
import 'package:gymder/application/coach_profile/coach_profile_use_cases.dart';
import 'package:gymder/application/moderation/moderation_use_cases.dart';
import 'package:gymder/application/plans/plan_use_cases.dart';
import 'package:gymder/application/quick_replies/quick_reply_use_cases.dart';
import 'package:gymder/application/reviews/review_use_cases.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/domain/auth/app_user.dart';
import 'package:gymder/domain/models/chat_message.dart';
import 'package:gymder/domain/models/conversation.dart';
import 'package:gymder/domain/models/plan.dart';
import 'package:gymder/domain/models/quick_reply_template.dart';
import 'package:gymder/domain/repositories/chat_repository.dart';
import 'package:gymder/domain/repositories/plan_repository.dart';
import 'package:gymder/domain/repositories/quick_reply_repository.dart';
import 'package:gymder/domain/services/media_storage.dart';
import 'package:gymder/features/coach/controllers/coach_profile_controller.dart';
import 'package:gymder/features/messages/controllers/chat_controller.dart';
import 'package:gymder/features/messages/utils/media_picker_helper.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_chat_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_plan_repository.dart';
import 'package:gymder/infrastructure/repositories/mock_quick_reply_repository.dart';
import 'package:gymder/infrastructure/services/mock_media_storage.dart';

import '../../support/fixtures.dart';

class _FailReloadPlanRepo implements PlanRepository {
  final MockPlanRepository _inner = MockPlanRepository();
  bool failNextRead = false;

  @override
  Future<List<Plan>> getAllCoachPlans(String coachId) async {
    if (failNextRead) throw StateError('Error al recargar planes');
    return _inner.getAllCoachPlans(coachId);
  }

  @override
  Future<Plan> createPlan(Plan plan) => _inner.createPlan(plan);
  @override
  Future<void> deleteAllCoachPlans(String coachId) => _inner.deleteAllCoachPlans(coachId);
  @override
  Future<void> deletePlan({required String coachId, required String planId}) =>
      _inner.deletePlan(coachId: coachId, planId: planId);
  @override
  Future<List<Plan>> getCoachPlans(String coachId) => _inner.getCoachPlans(coachId);
  @override
  Future<Plan?> getPlanById(String planId) => _inner.getPlanById(planId);
  @override
  Future<void> reorderPlans({required String coachId, required List<String> orderedPlanIds}) =>
      _inner.reorderPlans(coachId: coachId, orderedPlanIds: orderedPlanIds);
  @override
  Future<Plan> setPlanActive({required String coachId, required String planId, required bool isActive}) =>
      _inner.setPlanActive(coachId: coachId, planId: planId, isActive: isActive);
  @override
  Future<Plan> setPopularPlan({required String coachId, required String planId}) =>
      _inner.setPopularPlan(coachId: coachId, planId: planId);
  @override
  Future<Plan> updatePlan(Plan plan) => _inner.updatePlan(plan);
}

class _FailReloadQuickReplyRepo implements QuickReplyRepository {
  final MockQuickReplyRepository _inner = MockQuickReplyRepository();
  bool failReads = false;

  @override
  Future<List<QuickReplyTemplate>> getTemplates(String coachId) async {
    if (failReads) throw StateError('Error al recargar plantillas');
    return _inner.getTemplates(coachId);
  }

  @override
  Future<QuickReplyTemplate> createTemplate({
    required String coachId,
    required String title,
    required String body,
  }) => _inner.createTemplate(coachId: coachId, title: title, body: body);
  @override
  Future<void> deleteTemplate({required String coachId, required String templateId}) =>
      _inner.deleteTemplate(coachId: coachId, templateId: templateId);
  @override
  Future<void> deleteAllTemplates(String coachId) => _inner.deleteAllTemplates(coachId);
  @override
  Future<QuickReplyTemplate> updateTemplate({
    required String coachId,
    required String templateId,
    required String title,
    required String body,
  }) => _inner.updateTemplate(
    coachId: coachId,
    templateId: templateId,
    title: title,
    body: body,
  );
}

class _FlakySendChatRepo implements ChatRepository {
  final MockChatRepository inner;
  bool failSend = false;

  _FlakySendChatRepo(this.inner);

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String senderId,
    String text = '',
    String? imageUrl,
  }) async {
    if (failSend) throw StateError('Error al enviar mensaje');
    return inner.sendMessage(
      conversationId: conversationId,
      senderId: senderId,
      text: text,
      imageUrl: imageUrl,
    );
  }

  @override
  Future<void> deleteConversationsForCoach(String coachId) => inner.deleteConversationsForCoach(coachId);
  @override
  Future<Conversation?> findConversationBetween({required String studentId, required String coachId}) =>
      inner.findConversationBetween(studentId: studentId, coachId: coachId);
  @override
  Future<Conversation?> getConversation(String conversationId, {String? readerId}) =>
      inner.getConversation(conversationId, readerId: readerId);
  @override
  Future<List<ConversationSummary>> getConversationSummaries(String profileId) =>
      inner.getConversationSummaries(profileId);
  @override
  Future<List<Conversation>> getConversations(String studentId) => inner.getConversations(studentId);
  @override
  Future<List<ChatMessage>> getMessages(String conversationId, {String? readerId}) =>
      inner.getMessages(conversationId, readerId: readerId);
  @override
  Future<int> markMessagesAsRead({required String conversationId, required String readerId}) =>
      inner.markMessagesAsRead(conversationId: conversationId, readerId: readerId);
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
  Stream<List<ChatMessage>> watchMessages(String conversationId, {String? readerId}) =>
      inner.watchMessages(conversationId, readerId: readerId);
}

class _CountingMediaStorage extends MockMediaStorage {
  int uploadCalls = 0;
  int deleteCalls = 0;

  @override
  Future<MediaUploadResult> uploadMedia({
    required String ownerId,
    required String fileName,
    required MediaType mediaType,
    required List<int> bytes,
    String folder = 'general',
  }) {
    uploadCalls++;
    return super.uploadMedia(
      ownerId: ownerId,
      fileName: fileName,
      mediaType: mediaType,
      bytes: bytes,
      folder: folder,
    );
  }

  @override
  Future<void> deleteMedia(String storagePath) {
    deleteCalls++;
    return super.deleteMedia(storagePath);
  }
}

void main() {
  group('I16: aplicar mutaciones localmente sin duplicar y conservar pie/subida en reintento', () {
    test('un fallo al recargar tras crear plan no reporta error ni duplica filas', () async {
      final f = Fixture();
      final planRepo = _FailReloadPlanRepo();
      final prefs = InMemoryAppPreferences();
      final auth = MockAuthRepository(latency: Duration.zero);
      addTearDown(auth.dispose);

      final ctrl = CoachProfileController(
        coachId: carlosCoach,
        coachProfileId: carlosProfile,
        getCoachProfile: GetCoachProfile(f.coachProfiles),
        updateCoachProfile: UpdateCoachProfile(f.coachProfiles),
        reorderCoachGallery: ReorderCoachGallery(f.coachProfiles),
        setCoachPaused: SetCoachPaused(f.coachProfiles),
        setCoachVisibility: SetCoachVisibility(f.coachProfiles),
        submitCoachVerification: SubmitCoachVerification(f.coachProfiles),
        getCoachDetail: GetCoachDetail(f.coaches),
        getAllCoachPlans: GetAllCoachPlans(planRepo),
        createCoachPlan: CreateCoachPlan(planRepo),
        updateCoachPlan: UpdateCoachPlan(planRepo),
        setPlanActive: SetPlanActive(planRepo),
        setPopularPlan: SetPopularPlan(planRepo),
        reorderCoachPlans: ReorderCoachPlans(planRepo),
        deleteCoachPlan: DeleteCoachPlan(planRepo),
        getCoachReviews: GetCoachReviews(f.reviews),
        replyToReview: ReplyToReview(f.reviews),
        mediaStorage: f.mediaStorage,
        pushService: f.push,
        analyticsService: f.analytics,
        authRepository: auth,
        preferences: prefs,
      );
      await ctrl.load();
      final beforeCount = ctrl.plans.length;

      // La lectura posterior falla, pero el guardado debe confirmarse localmente
      planRepo.failNextRead = true;
      final err = await ctrl.savePlan(
        const Plan(
          id: '',
          coachId: carlosCoach,
          title: 'Plan Único Sin Duplicado',
          price: 290,
          currencyCode: 'BOB',
          isActive: true,
        ),
        isNew: true,
      );
      expect(err, isNull);
      expect(ctrl.plans.length, beforeCount + 1);
      expect(
        ctrl.plans.where((p) => p.title == 'Plan Único Sin Duplicado'),
        hasLength(1),
      );
      ctrl.dispose();
    });

    test('plantillas se aplican localmente si falla la recarga y adjunto conserva pie y subida al reintentar', () async {
      final f = Fixture();
      final prefs = InMemoryAppPreferences();
      final quickRepo = _FailReloadQuickReplyRepo();
      final flakyChat = _FlakySendChatRepo(f.chat);
      final countingStorage = _CountingMediaStorage();

      final ctrl = ChatController(
        conversationId: convJorgeCarlos,
        role: UserRole.coach,
        currentProfileId: carlosProfile,
        coachId: carlosCoach,
        getConversation: GetConversation(flakyChat),
        getSummaries: GetConversationSummaries(flakyChat),
        getCoachDetail: GetCoachDetail(f.coaches),
        watchMessages: WatchChatMessages(flakyChat),
        sendChatMessage: SendChatMessage(flakyChat),
        sendChatImageMessage: SendChatImageMessage(flakyChat, countingStorage),
        markMessagesRead: MarkChatMessagesRead(flakyChat),
        getQuickReplies: GetQuickReplyTemplates(quickRepo),
        createQuickReply: CreateQuickReplyTemplate(quickRepo),
        updateQuickReply: UpdateQuickReplyTemplate(quickRepo),
        deleteQuickReply: DeleteQuickReplyTemplate(quickRepo),
        reportContent: ReportContent(f.moderation),
        blockUser: BlockUser(f.moderation),
        getBlockedUsers: GetBlockedUsers(f.moderation),
        preferences: prefs,
      );
      await ctrl.init();

      // 1) Crear plantilla cuando falla el reload siguiente
      quickRepo.failReads = true;
      final created = await ctrl.createQuickReply(
        title: 'Bienvenida',
        body: '¡Bienvenido al equipo!',
      );
      expect(created, isNotNull);
      expect(ctrl.quickReplies.any((q) => q.id == created!.id), isTrue);

      // 2) Enviar imagen con pie cuando falla sendMessage: reintento conserva pie y no re-sube
      flakyChat.failSend = true;
      final sent1 = await ctrl.sendImage(
        const PickedMediaFile(fileName: 'rutina.jpg', bytes: [1, 2, 3]),
        caption: 'Tu plan de esta semana',
      );
      expect(sent1, isFalse);
      expect(countingStorage.uploadCalls, 1);

      flakyChat.failSend = false;
      final sent2 = await ctrl.retryLastSend();
      expect(sent2, isTrue);
      expect(countingStorage.uploadCalls, 1); // reutilizó la subida previa
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(ctrl.messages.last.text, 'Tu plan de esta semana');
      expect(ctrl.messages.last.hasImage, isTrue);

      // 3) Si el usuario descarta un envío fallido de imagen, se limpia la subida huérfana
      flakyChat.failSend = true;
      expect(
        await ctrl.sendImage(
          const PickedMediaFile(fileName: 'huerfana.jpg', bytes: [4, 5]),
        ),
        isFalse,
      );
      ctrl.clearSendError();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(countingStorage.deleteCalls, 1);
      ctrl.dispose();
    });
  });
}
