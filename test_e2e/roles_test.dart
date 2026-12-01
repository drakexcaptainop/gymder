// Recorre los puertos contra el servidor local desechable de
// supabase/tests/e2e_local.sh. Cada paso anota su fallo y continúa.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/domain/models/ad.dart';
import 'package:gymder/domain/models/coach.dart';
import 'package:gymder/domain/models/coach_dashboard.dart';
import 'package:gymder/domain/models/coach_profile.dart';
import 'package:gymder/domain/models/contact_request.dart';
import 'package:gymder/domain/models/plan.dart';
import 'package:gymder/domain/models/student_profile.dart';
import 'package:gymder/domain/models/swipe.dart';
import 'package:gymder/domain/services/analytics_service.dart';
import 'package:gymder/domain/services/consent_service.dart';
import 'package:gymder/domain/services/media_storage.dart';
import 'package:gymder/domain/services/moderation_service.dart';
import 'package:gymder/domain/services/push_notification_service.dart';
import 'package:gymder/infrastructure/auth/supabase_auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final failures = <String>[];

Future<T?> step<T>(String name, Future<T> Function() action) async {
  try {
    return await action().timeout(const Duration(seconds: 30));
  } catch (error) {
    failures.add('$name -> $error');
    return null;
  }
}

Future<void> refused(String name, Future<Object?> Function() action) async {
  try {
    await action().timeout(const Duration(seconds: 30));
    failures.add('$name -> se permitió y debía rechazarse');
  } on StateError {
    // Rechazo esperado.
  } on ArgumentError {
    // Rechazo esperado.
  } catch (error) {
    failures.add('$name -> error sin traducir: $error');
  }
}

void check(String name, bool ok, [Object? got]) {
  if (!ok) failures.add('$name -> valor inesperado: $got');
}

class Actor {
  Actor(this.client)
    : auth = SupabaseAuthRepository(client),
      deps = AppDependencies.supabase(
        client,
        preferences: InMemoryAppPreferences(),
      );
  final SupabaseClient client;
  final SupabaseAuthRepository auth;
  final AppDependencies deps;
  String get id => client.auth.currentUser!.id;

  Future<void> close() async {
    await auth.dispose();
    await client.dispose();
  }
}

Actor anonymous() => Actor(
  SupabaseClient(
    Platform.environment['GYMDER_E2E_URL']!,
    Platform.environment['GYMDER_E2E_ANON_KEY']!,
    authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
  ),
);

Future<Actor> signUp(UserRole role, String name) async {
  final actor = anonymous();
  final random = Random.secure();
  await actor.auth.signUp(
    role: role,
    name: name,
    email: 'local-${random.nextInt(1 << 32)}@example.invalid',
    password: 'local-${random.nextInt(1 << 32)}-Aa!',
  );
  return actor;
}

const png = [137, 80, 78, 71, 13, 10, 26, 10];

void main() {
  // La app siempre tiene un binding; el aviso de bloqueos observa su ciclo de vida.
  WidgetsFlutterBinding.ensureInitialized();
  test('recorrido completo por rol', () async {
    final guest = anonymous();
    final coach = await signUp(UserRole.coach, 'Coach Local');
    final student = await signUp(UserRole.student, 'Alumna Local');
    final other = await signUp(UserRole.student, 'Otro Local');
    addTearDown(() async {
      for (final a in [guest, coach, student, other]) {
        await a.close();
      }
    });

    // --- Visitante sin sesión
    final seeded = await step(
      'visitante: catálogo',
      guest.deps.coachRepository.getDiscoveryCoaches,
    );
    final seed = seeded?.firstOrNull;
    if (seed != null) {
      await step(
        'visitante: planes',
        () => guest.deps.planRepository.getCoachPlans(seed.id),
      );
      await step(
        'visitante: reseñas',
        () => guest.deps.reviewRepository.getCoachReviews(seed.id),
      );
      await step(
        'visitante: vista de perfil',
        () => guest.deps.coachAnalyticsRepository.recordProfileView(
          coachId: seed.id,
        ),
      );
    }
    final ads = await step('visitante: anuncios', guest.deps.adRepository.getActiveAds);
    check('hay anuncios', ads?.isNotEmpty ?? false, ads);
    if (ads != null && ads.isNotEmpty) {
      await step(
        'visitante: evento de anuncio',
        () => guest.deps.adRepository.trackEvent(
          adId: ads.first.id,
          type: AdEventType.impression,
          feedPosition: 7,
        ),
      );
      await step(
        'con sesión sin consentimiento: evento anónimo',
        () => student.deps.adRepository.trackEvent(
          adId: ads.first.id,
          type: AdEventType.click,
        ),
      );
    }
    await step(
      'visitante: analítica anónima',
      () => guest.deps.analyticsService.track(name: AnalyticsEventName.swipe),
    );
    await step(
      'con sesión: analítica anónima',
      () =>
          student.deps.analyticsService.track(name: AnalyticsEventName.swipe),
    );
    await step(
      'analítica propia',
      () => student.deps.analyticsService.track(
        name: AnalyticsEventName.profileViewed,
        userId: student.id,
        properties: {'x': 1},
      ),
    );
    final events = await step(
      'leer analítica',
      student.deps.analyticsService.getTrackedEvents,
    );
    check('eventos propios', events?.isNotEmpty ?? false, events?.length);

    // --- Estudiante: perfil, consentimiento, push
    await step(
      'guardar perfil de estudiante',
      () => student.deps.studentProfileRepository.updateStudentProfile(
        StudentProfile(
          userId: student.id,
          name: 'Alumna Local',
          goals: const ['Fuerza'],
          modality: CoachModality.inPerson,
          city: 'Cochabamba',
          age: 25,
          onboardingCompleted: true,
        ),
      ),
    );
    final profile = await step(
      'leer perfil de estudiante',
      () => student.deps.studentProfileRepository.getStudentProfile(student.id),
    );
    check(
      'perfil persistido',
      profile?.city == 'Cochabamba' &&
          profile?.modality == CoachModality.inPerson,
      profile?.city,
    );
    await step(
      'consentimiento inicial',
      () => student.deps.consentService.getConsent(student.id),
    );
    await step(
      'actualizar consentimiento',
      () => student.deps.consentService.updateConsent(
        userId: student.id,
        dataProcessingAccepted: true,
        personalizedAdsAccepted: true,
        trackingStatus: TrackingAuthorizationStatus.authorized,
        policyVersion: 'v1',
      ),
    );
    check(
      'anuncios personalizados',
      await step(
            'canShowPersonalizedAds',
            () => student.deps.consentService.canShowPersonalizedAds(student.id),
          ) ==
          true,
    );
    await step(
      'borrar consentimiento',
      () => student.deps.consentService.clearConsent(student.id),
    );
    final push = student.deps.pushNotificationService;
    await step(
      'registrar token',
      () => push.registerToken(
        userId: student.id,
        token: 'token-local',
        platform: PushPlatform.android,
      ),
    );
    await step(
      'registrar token repetido',
      () => push.registerToken(
        userId: student.id,
        token: 'token-local',
        platform: PushPlatform.android,
      ),
    );
    check(
      'token leído',
      await step('leer token', () => push.getRegisteredToken(student.id)) ==
          'token-local',
    );
    await step(
      'quitar token',
      () => push.unregisterToken(userId: student.id, token: 'token-local'),
    );

    // --- Coach: ficha, galería, planes
    final profiles = coach.deps.coachProfileRepository;
    final coachId = await step(
      'crear ficha',
      () => profiles.ensureCoachProfile(
        profileId: coach.id,
        displayName: 'Coach Local',
        city: 'Cochabamba',
      ),
    );
    if (coachId == null) {
      fail(failures.join('\n'));
    }
    check(
      'ensure es idempotente',
      await step(
            'repetir ensure',
            () => profiles.ensureCoachProfile(
              profileId: coach.id,
              displayName: 'Coach Local',
            ),
          ) ==
          coachId,
    );
    check(
      'id por perfil',
      await step(
            'getCoachIdForProfile',
            () => profiles.getCoachIdForProfile(coach.id),
          ) ==
          coachId,
    );
    final changes = <String>[];
    final changeSub = profiles.onProfileChanged.listen(
      changes.add,
      onError: (Object e) => failures.add('onProfileChanged -> $e'),
    );
    await Future<void>.delayed(const Duration(seconds: 6));

    final photos = <String>[];
    for (var i = 0; i < 3; i++) {
      final upload = await step(
        'subir foto $i',
        () => coach.deps.mediaStorage.uploadMedia(
          ownerId: coach.id,
          fileName: 'foto$i.png',
          mediaType: MediaType.image,
          bytes: png,
          folder: 'coach-gallery',
        ),
      );
      if (upload != null) photos.add(upload.url);
    }
    var ficha = await step<CoachProfile?>('leer ficha', () => profiles.getCoachProfile(coachId));
    if (ficha != null) {
      await step(
        'actualizar ficha',
        () => profiles.updateCoachProfile(
          ficha!.copyWith(
            bio: 'Entrenamiento de fuerza para principiantes en Cochabamba.',
            specialties: ['Fuerza'],
            certifications: const [
              CoachCertification(name: 'NSCA', institution: 'NSCA', year: 2022),
            ],
            experienceYears: 4,
            city: 'Cochabamba',
            zone: 'Centro',
            schedule: 'Mañanas',
            startingPrice: 200,
            gallery: photos,
            openMessages: false,
          ),
        ),
      );
    }
    ficha = await step<CoachProfile?>('releer ficha', () => profiles.getCoachProfile(coachId));
    check('galería guardada', ficha?.gallery.length == 3, ficha?.gallery);
    check(
      'certificación guardada',
      ficha?.certifications.length == 1,
      ficha?.certifications.length,
    );
    if (photos.length == 3) {
      final reordered = await step(
        'reordenar galería',
        () => profiles.reorderGallery(
          coachId: coachId,
          orderedUrls: photos.reversed.toList(),
        ),
      );
      check('orden de galería', reordered?.gallery.first == photos.last);
    }
    await step(
      'hacer visible',
      () => profiles.setVisibility(coachId: coachId, visible: true),
    );
    await step(
      'pausar',
      () => profiles.setPaused(coachId: coachId, isPaused: true),
    );
    await step(
      'reanudar',
      () => profiles.setPaused(coachId: coachId, isPaused: false),
    );
    await step('completitud', () => profiles.getProfileCompletion(coachId));
    final docs = <String>[];
    for (final name in ['id.pdf', 'cert.pdf']) {
      final upload = await step(
        'subir documento $name',
        () => coach.deps.mediaStorage.uploadMedia(
          ownerId: coach.id,
          fileName: name,
          mediaType: MediaType.document,
          bytes: '%PDF-1.4'.codeUnits,
          folder: 'verification-docs',
        ),
      );
      if (upload != null) docs.add(upload.url);
    }
    if (docs.length == 2) {
      final sent = await step(
        'enviar verificación',
        () => profiles.submitVerification(
          coachId: coachId,
          idDocumentUrl: docs[0],
          certificationDocumentUrl: docs[1],
        ),
      );
      check(
        'verificación pendiente',
        sent?.verificationStatus == VerificationStatus.inReview,
        sent?.verificationStatus,
      );
    }
    await refused(
      'otra persona edita la ficha',
      () => student.deps.coachProfileRepository.setPaused(
        coachId: coachId,
        isPaused: true,
      ),
    );
    await Future<void>.delayed(const Duration(seconds: 3));
    check('onProfileChanged avisa', changes.contains(coachId), changes);
    await changeSub.cancel();

    final plans = coach.deps.planRepository;
    Plan draft(int i) => Plan(
      id: '',
      coachId: coachId,
      title: 'Plan $i',
      price: 100.0 + i,
      currencyCode: 'BOB',
      includes: const ['Rutina'],
      sortOrder: i,
    );
    final created = <Plan>[];
    for (var i = 0; i < 5; i++) {
      final plan = await step('crear plan $i', () => plans.createPlan(draft(i)));
      if (plan != null) created.add(plan);
    }
    await refused('sexto plan activo', () => plans.createPlan(draft(5)));
    if (created.length == 5) {
      await step(
        'editar plan',
        () => plans.updatePlan(created[0].copyWith(title: 'Plan editado')),
      );
      await step(
        'plan popular',
        () => plans.setPopularPlan(coachId: coachId, planId: created[0].id),
      );
      await step(
        'cambiar popular',
        () => plans.setPopularPlan(coachId: coachId, planId: created[1].id),
      );
      await step(
        'desactivar plan',
        () => plans.setPlanActive(
          coachId: coachId,
          planId: created[4].id,
          isActive: false,
        ),
      );
      await step(
        'reordenar planes',
        () => plans.reorderPlans(
          coachId: coachId,
          orderedPlanIds: created.reversed.map((p) => p.id).toList(),
        ),
      );
      await step('leer plan', () => plans.getPlanById(created[0].id));
      final all = await step('todos los planes', () => plans.getAllCoachPlans(coachId));
      final active = await step('planes activos', () => plans.getCoachPlans(coachId));
      check('5 planes en total', all?.length == 5, all?.length);
      check('4 activos', active?.length == 4, active?.length);
      check('un solo popular', all?.where((p) => p.isPopular).length == 1);
      await step(
        'borrar plan',
        () => plans.deletePlan(coachId: coachId, planId: created[4].id),
      );
    }
    await refused(
      'plan en ficha ajena',
      () => student.deps.planRepository.createPlan(draft(9)),
    );

    final replies = coach.deps.quickReplyRepository;
    final reply = await step(
      'crear respuesta rápida',
      () => replies.createTemplate(coachId: coachId, title: 'Hola', body: 'Hola'),
    );
    if (reply != null) {
      await step(
        'editar respuesta rápida',
        () => replies.updateTemplate(
          coachId: coachId,
          templateId: reply.id,
          title: 'Saludo',
          body: 'Buenas',
        ),
      );
      await step('listar respuestas', () => replies.getTemplates(coachId));
      await step(
        'borrar respuesta',
        () => replies.deleteTemplate(coachId: coachId, templateId: reply.id),
      );
    }
    await step('borrar todas las respuestas', () => replies.deleteAllTemplates(coachId));

    // --- Contacto, chat, reseñas
    await refused(
      'chat directo con mensajes cerrados',
      () => student.deps.chatRepository.openDirectConversation(
        studentId: student.id,
        coachId: coachId,
      ),
    );
    await refused(
      'reseña sin solicitud aceptada',
      () => student.deps.reviewRepository.createReview(
        studentId: student.id,
        coachId: coachId,
        rating: 5,
      ),
    );
    final listed = await step(
      'estudiante ve al coach',
      () => student.deps.coachRepository.getCoachById(coachId),
    );
    check('coach visible', listed != null && listed.photos.length == 3);
    final conversationEvents = <String>[];
    final conversationSub = coach.deps.chatRepository.onConversationsChanged
        .listen(
          conversationEvents.add,
          onError: (Object e) => failures.add('onConversationsChanged -> $e'),
        );
    await Future<void>.delayed(const Duration(seconds: 5));

    final contacts = student.deps.contactRequestRepository;
    final request = await step(
      'crear solicitud con super interés',
      () => contacts.createRequest(
        studentId: student.id,
        coachId: coachId,
        message: 'Quiero entrenar',
        isSuperInterest: true,
        inquiredPlanId: created.firstOrNull?.id,
        inquiredPlanTitle: 'Plan editado',
        studentGoal: 'Fuerza',
      ),
    );
    await step(
      'solicitudes del estudiante',
      () => contacts.getStudentRequests(student.id),
    );
    final incoming = await step(
      'solicitudes del coach',
      () => coach.deps.contactRequestRepository.getCoachRequests(coachId),
    );
    check('el coach la ve', incoming?.length == 1, incoming?.length);
    check(
      'nombre del estudiante',
      incoming?.firstOrNull?.studentName == 'Alumna Local',
      incoming?.firstOrNull?.studentName,
    );
    await step(
      'interesados',
      () => coach.deps.getInterestedStudents(coachId: coachId),
    );
    final notes = await step(
      'notificaciones del coach',
      () => coach.deps.notificationRepository.getNotifications(coach.id),
    );
    check('aviso de solicitud', notes?.isNotEmpty ?? false, notes?.length);
    await step(
      'sin leer',
      () => coach.deps.notificationRepository.getUnreadCount(coach.id),
    );
    if (notes != null && notes.isNotEmpty) {
      await step(
        'marcar leída',
        () => coach.deps.notificationRepository.markAsRead(notes.first.id),
      );
    }
    if (request != null) {
      await refused(
        'el estudiante acepta su propia solicitud',
        () => contacts.resolveRequest(
          requestId: request.id,
          coachId: coachId,
          status: ContactRequestStatus.accepted,
        ),
      );
      final accepted = await step(
        'aceptar',
        () => coach.deps.contactRequestRepository.resolveRequest(
          requestId: request.id,
          coachId: coachId,
          status: ContactRequestStatus.accepted,
        ),
      );
      check('conversación creada', accepted?.conversationId != null);
    }
    final conversation = await step(
      'coach busca la conversación',
      () => coach.deps.chatRepository.findConversationBetween(
        studentId: student.id,
        coachId: coachId,
      ),
    );
    await Future<void>.delayed(const Duration(seconds: 3));
    check(
      'onConversationsChanged avisa',
      conversationEvents.contains(conversation?.id),
      conversationEvents,
    );
    await conversationSub.cancel();
    if (conversation != null) {
      final image = await step(
        'subir imagen de chat',
        () => student.deps.mediaStorage.uploadMedia(
          ownerId: student.id,
          fileName: 'chat.png',
          mediaType: MediaType.image,
          bytes: png,
          folder: 'chat-media',
        ),
      );
      await step(
        'enviar imagen',
        () => student.deps.chatRepository.sendMessage(
          conversationId: conversation.id,
          senderId: student.id,
          imageUrl: image?.url,
        ),
      );
      final received = await step(
        'coach lee la imagen',
        () => coach.deps.chatRepository.getMessages(
          conversation.id,
          readerId: coach.id,
        ),
      );
      final url = received?.lastOrNull?.imageUrl;
      check('URL firmada', url != null && url.contains('/object/sign/'), url);
      if (url != null) {
        await step('descargar imagen firmada', () async {
          final http = HttpClient();
          final response = await (await http.getUrl(Uri.parse(url))).close();
          await response.drain<void>();
          http.close();
          check('imagen accesible', response.statusCode == 200, response.statusCode);
        });
      }
      check(
        'marcar leídos',
        await step(
              'markMessagesAsRead',
              () => coach.deps.chatRepository.markMessagesAsRead(
                conversationId: conversation.id,
                readerId: coach.id,
              ),
            ) ==
            1,
      );
      final inbox = await step(
        'bandeja del coach',
        () => coach.deps.chatRepository.getConversationSummaries(coach.id),
      );
      check('bandeja', inbox?.firstOrNull?.otherDisplayName == 'Alumna Local');
      await refused(
        'un tercero lee el chat',
        () => other.deps.chatRepository.getMessages(
          conversation.id,
          readerId: other.id,
        ),
      );
      await step(
        'reportar conversación',
        () => student.deps.moderationService.reportContent(
          reporterId: student.id,
          targetId: conversation.id,
          targetType: ReportTargetType.conversation,
          reason: ReportReason.spam,
        ),
      );
    }
    final review = await step(
      'crear reseña',
      () => student.deps.reviewRepository.createReview(
        studentId: student.id,
        coachId: coachId,
        rating: 4,
        comment: 'Muy bien',
      ),
    );
    await refused(
      'reseña duplicada',
      () => student.deps.reviewRepository.createReview(
        studentId: student.id,
        coachId: coachId,
        rating: 5,
      ),
    );
    if (review != null) {
      await step(
        'responder reseña',
        () => coach.deps.reviewRepository.replyToReview(
          reviewId: review.id,
          coachId: coachId,
          reply: 'Gracias',
        ),
      );
    }
    final reviews = await step(
      'leer reseñas',
      () => guest.deps.reviewRepository.getCoachReviews(coachId),
    );
    check('visitante ve la reseña', reviews?.length == 1, reviews?.length);

    final pending = await step(
      'segunda solicitud',
      () => other.deps.contactRequestRepository.createRequest(
        studentId: other.id,
        coachId: coachId,
      ),
    );
    if (pending != null) {
      final cancelled = await step(
        'cancelar solicitud',
        () => other.deps.contactRequestRepository.cancelRequest(pending.id),
      );
      check('cancelada', cancelled?.status == ContactRequestStatus.cancelled);
    }
    await step(
      'swipe like',
      () => other.deps.recordSwipe(
        studentId: other.id,
        coachId: coachId,
        type: SwipeType.like,
        sessionId: 'e2e',
      ),
    );
    await step(
      'feed del estudiante',
      () => other.deps.getDiscoveryFeed(studentId: other.id, sessionId: 'e2e'),
    );

    await step(
      'vista de perfil con sesión',
      () => student.deps.coachAnalyticsRepository.recordProfileView(
        coachId: coachId,
        viewerId: student.id,
      ),
    );
    for (final range in DashboardRange.values) {
      await step(
        'métricas ${range.name}',
        () => coach.deps.coachAnalyticsRepository.getDashboardMetrics(
          coachId: coachId,
          range: range,
        ),
      );
    }
    await refused(
      'métricas ajenas',
      () => student.deps.coachAnalyticsRepository.getDashboardMetrics(
        coachId: coachId,
        range: DashboardRange.days7,
      ),
    );

    // --- Bloqueo en ambas direcciones
    final moderation = student.deps.moderationService;
    var blockEvents = 0;
    final blockSub = moderation.onBlocksChanged.listen((_) => blockEvents++);
    await step(
      'bloquear coach por su ficha',
      () => moderation.blockUser(blockerId: student.id, blockedUserId: coachId),
    );
    await Future<void>.delayed(const Duration(seconds: 1));
    check('onBlocksChanged avisa', blockEvents > 0, blockEvents);
    check(
      'mis bloqueados',
      (await step('lista', () => moderation.getBlockedUserIds(student.id)))
              ?.contains(coach.id) ??
          false,
    );
    check(
      'bloqueo visto por el coach',
      (await step(
                'mutuos',
                () => coach.deps.moderationService.getMutuallyBlockedUserIds(
                  coach.id,
                ),
              ))
              ?.contains(student.id) ??
          false,
    );
    check(
      'isBlocked',
      await step(
            'isBlocked',
            () => moderation.isBlocked(
              blockerId: student.id,
              targetUserId: coachId,
            ),
          ) ==
          true,
    );
    check(
      'isBlockedBetween',
      await step(
            'isBlockedBetween',
            () => coach.deps.moderationService.isBlockedBetween(
              userA: coach.id,
              userB: student.id,
            ),
          ) ==
          true,
    );
    final hidden = await step(
      'catálogo tras bloquear',
      student.deps.coachRepository.getDiscoveryCoaches,
    );
    check('coach oculto', !(hidden?.any((c) => c.id == coachId) ?? true));
    if (conversation != null) {
      await refused(
        'mensaje a quien bloqueó',
        () => coach.deps.chatRepository.sendMessage(
          conversationId: conversation.id,
          senderId: coach.id,
          text: 'hola',
        ),
      );
    }
    await step(
      'desbloquear',
      () => moderation.unblockUser(blockerId: student.id, blockedUserId: coachId),
    );
    await step('mis reportes', () => moderation.getReportsByUser(student.id));
    await blockSub.cancel();

    // --- Limpieza de la cuenta de coach
    await step(
      'borrar solicitudes',
      () => coach.deps.contactRequestRepository.deleteRequestsForCoach(coachId),
    );
    await step(
      'borrar conversaciones',
      () => coach.deps.chatRepository.deleteConversationsForCoach(coachId),
    );
    await step('borrar planes', () => plans.deleteAllCoachPlans(coachId));
    await step('borrar ficha', () => profiles.deleteCoachProfile(coachId));
    if (photos.isNotEmpty) {
      await step(
        'borrar foto',
        () => coach.deps.mediaStorage.deleteMedia(
          'coach-gallery/${photos.first.split('/coach-gallery/').last}',
        ),
      );
    }

    expect(failures, isEmpty, reason: failures.join('\n'));
  }, timeout: const Timeout(Duration(minutes: 8)));
}
