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
          return jsonResponse({'full_name': 'Entrenador'}, request: r);
        case 'coach_media':
          return jsonResponse([
            {'image_url': 'https://example.invalid/1'},
          ], request: r);
        case 'coach_certifications':
          return jsonResponse([
            {'name': 'Cert', 'institution': 'Instituto', 'year': 2020},
          ], request: r);
        case 'coach_stats':
          return jsonResponse({'rating': 4.5, 'reviews_count': 2}, request: r);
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
}
