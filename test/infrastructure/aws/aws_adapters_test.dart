import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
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
import 'package:gymder/domain/services/moderation_service.dart';
import 'package:gymder/domain/services/push_notification_service.dart';
import 'package:gymder/infrastructure/aws/aws_ad_repository.dart';
import 'package:gymder/infrastructure/aws/aws_analytics_service.dart';
import 'package:gymder/infrastructure/aws/aws_api_client.dart';
import 'package:gymder/infrastructure/aws/aws_chat_repository.dart';
import 'package:gymder/infrastructure/aws/aws_coach_analytics_repository.dart';
import 'package:gymder/infrastructure/aws/aws_coach_profile_repository.dart';
import 'package:gymder/infrastructure/aws/aws_coach_repository.dart';
import 'package:gymder/infrastructure/aws/aws_config.dart';
import 'package:gymder/infrastructure/aws/aws_consent_service.dart';
import 'package:gymder/infrastructure/aws/aws_contact_request_repository.dart';
import 'package:gymder/infrastructure/aws/aws_favorite_repository.dart';
import 'package:gymder/infrastructure/aws/aws_media_storage.dart';
import 'package:gymder/infrastructure/aws/aws_moderation_service.dart';
import 'package:gymder/infrastructure/aws/aws_notification_repository.dart';
import 'package:gymder/infrastructure/aws/aws_plan_repository.dart';
import 'package:gymder/infrastructure/aws/aws_push_notification_service.dart';
import 'package:gymder/infrastructure/aws/aws_quick_reply_repository.dart';
import 'package:gymder/infrastructure/aws/aws_review_repository.dart';
import 'package:gymder/infrastructure/aws/aws_student_profile_repository.dart';
import 'package:gymder/infrastructure/aws/aws_swipe_repository.dart';
import 'package:http/testing.dart';

class _Api extends AwsApiClient {
  _Api(this.handler, {this.actor = 'persona'})
    : super(
        apiUrl: 'https://api.example.test',
        httpClient: MockClient((_) async => fail('Solicitud HTTP inesperada.')),
      );
  final String? actor;
  final Object? Function(String path, AwsJson args) handler;

  @override
  Future<String?> get currentUserId async => actor;

  @override
  Future<Object?> call(
    String port,
    String method, [
    AwsJson arguments = const {},
  ]) async => handler('$port/$method', arguments);
}

const _now = '2026-11-30T12:00:00Z';
const _coach = {'id': 'coach', 'profileId': 'persona', 'name': 'Ángela'};

_Api _reply(String path, Object? value, [AwsJson? body]) => _Api((route, args) {
  expect(route, path);
  if (body != null) expect(args, body);
  return value;
});

void main() {
  test(
    'catálogo público interpreta certificaciones y precios numéricos',
    () async {
      final api = _Api((route, body) {
        expect(route, 'coaches/getCoachById');
        expect(body, {'id': 'coach'});
        return {
          ..._coach,
          'modality': 'inPerson',
          'startingPrice': 12,
          'certifications': [
            {'name': 'Diploma', 'institution': 'Club', 'year': 2024},
          ],
        };
      }, actor: null);
      final coach = await AwsCoachRepository(api).getCoachById('coach');
      expect(coach?.profileId, 'persona');
      expect(coach?.name, 'Ángela');
      expect(coach?.modality, CoachModality.inPerson);
      expect(coach?.startingPrice, 12.0);
      expect(coach?.certifications.single.year, 2024);
    },
  );

  test(
    'perfil de coach escribe el modelo y valida la identidad profesional',
    () async {
      final api = _Api((route, body) {
        expect(route, 'coach-profile/updateCoachProfile');
        final profile = body['profile'] as AwsJson;
        expect(profile['profileId'], 'persona');
        expect(profile['publicName'], 'Ángela');
        expect(profile['modality'], 'hybrid');
        return {...profile, 'verificationStatus': 'inReview'};
      });
      final repo = AwsCoachProfileRepository(api);
      final profile = await repo.updateCoachProfile(
        const CoachProfile(
          coachId: 'coach',
          profileId: 'persona',
          publicName: ' Ángela ',
          modality: CoachModality.hybrid,
        ),
      );
      expect(profile.verificationStatus, VerificationStatus.inReview);
      await expectLater(
        repo.ensureCoachProfile(profileId: 'otra', displayName: 'Ana'),
        throwsStateError,
      );
      await expectLater(
        repo.reorderGallery(
          coachId: 'coach',
          orderedUrls: List.filled(7, 'foto'),
        ),
        throwsArgumentError,
      );
    },
  );

  test(
    'perfil de estudiante conserva su identidad y convierte el presupuesto',
    () async {
      final repo = AwsStudentProfileRepository(
        _Api((route, body) {
          expect(route, 'student-profile/updateStudentProfile');
          final profile = body['profile'] as AwsJson;
          expect(profile['userId'], 'persona');
          expect(profile['name'], 'Ana');
          return {...profile, 'budgetMax': 250, 'level': 'advanced'};
        }),
      );
      final result = await repo.updateStudentProfile(
        const StudentProfile(userId: 'persona', name: ' Ana '),
      );
      expect(result.budgetMax, 250.0);
      expect(result.level, StudentLevel.advanced);
      await expectLater(
        repo.updateStudentProfile(const StudentProfile(userId: 'otra')),
        throwsStateError,
      );
      await expectLater(
        repo.updateStudentProfile(
          const StudentProfile(userId: 'persona', age: 12),
        ),
        throwsArgumentError,
      );
    },
  );

  test(
    'planes escriben enums y conservan el ID devuelto por el servidor',
    () async {
      final repo = AwsPlanRepository(
        _Api((route, body) {
          expect(route, 'plans/createPlan');
          final plan = body['plan'] as AwsJson;
          expect(plan['title'], 'Inicio');
          expect(plan['tier'], 'plus');
          return {...plan, 'id': 'definitivo'};
        }),
      );
      const plan = Plan(
        id: '',
        coachId: 'coach',
        title: ' Inicio ',
        price: 50,
        currencyCode: 'BOB',
        tier: PlanTier.plus,
      );
      expect((await repo.createPlan(plan)).id, 'definitivo');
      await expectLater(
        repo.createPlan(plan.copyWith(price: -1)),
        throwsArgumentError,
      );
    },
  );

  test(
    'favoritos conserva el perfil de cada coach y evita suplantación',
    () async {
      final repo = AwsFavoriteRepository(
        _reply(
          'favorites/getFavoriteCoaches',
          [_coach],
          {'studentId': 'persona'},
        ),
      );
      expect(
        (await repo.getFavoriteCoaches('persona')).single.profileId,
        'persona',
      );
      await expectLater(repo.getFavoriteCoaches('otra'), throwsStateError);
    },
  );

  test(
    'solicitudes mapean estado y marcas de tiempo con el contrato actual',
    () async {
      final repo = AwsContactRequestRepository(
        _reply(
          'contact-requests/createRequest',
          {
            'id': 'solicitud',
            'studentId': 'persona',
            'coachId': 'coach',
            'status': 'pending',
            'createdAt': _now,
          },
          {
            'studentId': 'persona',
            'coachId': 'coach',
            'message': 'Hola',
            'inquiredPlanId': null,
            'inquiredPlanTitle': null,
            'studentGoal': null,
          },
        ),
      );
      final result = await repo.createRequest(
        studentId: 'persona',
        coachId: 'coach',
        message: ' Hola ',
      );
      expect(result.status, ContactRequestStatus.pending);
      expect(result.createdAt.isUtc, isTrue);
      await expectLater(
        repo.resolveRequest(
          requestId: 'solicitud',
          coachId: 'coach',
          status: ContactRequestStatus.cancelled,
        ),
        throwsArgumentError,
      );
    },
  );

  test(
    'chat admite adjuntos privados propios y conserva el mensaje devuelto',
    () async {
      const privateUrl = 'storage://chat-media/chat/persona/foto.jpg';
      const displayUrl = 'https://media.example.test/chat/foto.jpg?firma=1';
      final repo = AwsChatRepository(
        _reply(
          'chat/sendMessage',
          {
            'id': 'mensaje',
            'conversationId': 'conversacion',
            'senderId': 'persona',
            'text': 'Hola',
            'imageUrl': displayUrl,
            'sentAt': _now,
          },
          {
            'conversationId': 'conversacion',
            'senderId': 'persona',
            'text': 'Hola',
            'imageUrl': privateUrl,
          },
        ),
      );
      final message = await repo.sendMessage(
        conversationId: 'conversacion',
        senderId: 'persona',
        text: ' Hola ',
        imageUrl: privateUrl,
      );
      expect(message.imageUrl, displayUrl);
      expect(message.sentAt.isUtc, isTrue);
      await expectLater(
        repo.sendMessage(
          conversationId: 'conversacion',
          senderId: 'persona',
          imageUrl: privateUrl.replaceFirst('persona', 'otra'),
        ),
        throwsArgumentError,
      );
      await expectLater(
        repo.getMessages('conversacion', readerId: 'otra'),
        throwsStateError,
      );
    },
  );

  test(
    'coach puede buscar una conversación con otro perfil de estudiante',
    () async {
      final repo = AwsChatRepository(
        _reply(
          'chat/findConversationBetween',
          {
            'id': 'conversacion',
            'studentId': 'estudiante',
            'coachId': 'coach',
            'createdAt': _now,
          },
          {'studentId': 'estudiante', 'coachId': 'coach'},
        ),
      );
      final result = await repo.findConversationBetween(
        studentId: 'estudiante',
        coachId: 'coach',
      );
      expect(result?.id, 'conversacion');
    },
  );

  testWidgets('chat reemite el snapshot si se recupera de un fallo', (
    tester,
  ) async {
    var calls = 0;
    final repo = AwsChatRepository(
      _Api((route, body) {
        expectSync(route, 'chat/watchMessages');
        expectSync(body, {
          'conversationId': 'conversacion',
          'readerId': 'persona',
        });
        calls++;
        if (calls == 3) throw const AwsApiException('network', 'Sin conexión');
        return [
          {
            'id': 'mensaje',
            'conversationId': 'conversacion',
            'senderId': 'persona',
            'text': 'Hola',
            'imageUrl': 'https://s3.example.test/foto?X-Amz-Signature=$calls',
            'sentAt': _now,
          },
        ];
      }),
    );
    final snapshots = <String>[];
    final errors = <Object>[];
    final subscription = repo
        .watchMessages('conversacion', readerId: 'persona')
        .listen(
          (messages) => snapshots.add(messages.single.id),
          onError: errors.add,
        );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(errors, isEmpty);
    expect(calls, 2);
    expect(snapshots, ['mensaje']);
    await tester.pump(const Duration(seconds: 3));
    expect(errors, hasLength(1));
    await tester.pump(const Duration(seconds: 3));
    expect(snapshots, ['mensaje', 'mensaje']);
    unawaited(subscription.cancel());
    await tester.pump(const Duration(seconds: 6));
    expect(calls, 4);
  });

  test(
    'reseñas conservan la respuesta y rechazan calificaciones inválidas',
    () async {
      final repo = AwsReviewRepository(
        _reply(
          'reviews/createReview',
          {
            'id': 'resena',
            'coachId': 'coach',
            'studentId': 'persona',
            'studentName': 'Ana',
            'rating': 5,
            'coachReply': 'Gracias',
            'createdAt': _now,
            'repliedAt': _now,
          },
          {
            'studentId': 'persona',
            'coachId': 'coach',
            'rating': 5,
            'comment': null,
          },
        ),
      );
      final review = await repo.createReview(
        studentId: 'persona',
        coachId: 'coach',
        rating: 5,
      );
      expect(review.coachReply, 'Gracias');
      expect(review.repliedAt, DateTime.parse(_now));
      await expectLater(
        repo.createReview(studentId: 'persona', coachId: 'coach', rating: 6),
        throwsArgumentError,
      );
    },
  );

  test('plantillas normalizan título y cuerpo y limitan caracteres', () async {
    final repo = AwsQuickReplyRepository(
      _reply(
        'quick-replies/createTemplate',
        {
          'id': 'plantilla',
          'coachId': 'coach',
          'title': 'Hola',
          'body': 'Mensaje',
          'sortOrder': 2,
          'createdAt': _now,
          'updatedAt': _now,
        },
        {'coachId': 'coach', 'title': 'Hola', 'body': 'Mensaje'},
      ),
    );
    final template = await repo.createTemplate(
      coachId: 'coach',
      title: ' Hola ',
      body: ' Mensaje ',
    );
    expect(template.sortOrder, 2);
    expect(template.updatedAt.isUtc, isTrue);
    await expectLater(
      repo.createTemplate(coachId: 'coach', title: '', body: 'Mensaje'),
      throwsArgumentError,
    );
  });

  test('notificaciones mapean identificador, lectura y actor', () async {
    final repo = AwsNotificationRepository(
      _reply(
        'notifications/getNotifications',
        [
          {
            'id': 'aviso',
            'recipientId': 'persona',
            'type': 'contactRequestCreated',
            'contactRequestId': 'solicitud',
            'createdAt': _now,
            'readAt': null,
          },
        ],
        {'recipientId': 'persona'},
      ),
    );
    final notification = (await repo.getNotifications('persona')).single;
    expect(notification.contactRequestId, 'solicitud');
    expect(notification.readAt, isNull);
    await expectLater(repo.getNotifications('otra'), throwsStateError);
  });

  test('anuncios leen vigencia y admiten eventos anónimos', () async {
    final ads = AwsAdRepository(
      _reply('ads/getActiveAds', [
        {
          'id': 'anuncio',
          'advertiserName': 'Club',
          'title': 'Prueba',
          'destinationUrl': 'https://example.test',
          'mediaType': 'video',
          'startsAt': _now,
          'videoDurationSeconds': 15,
        },
      ]),
    );
    final ad = (await ads.getActiveAds()).single;
    expect(ad.startsAt?.isUtc, isTrue);
    expect(ad.mediaType, AdMediaType.video);
    final tracker = AwsAdRepository(
      _reply('ads/trackEvent', null, {
        'adId': ad.id,
        'profileId': null,
        'type': 'impression',
        'viewedSeconds': null,
        'feedPosition': null,
      }),
    );
    await tracker.trackEvent(adId: ad.id, type: AdEventType.impression);
    await expectLater(
      tracker.trackEvent(
        adId: ad.id,
        profileId: 'otra',
        type: AdEventType.click,
      ),
      throwsStateError,
    );
  });

  test(
    'swipes envían favorite y reconstruyen los límites sin super interés',
    () async {
      final type = SwipeType.values.firstWhere(
        (type) => type.name == 'favorite' || type.name == 'like',
      );
      final repo = AwsSwipeRepository(
        _Api((route, body) {
          expect(route, 'swipes/recordSwipe');
          expect(body['type'], 'favorite');
          return {
            'swipe': {
              'id': 'swipe',
              'studentId': 'persona',
              'coachId': 'coach',
              'type': 'favorite',
              'sessionId': 'sesion',
              'createdAt': _now,
            },
            'limits': {'undosUsedInSession': 0, 'hasUndoableSwipe': true},
            'isMatch': false,
          };
        }),
      );
      final result = await repo.recordSwipe(
        studentId: 'persona',
        coachId: 'coach',
        type: type,
        sessionId: 'sesion',
      );
      expect(result.swipe.type, type);
      expect(result.limits.canUndo, isTrue);
      await expectLater(
        repo.recordSwipe(
          studentId: 'otra',
          coachId: 'coach',
          type: type,
          sessionId: 'sesion',
        ),
        throwsStateError,
      );
    },
  );

  test('métricas asignan favoritos recibidos y serie diaria UTC', () async {
    const metric = {'currentValue': 5, 'previousValue': 3};
    final repo = AwsCoachAnalyticsRepository(
      _reply(
        'coach-analytics/getDashboardMetrics',
        {
          'range': 'days7',
          'profileViews': metric,
          'favoritesReceived': metric,
          'matches': metric,
          'planInquiries': metric,
          'dailyFavorites': [
            {'date': _now, 'count': 2},
          ],
        },
        {'coachId': 'coach', 'range': 'days7'},
      ),
    );
    final metrics = await repo.getDashboardMetrics(
      coachId: 'coach',
      range: DashboardRange.days7,
    );
    expect(metrics.interestsReceived.currentValue, 5);
    expect(metrics.dailyInterest.single.count, 2);
    expect(metrics.dailyInterest.single.date.isUtc, isTrue);
    await expectLater(
      repo.recordProfileView(coachId: 'coach', viewerId: 'otra'),
      throwsStateError,
    );
  });

  test('moderación serializa enums y transmite errores de negocio', () async {
    final repo = AwsModerationService(
      _Api((route, body) {
        if (route == 'moderation/getMutuallyBlockedUserIds') {
          return ['otra', 'otra'];
        }
        expect(route, 'moderation/reportContent');
        expect(body['targetType'], 'studentProfile');
        expect(body['details'], 'Detalle');
        return {...body, 'id': 'reporte', 'createdAt': _now};
      }),
    );
    final result = await repo.reportContent(
      reporterId: 'persona',
      targetId: 'otra',
      targetType: ReportTargetType.studentProfile,
      reason: ReportReason.spam,
      details: ' Detalle ',
    );
    expect(result.reason, ReportReason.spam);
    expect(await repo.getMutuallyBlockedUserIds('persona'), {'otra'});
    await expectLater(
      repo.blockUser(blockerId: 'persona', blockedUserId: 'persona'),
      throwsArgumentError,
    );
    final errorRepo = AwsModerationService(
      _Api((_, _) => throw StateError('Bloqueo inválido')),
    );
    await expectLater(
      errorRepo.blockUser(blockerId: 'persona', blockedUserId: 'otra'),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'mensaje',
          'Bloqueo inválido',
        ),
      ),
    );
  });

  test(
    'consentimiento conserva el enum de ATT y valida al propietario',
    () async {
      final repo = AwsConsentService(
        _reply(
          'consent/getConsent',
          {
            'userId': 'persona',
            'dataProcessingAccepted': true,
            'personalizedAdsAccepted': true,
            'trackingStatus': 'denied',
            'policyVersion': '1',
            'updatedAt': _now,
          },
          {'userId': 'persona'},
        ),
      );
      final consent = await repo.getConsent('persona');
      expect(consent.trackingStatus, TrackingAuthorizationStatus.denied);
      expect(consent.canServePersonalizedAds, isFalse);
      await expectLater(repo.clearConsent('otra'), throwsStateError);
    },
  );

  test('analítica conserva propiedades JSON y fecha UTC', () async {
    final analytics = AwsAnalyticsService(
      _reply('analytics/getTrackedEvents', [
        {
          'name': 'signUp',
          'userId': 'persona',
          'properties': {'role': 'coach'},
          'timestamp': _now,
        },
      ]),
    );
    final event = (await analytics.getTrackedEvents()).single;
    expect(event.name, AnalyticsEventName.signUp);
    expect(event.properties, {'role': 'coach'});
    expect(event.timestamp.isUtc, isTrue);
    await expectLater(
      analytics.track(name: AnalyticsEventName.signUp, userId: 'otra'),
      throwsStateError,
    );
  });

  test('push recorta tokens y serializa plataforma', () async {
    final push = AwsPushNotificationService(
      _reply('push/registerToken', null, {
        'userId': 'persona',
        'token': 'token',
        'platform': 'ios',
      }),
    );
    await push.registerToken(
      userId: 'persona',
      token: ' token ',
      platform: PushPlatform.ios,
    );
    await expectLater(
      push.registerToken(
        userId: 'persona',
        token: ' ',
        platform: PushPlatform.ios,
      ),
      throwsArgumentError,
    );
    await expectLater(push.getRegisteredToken('otra'), throwsStateError);
  });

  test(
    'la composición AWS instala puertos remotos y habilita el cambio de rol',
    () async {
      final deps = AppDependencies.aws(
        const AwsConfig(
          apiUrl: 'https://api.example.test',
          region: 'us-east-1',
          userPoolId: 'us-east-1_Example',
          userPoolClientId: 'example',
          cognitoDomain: '',
        ),
      );
      expect(deps.awsAuthRepository, isNotNull);
      expect(deps.supportsRoleSwitch, isTrue);
      expect(deps.coachRepository, isA<AwsCoachRepository>());
      expect(deps.mediaStorage, isA<AwsMediaStorage>());
      expect(deps.chatRepository, isA<AwsChatRepository>());
      expect(() => deps.currentStudentId, throwsStateError);
      await deps.awsAuthRepository!.dispose();
    },
  );
}
