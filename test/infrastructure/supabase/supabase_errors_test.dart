import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/infrastructure/supabase_chat_support.dart';
import 'package:gymder/infrastructure/supabase_coach_support.dart';
import 'package:gymder/infrastructure/supabase_errors.dart';
import 'package:gymder/infrastructure/supabase_student_support.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  // Formas observadas contra PostgREST real en consultas con maybeSingle.
  const denied = PostgrestException(
    message: '{"code":"42501","details":null,"message":"violates policy"}',
    code: '403',
    details: 'Forbidden',
  );
  const noRows = PostgrestException(
    message: '{"code":"PGRST116","details":"0 rows","message":"no row"}',
    code: '406',
    details: 'Not Acceptable',
  );

  test('recupera el código real del cuerpo', () {
    expect(postgrestError(denied).code, '42501');
    expect(postgrestError(denied).message, contains('violates policy'));
    expect(
      postgrestError(
        const PostgrestException(message: '{roto', code: '500'),
      ).code,
      '500',
    );
  });

  for (final (name, guard) in [
    ('coach', coachGuard<void>),
    ('estudiante', studentGuard<void>),
    ('chat', chatRequest<void>),
  ]) {
    test('$name traduce rechazos y filas ausentes a StateError', () async {
      for (final error in [denied, noRows]) {
        await expectLater(guard(() async => throw error), throwsStateError);
      }
    });
  }
}
