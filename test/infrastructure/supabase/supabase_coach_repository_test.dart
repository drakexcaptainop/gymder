import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/domain/models/coach.dart';
import 'package:gymder/infrastructure/repositories/supabase_coach_repository.dart';
import 'supabase_catalog_test_support.dart';

void main() {
  test('catálogo anónimo, relaciones, filtros y búsqueda', () async {
    final server = CatalogServer();
    server.handler = (r) async {
      switch (r.url.path.split('/').last) {
        case 'coaches':
          return jsonResponse([coachRow], request: r);
        case 'profiles':
          return jsonResponse([
            {'id': 'profile-1', 'full_name': 'Entrenador'},
          ], request: r);
        case 'coach_media':
          return jsonResponse([
            {'coach_id': 'coach-1', 'image_url': 'https://example.invalid/1'},
          ], request: r);
        case 'coach_certifications':
          return jsonResponse([
            {
              'coach_id': 'coach-1',
              'name': 'Cert',
              'institution': 'Instituto',
              'year': 2020,
            },
          ], request: r);
        case 'coach_stats':
          return jsonResponse([
            {'coach_id': 'coach-1', 'rating': 4.5, 'reviews_count': 2},
          ], request: r);
      }
      throw StateError('unexpected');
    };
    final repo = SupabaseCoachRepository(server.client);
    final list = await repo.getDiscoveryCoaches();
    expect(list.single.name, 'Entrenador');
    expect(list.single.modality, CoachModality.inPerson);
    expect(list.single.photos.single, 'https://example.invalid/1');
    expect(list.single.certifications.single.year, 2020);
    expect(list.single.rating, 4.5);
    expect(list.single.verificationStatus, VerificationStatus.verified);
    final query = server.requests.first.url.queryParameters;
    expect(query['status'], 'eq.active');
    expect(query['visible'], 'eq.true');
    expect(query['is_paused'], 'eq.false');
    expect(query['order'], 'id.asc.nullslast');
    expect((await repo.getCoachesBySpecialty('yOg')).length, 1);
    server.handler = (r) async => jsonResponse(null, request: r);
    expect(await repo.getCoachById('missing'), isNull);
    await server.client.dispose();
  });
  test('errores desconocidos se conservan', () async {
    final server = CatalogServer()
      ..handler = (r) async => failure(r, 'XX000', 'unknown');
    await expectLater(
      SupabaseCoachRepository(server.client).getDiscoveryCoaches(),
      throwsA(isA<Exception>()),
    );
    await server.client.dispose();
  });
  test('carga relaciones en lote y omite perfiles invisibles', () async {
    final server = CatalogServer();
    server.handler = (r) async {
      switch (r.url.path.split('/').last) {
        case 'coaches':
          return jsonResponse([
            coachRow,
            {...coachRow, 'id': 'coach-2', 'profile_id': 'profile-2'},
            {...coachRow, 'id': 'coach-3', 'profile_id': 'profile-3'},
          ], request: r);
        case 'profiles':
          return jsonResponse([
            {'id': 'profile-1', 'full_name': 'Uno'},
            {'id': 'profile-3', 'full_name': 'Tres'},
          ], request: r);
        case 'coach_media':
          return jsonResponse([
            {'coach_id': 'coach-3', 'image_url': 'https://example.invalid/3'},
          ], request: r);
        case 'coach_certifications':
          return jsonResponse([], request: r);
        case 'coach_stats':
          return jsonResponse([
            {'coach_id': 'coach-3', 'rating': 4, 'reviews_count': 2},
          ], request: r);
      }
      throw StateError('unexpected');
    };
    final coaches = await SupabaseCoachRepository(
      server.client,
    ).getDiscoveryCoaches();
    expect(coaches.map((c) => c.id), ['coach-1', 'coach-3']);
    expect(coaches.last.photos.single, 'https://example.invalid/3');
    expect(coaches.last.rating, 4);
    expect(server.requests.length, 5);
    for (final r in server.requests.skip(1)) {
      expect(
        r.url.queryParameters.values.any((v) => v.startsWith('in.(')),
        isTrue,
      );
    }
    expect(
      server.requests
          .firstWhere((r) => r.url.path.endsWith('/coach_media'))
          .url
          .queryParameters['order'],
      'sort_order.asc.nullslast,id.asc.nullslast',
    );
    server.handler = (r) async => r.url.path.endsWith('/coaches')
        ? jsonResponse(coachRow, request: r)
        : jsonResponse([], request: r);
    await expectLater(
      SupabaseCoachRepository(server.client).getCoachById('coach-1'),
      throwsStateError,
    );
    await server.client.dispose();
  });
  test('denegación de lectura de relaciones se traduce', () async {
    final server = CatalogServer();
    server.handler = (r) async => r.url.path.endsWith('/coaches')
        ? jsonResponse([coachRow], request: r)
        : failure(r, '42501', 'denied');
    await expectLater(
      SupabaseCoachRepository(server.client).getDiscoveryCoaches(),
      throwsStateError,
    );
    await server.client.dispose();
  });
}
