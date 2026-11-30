import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/domain/models/coach.dart';
import 'package:gymder/domain/repositories/coach_repository.dart';
import 'package:gymder/infrastructure/repositories/supabase_favorite_repository.dart';
import 'supabase_catalog_test_support.dart';

class Coaches implements CoachRepository {
  @override
  Future<Coach?> getCoachById(String id) async => id == 'visible'
      ? const Coach(id: 'visible', profileId: 'p', name: 'C')
      : null;
  @override
  Future<List<Coach>> getDiscoveryCoaches() async => [];
  @override
  Future<List<Coach>> getCoachesBySpecialty(String specialty) async => [];
}

void main() {
  test('favoritos exigen identidad y preservan orden visible', () async {
    final server = CatalogServer();
    await server.signIn();
    server.handler = (r) async {
      if (r.url.path.endsWith('/favorites')) {
        if (r.method != 'GET')
          return jsonResponse(null, status: 201, request: r);
        if (r.url.queryParameters.containsKey('coach_id'))
          return jsonResponse({'coach_id': 'visible'}, request: r);
        return jsonResponse([
          {'coach_id': 'hidden'},
          {'coach_id': 'visible'},
        ], request: r);
      }
      if (r.url.path.endsWith('/coaches'))
        return jsonResponse([
          {...coachRow, 'id': 'visible'},
        ], request: r);
      if (r.url.path.endsWith('/profiles'))
        return jsonResponse([
          {'id': 'profile-1', 'full_name': 'C'},
        ], request: r);
      return jsonResponse([], request: r);
    };
    final repo = SupabaseFavoriteRepository(server.client, Coaches());
    await repo.addFavorite(studentId: actor, coachId: 'visible');
    final insert = server.requests.last;
    expect(jsonDecode(insert.body), {
      'profile_id': actor,
      'coach_id': 'visible',
    });
    expect(insert.url.queryParameters['on_conflict'], 'profile_id,coach_id');
    expect(insert.headers['prefer'], contains('resolution=ignore-duplicates'));
    expect(await repo.isFavorite(studentId: actor, coachId: 'visible'), isTrue);
    expect((await repo.getFavoriteCoaches(actor)).single.id, 'visible');
    expect(
      server.requests
          .firstWhere(
            (r) =>
                r.url.path.endsWith('/favorites') &&
                r.url.queryParameters.containsKey('order'),
          )
          .url
          .queryParameters['order'],
      'created_at.desc.nullslast,coach_id.asc.nullslast',
    );
    await repo.removeFavorite(studentId: actor, coachId: 'visible');
    expect(server.requests.last.method, 'DELETE');
    expect(server.requests.last.url.queryParameters['profile_id'], 'eq.$actor');
    await expectLater(
      repo.isFavorite(studentId: 'different', coachId: 'visible'),
      throwsStateError,
    );
    await server.client.dispose();
  });
  test('denegación se traduce a StateError', () async {
    final server = CatalogServer();
    await server.signIn();
    server.handler = (r) async => failure(r, '42501', 'denied');
    await expectLater(
      SupabaseFavoriteRepository(
        server.client,
        Coaches(),
      ).addFavorite(studentId: actor, coachId: 'x'),
      throwsStateError,
    );
    await server.client.dispose();
  });
  test(
    'favoritos agrupan coaches y conservan orden omitiendo perfiles',
    () async {
      final server = CatalogServer();
      await server.signIn();
      server.handler = (r) async {
        switch (r.url.path.split('/').last) {
          case 'favorites':
            return jsonResponse([
              {'coach_id': 'c2'},
              {'coach_id': 'c1'},
              {'coach_id': 'c3'},
            ], request: r);
          case 'coaches':
            return jsonResponse([
              {...coachRow, 'id': 'c1', 'profile_id': 'p1'},
              {...coachRow, 'id': 'c2', 'profile_id': 'p2'},
              {...coachRow, 'id': 'c3', 'profile_id': 'p3'},
            ], request: r);
          case 'profiles':
            return jsonResponse([
              {'id': 'p1', 'full_name': 'Uno'},
              {'id': 'p2', 'full_name': 'Dos'},
            ], request: r);
          default:
            return jsonResponse([], request: r);
        }
      };
      final coaches = await SupabaseFavoriteRepository(
        server.client,
        Coaches(),
      ).getFavoriteCoaches(actor);
      expect(coaches.map((c) => c.id), ['c2', 'c1']);
      expect(server.requests.length, 6);
      expect(
        server.requests
            .where((r) => r.url.path.endsWith('/coaches'))
            .single
            .url
            .queryParameters['id'],
        contains('in.('),
      );
      await server.client.dispose();
    },
  );
}
