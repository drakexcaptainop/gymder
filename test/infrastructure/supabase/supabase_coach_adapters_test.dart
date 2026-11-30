import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:gymder/domain/models/coach_dashboard.dart';
import 'package:gymder/domain/models/coach_profile.dart';
import 'package:gymder/domain/models/plan.dart';
import 'package:gymder/domain/services/analytics_service.dart';
import 'package:gymder/domain/services/media_storage.dart';
import 'package:gymder/infrastructure/repositories/supabase_coach_analytics_repository.dart';
import 'package:gymder/infrastructure/repositories/supabase_coach_profile_repository.dart';
import 'package:gymder/infrastructure/repositories/supabase_plan_repository.dart';
import 'package:gymder/infrastructure/services/supabase_analytics_service.dart';
import 'package:gymder/infrastructure/services/supabase_media_storage.dart';

const uid = '00000000-0000-4000-8000-000000000001';
void main() {
  late SupabaseClient client;
  late List<http.Request> requests;
  late Object? Function(http.Request) response;
  setUp(() {
    requests = [];
    response = (_) => [];
    client = SupabaseClient(
      'http://localhost:54321',
      'test-key',
      httpClient: MockClient((req) async {
        requests.add(req);
        if (req.url.path.endsWith('/token'))
          return http.Response(
            jsonEncode({
              'access_token': 'test',
              'refresh_token': 'test',
              'token_type': 'bearer',
              'expires_in': 3600,
              'user': {
                'id': uid,
                'aud': 'authenticated',
                'created_at': '2026-01-01T00:00:00Z',
                'app_metadata': {},
                'user_metadata': {},
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        final body = response(req);
        if (body is http.Response)
          return http.Response(
            body.body,
            body.statusCode,
            headers: body.headers,
            request: req,
          );
        return http.Response(
          jsonEncode(body),
          200,
          request: req,
          headers: {'content-type': 'application/json'},
        );
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
  });
  tearDown(() async => client.dispose());
  Future<void> login() async {
    await client.auth.signInWithPassword(
      email: 'test@example.invalid',
      password: 'fake',
    );
    requests.clear();
  }

  final row = {
    'id': 'plan',
    'coach_id': 'coach',
    'tier': 'plus',
    'title': 'Plan',
    'price': 25,
    'currency_code': 'BOB',
    'billing_period': 'monthly',
    'status': 'active',
    'is_popular': false,
    'sort_order': 0,
    'includes': <String>[],
  };
  test('planes envían RPC completo y traducen límite', () async {
    response = (_) => row;
    final repo = SupabasePlanRepository(client);
    final result = await repo.createPlan(
      const Plan(
        id: '',
        coachId: 'coach',
        title: 'Plan',
        price: 25,
        currencyCode: 'BOB',
        tier: PlanTier.plus,
      ),
    );
    expect(result.tier, PlanTier.plus);
    expect(requests.single.url.path, endsWith('/rpc/save_plan'));
    final body = jsonDecode(requests.single.body);
    expect(body['p_plan_id'], isNull);
    expect(body['p_plan']['title'], 'Plan');
    response = (_) => http.Response(
      jsonEncode({'code': 'P0001', 'message': 'plan_limit_reached'}),
      400,
      headers: {'content-type': 'application/json'},
    );
    await expectLater(
      repo.createPlan(
        const Plan(
          id: '',
          coachId: 'coach',
          title: 'Plan',
          price: 25,
          currencyCode: 'BOB',
        ),
      ),
      throwsStateError,
    );
  });
  test('planes filtran y ordenan y borrado vacío falla', () async {
    final repo = SupabasePlanRepository(client);
    await repo.getCoachPlans('coach');
    expect(requests.single.url.queryParameters['coach_id'], 'eq.coach');
    expect(requests.single.url.queryParameters['status'], 'eq.active');
    expect(
      requests.single.url.queryParameters['order'],
      'sort_order.asc.nullslast,tier.asc.nullslast,id.asc.nullslast',
    );
    await expectLater(
      repo.deletePlan(coachId: 'coach', planId: 'missing'),
      throwsStateError,
    );
  });
  test(
    'operaciones de planes usan identificadores y payloads correctos',
    () async {
      final repo = SupabasePlanRepository(client);
      response = (req) =>
          req.method == 'GET' &&
              !(req.headers['Accept'] ?? '').contains('object')
          ? [row]
          : row;
      expect((await repo.getAllCoachPlans('coach')).single.id, 'plan');
      expect((await repo.getPlanById('plan'))?.price, 25);
      await repo.updatePlan(
        const Plan(
          id: 'plan',
          coachId: 'coach',
          title: 'Editado',
          price: 2,
          currencyCode: 'BOB',
        ),
      );
      expect(jsonDecode(requests.last.body)['p_plan_id'], 'plan');
      await repo.setPlanActive(
        coachId: 'coach',
        planId: 'plan',
        isActive: false,
      );
      expect(jsonDecode(requests.last.body)['status'], 'inactive');
      expect(requests.last.url.queryParameters['coach_id'], 'eq.coach');
      await repo.setPopularPlan(coachId: 'coach', planId: 'plan');
      expect(requests.last.url.path, endsWith('/rpc/set_popular_plan'));
      await repo.reorderPlans(coachId: 'coach', orderedPlanIds: ['plan']);
      expect(jsonDecode(requests.last.body)['sort_order'], 0);
      response = (_) => [
        {'id': 'plan'},
      ];
      await repo.deletePlan(coachId: 'coach', planId: 'plan');
      await repo.deleteAllCoachPlans('coach');
      expect(requests.last.url.queryParameters['coach_id'], 'eq.coach');
    },
  );
  test('perfil combina relaciones ordenadas y calcula completitud', () async {
    await login();
    response = (req) {
      if (req.url.path.endsWith('/coaches'))
        return {
          'id': 'coach',
          'profile_id': uid,
          'profiles': {'full_name': 'Coach', 'avatar_path': null},
          'bio': 'Bio',
          'experience_years': 2,
          'specialties': ['Yoga'],
          'languages': ['Español'],
          'modality': 'in_person',
          'city': 'Ciudad',
          'visible': true,
          'is_paused': false,
          'open_messages': true,
        };
      if (req.url.path.endsWith('/coach_media'))
        return [
          {'image_url': 'https://example.invalid/photo'},
        ];
      if (req.url.path.endsWith('/coach_certifications'))
        return [
          {'name': 'Curso', 'institution': 'Instituto', 'year': 2020},
        ];
      if (req.url.path.endsWith('/coach_verifications'))
        return {'status': 'in_review'};
      return null;
    };
    final repo = SupabaseCoachProfileRepository(client);
    final profile = await repo.getCoachProfile('coach');
    expect(profile!.publicName, 'Coach');
    expect(profile.gallery.single, 'https://example.invalid/photo');
    expect(profile.certifications.single.year, 2020);
    expect(profile.verificationStatus.name, 'inReview');
    expect(
      (await repo.getProfileCompletion('coach')).percentage,
      greaterThan(0),
    );
    expect(requests.first.url.queryParameters['id'], 'eq.coach');
    expect(
      requests.first.url.queryParameters['select'],
      '*,profiles!coaches_profile_id_fkey(full_name,avatar_path)',
    );
  });
  test(
    'perfil guarda JSON completo y envía rutas relativas de verificación',
    () async {
      await login();
      response = (req) {
        if (req.url.path.contains('/rpc/')) return {'id': 'coach'};
        if (req.url.path.endsWith('/coaches'))
          return {
            'id': 'coach',
            'profile_id': uid,
            'profiles': {'full_name': 'Coach', 'avatar_path': null},
            'experience_years': 0,
            'specialties': <String>[],
            'languages': <String>[],
            'visible': false,
            'is_paused': false,
            'open_messages': false,
          };
        if (req.url.path.endsWith('/coach_verifications')) return null;
        return [];
      };
      final repo = SupabaseCoachProfileRepository(client);
      await repo.updateCoachProfile(
        const CoachProfile(
          coachId: 'coach',
          profileId: uid,
          publicName: 'Coach',
          gallery: ['https://example.invalid/a.jpg'],
        ),
      );
      final saved = requests.firstWhere(
        (r) => r.url.path.endsWith('/rpc/save_coach_profile'),
      );
      expect(jsonDecode(saved.body)['p_profile']['gallery'], [
        'https://example.invalid/a.jpg',
      ]);
      await repo.submitVerification(
        coachId: 'coach',
        idDocumentUrl: 'storage://verification-docs/$uid/id.jpg',
        certificationDocumentUrl: 'storage://verification-docs/$uid/cert.pdf',
      );
      final verification = requests.firstWhere(
        (r) => r.url.path.endsWith('/rpc/submit_coach_verification'),
      );
      expect(
        jsonDecode(verification.body)['p_id_document_path'],
        '$uid/id.jpg',
      );
      await repo.setPaused(coachId: 'coach', isPaused: true);
      final update = requests.firstWhere((r) => r.method == 'PATCH');
      expect(jsonDecode(update.body)['is_paused'], true);
      await repo.reorderGallery(
        coachId: 'coach',
        orderedUrls: ['https://example.invalid/a.jpg'],
      );
      expect(
        requests.any((r) => r.url.path.endsWith('/rpc/replace_coach_gallery')),
        isTrue,
      );
      await repo.deleteCoachProfile('coach');
      expect(requests.last.url.queryParameters['profile_id'], 'eq.$uid');
    },
  );
  test('métricas y visitas usan RPC y actor', () async {
    await login();
    response = (req) => req.url.path.contains('rpc')
        ? {
            'profile_views': {'current': 4, 'previous': 2},
            'interests_received': {'current': 0, 'previous': 0},
            'matches': {'current': 1, 'previous': 0},
            'plan_inquiries': {'current': 0, 'previous': 0},
            'daily_interest': [
              {'date': '2026-01-01', 'count': 3},
            ],
          }
        : null;
    final repo = SupabaseCoachAnalyticsRepository(client);
    final metrics = await repo.getDashboardMetrics(
      coachId: 'coach',
      range: DashboardRange.days7,
    );
    expect(metrics.profileViews.currentValue, 4);
    expect(metrics.dailyInterest.single.count, 3);
    expect(jsonDecode(requests.first.body)['p_range_days'], 7);
    await repo.recordProfileView(coachId: 'coach', viewerId: uid);
    expect(jsonDecode(requests.last.body)['viewer_id'], uid);
    await expectLater(
      repo.recordProfileView(coachId: 'coach', viewerId: 'other'),
      throwsStateError,
    );
  });
  test('eventos serializan nombre y verifican identidad', () async {
    await login();
    response = (_) => null;
    final service = SupabaseAnalyticsService(client);
    await service.track(
      name: AnalyticsEventName.planViewed,
      userId: uid,
      properties: {'x': 1},
    );
    expect(jsonDecode(requests.single.body), {
      'user_id': uid,
      'name': 'plan_viewed',
      'properties': {'x': 1},
    });
    await expectLater(
      service.track(name: AnalyticsEventName.swipe, userId: 'other'),
      throwsStateError,
    );
  });
  test('almacenamiento usa referencia privada, MIME y límites', () async {
    await login();
    response = (_) => {'Key': 'unused'};
    final service = SupabaseMediaStorage(client);
    final upload = await service.uploadMedia(
      ownerId: uid,
      fileName: 'test.pdf',
      mediaType: MediaType.document,
      bytes: [1],
      folder: 'verification-docs',
    );
    expect(upload.url, startsWith('storage://verification-docs/$uid/'));
    expect(upload.storagePath, startsWith('verification-docs/$uid/'));
    expect(requests.single.body, contains('content-type: application/pdf'));
    final photoDocument = await service.uploadMedia(
      ownerId: uid,
      fileName: 'id.jpg',
      mediaType: MediaType.document,
      bytes: [1],
      folder: 'verification-docs',
    );
    expect(photoDocument.url, startsWith('storage://verification-docs/$uid/'));
    await expectLater(
      service.uploadMedia(
        ownerId: uid,
        fileName: 'test.pdf',
        mediaType: MediaType.document,
        bytes: [1],
        folder: 'avatars',
      ),
      throwsArgumentError,
    );
    await expectLater(
      service.resolveDisplayUrl('storage://avatars/$uid/file'),
      throwsArgumentError,
    );
  });
  test('perfil nullable y verificación rechaza rutas ajenas', () async {
    await login();
    response = (_) => null;
    final repo = SupabaseCoachProfileRepository(client);
    expect(await repo.getCoachIdForProfile(uid), isNull);
    await expectLater(
      repo.submitVerification(
        coachId: 'coach',
        idDocumentUrl: 'storage://verification-docs/other/a.pdf',
        certificationDocumentUrl: 'storage://verification-docs/$uid/b.pdf',
      ),
      throwsArgumentError,
    );
  });
  test(
    'eventos conservan identidad nula sin consentimiento y leen solo propios',
    () async {
      await login();
      response = (_) => null;
      final service = SupabaseAnalyticsService(client);
      await service.track(name: AnalyticsEventName.profileViewed);
      expect(jsonDecode(requests.last.body)['user_id'], isNull);
      response = (_) => [
        {
          'id': 'event',
          'user_id': uid,
          'name': 'sign_up',
          'properties': {'source': 'app'},
          'created_at': '2026-01-01T00:00:00Z',
        },
      ];
      final events = await service.getTrackedEvents();
      expect(events.single.name, AnalyticsEventName.signUp);
      expect(events.single.userId, uid);
      expect(events.single.timestamp, DateTime.utc(2026));
      expect(requests.last.url.queryParameters['user_id'], 'eq.$uid');
      expect(
        requests.last.url.queryParameters['order'],
        'created_at.asc.nullslast,id.asc.nullslast',
      );
    },
  );
  test('eventos anónimos no se consultan ni atribuyen', () async {
    response = (_) => null;
    final service = SupabaseAnalyticsService(client);
    expect(await service.getTrackedEvents(), isEmpty);
    expect(requests, isEmpty);
    await service.track(name: AnalyticsEventName.swipe);
    expect(jsonDecode(requests.single.body)['user_id'], isNull);
    await expectLater(
      service.track(name: AnalyticsEventName.swipe, userId: uid),
      throwsStateError,
    );
  });
  test(
    'provisión verifica identidad, actualiza nombre e inserta sin sobrescribir',
    () async {
      await login();
      response = (req) => req.url.path.endsWith('/profiles')
          ? {'id': uid}
          : req.method == 'GET'
          ? {'id': 'coach'}
          : null;
      final repo = SupabaseCoachProfileRepository(client);
      expect(
        await repo.ensureCoachProfile(
          profileId: uid,
          displayName: ' Coach ',
          city: ' La Paz ',
        ),
        'coach',
      );
      expect(requests[0].url.queryParameters['role'], 'eq.coach');
      expect(jsonDecode(requests[0].body)['full_name'], 'Coach');
      expect(requests[1].url.queryParameters['on_conflict'], 'profile_id');
      expect(
        requests[1].headers['prefer'],
        contains('resolution=ignore-duplicates'),
      );
      expect(jsonDecode(requests[1].body), {
        'profile_id': uid,
        'city': 'La Paz',
        'visible': false,
      });
      expect(requests[2].url.queryParameters['profile_id'], 'eq.$uid');
      await expectLater(
        repo.ensureCoachProfile(profileId: 'other', displayName: 'Coach'),
        throwsStateError,
      );
      response = (_) => null;
      await expectLater(
        repo.ensureCoachProfile(profileId: uid, displayName: 'Coach'),
        throwsStateError,
      );
    },
  );
  test(
    'perfil oculto y modificaciones vacías se tratan según su contrato',
    () async {
      await login();
      response = (_) => null;
      final repo = SupabaseCoachProfileRepository(client);
      expect(await repo.getCoachProfile('hidden'), isNull);
      await expectLater(repo.getProfileCompletion('hidden'), throwsStateError);
      await expectLater(
        repo.setVisibility(coachId: 'hidden', visible: true),
        throwsStateError,
      );
      expect(jsonDecode(requests.last.body), {'visible': true});
      expect(requests.last.url.queryParameters['id'], 'eq.hidden');
      await expectLater(
        repo.updateCoachProfile(
          const CoachProfile(coachId: 'c', profileId: uid, publicName: ' '),
        ),
        throwsArgumentError,
      );
      await expectLater(
        repo.reorderGallery(
          coachId: 'c',
          orderedUrls: List.filled(7, 'https://example.invalid/a'),
        ),
        throwsArgumentError,
      );
    },
  );
  test('planes rechazan entradas inválidas, filas vacías y permisos', () async {
    final repo = SupabasePlanRepository(client);
    await expectLater(
      repo.createPlan(
        const Plan(
          id: '',
          coachId: 'c',
          title: ' ',
          price: 1,
          currencyCode: 'BOB',
        ),
      ),
      throwsArgumentError,
    );
    await expectLater(
      repo.createPlan(
        const Plan(
          id: '',
          coachId: 'c',
          title: 'P',
          price: -1,
          currencyCode: 'BOB',
        ),
      ),
      throwsArgumentError,
    );
    response = (_) => null;
    expect(await repo.getPlanById('missing'), isNull);
    await expectLater(
      repo.setPlanActive(coachId: 'c', planId: 'missing', isActive: true),
      throwsStateError,
    );
    await expectLater(
      repo.setPopularPlan(coachId: 'c', planId: 'missing'),
      throwsStateError,
    );
    response = (_) => http.Response(
      jsonEncode({'code': '42501', 'message': 'permission denied'}),
      403,
      headers: {'content-type': 'application/json'},
    );
    await expectLater(repo.getCoachPlans('c'), throwsStateError);
    response = (_) => http.Response(
      jsonEncode({'code': '23514', 'message': 'plans_price_check'}),
      400,
      headers: {'content-type': 'application/json'},
    );
    await expectLater(
      repo.createPlan(
        const Plan(
          id: '',
          coachId: 'c',
          title: 'P',
          price: 1,
          currencyCode: 'BOB',
        ),
      ),
      throwsArgumentError,
    );
    response = (_) => http.Response(
      jsonEncode({'code': 'P0001', 'message': 'unknown_failure'}),
      400,
      headers: {'content-type': 'application/json'},
    );
    await expectLater(
      repo.getCoachPlans('c'),
      throwsA(isA<PostgrestException>()),
    );
    response = (_) => throw http.ClientException('offline');
    await expectLater(
      repo.getCoachPlans('c'),
      throwsA(isA<http.ClientException>()),
    );
  });
  test('visita anónima y métricas denegadas no inventan datos', () async {
    response = (_) => null;
    final repo = SupabaseCoachAnalyticsRepository(client);
    await repo.recordProfileView(coachId: 'coach');
    expect(jsonDecode(requests.last.body), {
      'coach_id': 'coach',
      'viewer_id': null,
    });
    await expectLater(
      repo.getDashboardMetrics(coachId: 'coach', range: DashboardRange.days30),
      throwsStateError,
    );
    response = (_) => http.Response(
      jsonEncode({'code': '42501', 'message': 'permission denied'}),
      403,
      headers: {'content-type': 'application/json'},
    );
    await expectLater(
      repo.recordProfileView(coachId: 'coach'),
      throwsStateError,
    );
  });
  test(
    'storage publica avatares y galería, firma privadas y borra ruta',
    () async {
      await login();
      response = (req) => req.method == 'DELETE'
          ? []
          : req.url.path.contains('/sign/')
          ? {'signedURL': '/object/sign/chat-media/signed'}
          : {'Key': 'unused'};
      final service = SupabaseMediaStorage(client);
      final avatar = await service.uploadMedia(
        ownerId: uid,
        fileName: 'a.png',
        mediaType: MediaType.image,
        bytes: [1],
      );
      expect(avatar.url, contains('/object/public/avatars/$uid/'));
      expect(avatar.storagePath, startsWith('avatars/$uid/'));
      expect(requests.last.body, contains('content-type: image/png'));
      final video = await service.uploadMedia(
        ownerId: uid,
        fileName: 'v.mov',
        mediaType: MediaType.video,
        bytes: [2],
        folder: 'coach-gallery',
      );
      expect(video.url, contains('/object/public/coach-gallery/$uid/'));
      expect(requests.last.body, contains('content-type: video/quicktime'));
      final chat = await service.uploadMedia(
        ownerId: uid,
        fileName: 'a.gif',
        mediaType: MediaType.image,
        bytes: [1],
        folder: 'chat-media',
      );
      expect(chat.url, startsWith('storage://chat-media/$uid/'));
      expect(
        await service.resolveDisplayUrl('https://example.invalid/a'),
        'https://example.invalid/a',
      );
      expect(
        await service.resolveDisplayUrl(chat.url),
        contains('/object/sign/chat-media/signed'),
      );
      expect(jsonDecode(requests.last.body)['expiresIn'], 60);
      expect(requests.last.url.path, contains('/object/sign/chat-media/$uid/'));
      await service.deleteMedia(chat.storagePath);
      expect(requests.last.method, 'DELETE');
      expect(jsonDecode(requests.last.body)['prefixes'], [
        chat.storagePath.substring('chat-media/'.length),
      ]);
      expect(service.resolveLocalBytes(chat.url), isNull);
    },
  );
  test(
    'storage rechaza tamaño, formato, rutas e identidad inválidos',
    () async {
      await login();
      final service = SupabaseMediaStorage(client);
      await expectLater(
        service.uploadMedia(
          ownerId: uid,
          fileName: 'a.png',
          mediaType: MediaType.image,
          bytes: List.filled(10 * 1024 * 1024 + 1, 0),
        ),
        throwsArgumentError,
      );
      await expectLater(
        service.uploadMedia(
          ownerId: uid,
          fileName: 'a.exe',
          mediaType: MediaType.document,
          bytes: [1],
        ),
        throwsArgumentError,
      );
      await expectLater(
        service.uploadMedia(
          ownerId: uid,
          fileName: 'a.png',
          mediaType: MediaType.image,
          bytes: [],
        ),
        throwsArgumentError,
      );
      await expectLater(
        service.uploadMedia(
          ownerId: 'other',
          fileName: 'a.png',
          mediaType: MediaType.image,
          bytes: [1],
        ),
        throwsStateError,
      );
      await expectLater(
        service.deleteMedia('chat-media/../a'),
        throwsArgumentError,
      );
      await expectLater(
        service.resolveDisplayUrl('storage://chat-media/$uid/a?x=1'),
        throwsArgumentError,
      );
      expect(requests, isEmpty);
    },
  );
  test(
    'storage conserva errores de acceso y no convierte fallos desconocidos',
    () async {
      await login();
      final service = SupabaseMediaStorage(client);
      response = (_) => http.Response(
        jsonEncode({
          'statusCode': '403',
          'message': 'denied',
          'error': 'Forbidden',
        }),
        403,
        headers: {'content-type': 'application/json'},
      );
      await expectLater(
        service.resolveDisplayUrl('storage://chat-media/$uid/a.png'),
        throwsA(
          isA<StorageException>().having((e) => e.statusCode, 'status', '403'),
        ),
      );
      response = (_) => http.Response(
        jsonEncode({'statusCode': '500', 'message': 'server error'}),
        500,
        headers: {'content-type': 'application/json'},
      );
      await expectLater(
        service.deleteMedia('chat-media/$uid/a.png'),
        throwsA(isA<StorageException>()),
      );
    },
  );
}
