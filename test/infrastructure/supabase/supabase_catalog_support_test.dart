import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:gymder/infrastructure/supabase_catalog_support.dart';

void main() {
  test('traduce solo errores conocidos y conserva errores de red', () async {
    Future<void> fail(String code, String message, [String? details]) =>
        catalogErrors(
          () async => throw PostgrestException(
            code: code,
            message: message,
            details: details,
          ),
        );
    for (final code in ['42501', '23503']) {
      await expectLater(fail(code, 'denied'), throwsStateError);
    }
    await expectLater(
      fail('23505', 'duplicate', 'uq_reviews_student_coach'),
      throwsStateError,
    );
    await expectLater(fail('P0001', 'review_not_found'), throwsStateError);
    await expectLater(
      fail('22023', 'invalid_review_reply'),
      throwsArgumentError,
    );
    await expectLater(
      fail('23514', 'violates check constraint', 'ck_review_reply'),
      throwsArgumentError,
    );
    await expectLater(fail('22P02', 'invalid uuid'), throwsArgumentError);
    await expectLater(
      fail('P0001', 'unexpected'),
      throwsA(isA<PostgrestException>()),
    );
    await expectLater(
      fail('23505', 'unrelated'),
      throwsA(isA<PostgrestException>()),
    );
    await expectLater(
      catalogErrors(() async => throw http.ClientException('offline')),
      throwsA(isA<http.ClientException>()),
    );
    await expectLater(
      fail('400', '{"code":"42501","message":"denied","details":null}'),
      throwsStateError,
    );
  });
}
