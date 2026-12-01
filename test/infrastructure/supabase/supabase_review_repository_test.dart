import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:gymder/infrastructure/repositories/supabase_review_repository.dart';
import 'supabase_catalog_test_support.dart';

void main() {
  test(
    'reseñas públicas y escritura con identidad, respuesta y mapeo',
    () async {
      final server = CatalogServer();
      server.handler = (r) async {
        if (r.url.path.endsWith('/profiles'))
          return jsonResponse([
            {'id': actor, 'full_name': 'Alumno'},
          ], request: r);
        if (r.url.path.endsWith('/reply_to_review'))
          return jsonResponse({
            ...reviewRow,
            'coach_reply': 'Gracias',
            'replied_at': '2026-01-02T00:00:00Z',
          }, request: r);
        return jsonResponse([reviewRow], request: r);
      };
      final repo = SupabaseReviewRepository(server.client);
      final review = (await repo.getCoachReviews('coach-1')).single;
      expect(review.studentName, 'Alumno');
      expect(review.rating, 5);
      expect(
        server.requests.first.url.queryParameters['order'],
        'created_at.desc.nullslast,id.desc.nullslast',
      );
      await server.signIn();
      await repo.createReview(
        studentId: actor,
        coachId: 'coach-1',
        rating: 5,
        comment: ' Bien ',
      );
      expect(jsonDecode(server.requests.first.body), {
        'student_id': actor,
        'coach_id': 'coach-1',
        'rating': 5,
        'comment': 'Bien',
      });
      final reply = await repo.replyToReview(
        reviewId: 'review-1',
        coachId: 'coach-1',
        reply: ' Gracias ',
      );
      expect(reply.coachReply, 'Gracias');
      expect(reply.repliedAt, isNotNull);
      final rpc = server.requests.firstWhere(
        (r) => r.url.path.endsWith('/reply_to_review'),
      );
      expect(jsonDecode(rpc.body), {
        'p_review_id': 'review-1',
        'p_reply': 'Gracias',
      });
      await expectLater(
        repo.createReview(studentId: actor, coachId: 'c', rating: 0),
        throwsArgumentError,
      );
      await expectLater(
        repo.replyToReview(reviewId: 'x', coachId: 'c', reply: ' '),
        throwsArgumentError,
      );
      await expectLater(
        repo.replyToReview(reviewId: 'x', coachId: 'other', reply: 'x'),
        throwsStateError,
      );
      await server.client.dispose();
    },
  );
  test('duplicado y elegibilidad se traducen', () async {
    final server = CatalogServer();
    await server.signIn();
    server.handler = (r) async =>
        failure(r, '23505', 'uq_reviews_student_coach');
    final repo = SupabaseReviewRepository(server.client);
    await expectLater(
      repo.createReview(studentId: actor, coachId: 'c', rating: 3),
      throwsStateError,
    );
    server.handler = (r) async =>
        failure(r, 'P0001', 'accepted_request_required');
    await expectLater(
      repo.createReview(studentId: actor, coachId: 'c', rating: 3),
      throwsStateError,
    );
    await server.client.dispose();
  });
  test('lista vacía y creación sin fila', () async {
    final server = CatalogServer();
    server.handler = (r) async => jsonResponse([], request: r);
    final repo = SupabaseReviewRepository(server.client);
    expect(await repo.getCoachReviews('missing'), isEmpty);
    await server.signIn();
    await expectLater(
      repo.createReview(studentId: actor, coachId: 'c', rating: 3),
      throwsStateError,
    );
    await server.client.dispose();
  });
  test(
    'autores se resuelven en lote y faltantes usan nombre neutral',
    () async {
      final server = CatalogServer();
      server.handler = (r) async => r.url.path.endsWith('/reviews')
          ? jsonResponse([
              reviewRow,
              {...reviewRow, 'id': 'review-2', 'student_id': 'hidden'},
            ], request: r)
          : jsonResponse([
              {'id': actor, 'full_name': 'Alumno'},
            ], request: r);
      final reviews = await SupabaseReviewRepository(
        server.client,
      ).getCoachReviews('coach-1');
      expect(reviews.map((r) => r.studentName), ['Alumno', 'Estudiante']);
      expect(server.requests.length, 2);
      expect(server.requests.last.url.queryParameters['id'], contains('in.('));
      await server.client.dispose();
    },
  );
  test('errores de validación, permiso y desconocidos se distinguen', () async {
    final server = CatalogServer();
    await server.signIn();
    final repo = SupabaseReviewRepository(server.client);
    server.handler = (r) async => failure(r, '22023', 'invalid_review_reply');
    await expectLater(
      repo.replyToReview(reviewId: 'r', coachId: 'c', reply: 'respuesta'),
      throwsArgumentError,
    );
    server.handler = (r) async => failure(r, '42501', 'denied');
    await expectLater(repo.getCoachReviews('c'), throwsStateError);
    server.handler = (r) async => failure(r, 'P0001', 'unexpected');
    await expectLater(
      repo.getCoachReviews('c'),
      throwsA(isA<PostgrestException>()),
    );
    await server.client.dispose();
  });
}
