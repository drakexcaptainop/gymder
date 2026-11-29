import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/infrastructure/auth/mock_auth_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

Matcher _failure(AuthFailureCode code) => throwsA(
  isA<AuthFailure>().having((failure) => failure.code, 'código', code),
);

void main() {
  late MockAuthRepository auth;

  setUp(() => auth = MockAuthRepository(latency: Duration.zero));
  tearDown(() => auth.dispose());

  test(
    'restaura solo el perfil activo y lo elimina al cerrar sesión',
    () async {
      final storage = _TestPreferences();
      MockAuthRepository instance() =>
          MockAuthRepository(latency: Duration.zero, preferences: storage);
      final before = instance();
      addTearDown(before.dispose);
      const email = 'coach@correo.com';
      await before.signInWithEmail(email: email, password: 'clave-de-prueba');
      expect(storage.values, hasLength(1));
      expect(storage.values.values.single, isNot(contains('clave-de-prueba')));
      final after = instance();
      addTearDown(after.dispose);
      expect((await after.currentUser)?.email, email);
      expect((await after.currentUser)?.role, UserRole.coach);
      await after.signOut();
      expect(storage.values, isEmpty);
    },
  );

  test(
    'una cuenta social puede cambiar el correo y crear su primera contraseña',
    () async {
      final storage = _TestPreferences();
      final first = MockAuthRepository(
        latency: Duration.zero,
        preferences: storage,
      );
      addTearDown(first.dispose);
      await first.signInWithGoogle();
      expect((await first.currentUser)?.hasPassword, isFalse);
      const email = 'vinculado@example.org';
      const password = 'PrimeraClave123!';
      await first.changeEmail(email: email);
      await first.changePassword(password: password);
      expect((await first.currentUser)?.hasPassword, isTrue);
      final restored = MockAuthRepository(
        latency: Duration.zero,
        preferences: storage,
      );
      addTearDown(restored.dispose);
      await restored.signOut();
      await restored.signInWithGoogle();
      expect((await restored.currentUser)?.email, email);
      await restored.signOut();
      await restored.signInWithEmail(email: email, password: password);
      expect((await restored.currentUser)?.email, email);
    },
  );

  test(
    'reanuda un registro pendiente tras reiniciar con los mismos datos',
    () async {
      final storage = _TestPreferences();
      MockAuthRepository instance() =>
          MockAuthRepository(latency: Duration.zero, preferences: storage);
      Future<void> signUp(MockAuthRepository auth) => auth.signUp(
        role: UserRole.student,
        name: 'Ana Pendiente',
        email: 'pendiente@example.org',
        password: 'Password123!',
      );
      final first = instance();
      addTearDown(first.dispose);
      await signUp(first);
      final restored = instance();
      addTearDown(restored.dispose);
      await signUp(restored);
      await restored.verifyEmailCode(
        email: 'pendiente@example.org',
        code: '123456',
      );
      expect((await restored.currentUser)?.name, 'Ana Pendiente');
    },
  );

  test(
    'empieza sin sesión y publica inicio y salida con el perfil de Jorge',
    () async {
      expect(await auth.currentUser, isNull);
      final events = expectLater(
        auth.authStateChanges,
        emitsInOrder([
          isA<AppUser>().having((user) => user.role, 'rol', UserRole.student),
          null,
        ]),
      );
      await auth.signInWithEmail(email: ' JORGE@CORREO.COM ', password: 'demo');
      final user = (await auth.currentUser)!;
      expect(user.id, '10000000-0000-4000-8000-000000000005');
      expect(user.name, 'Jorge Barahona');
      expect(user.email, 'jorge@correo.com');
      expect(user.onboardingCompleted, isTrue);
      expect(user.adFree, isFalse);
      await auth.signOut();
      await events;
    },
  );

  test('el prefijo coach selecciona el profile ID de Carlos', () async {
    await auth.signInWithEmail(
      email: 'coach.carlos@correo.com',
      password: 'demo',
    );
    final user = (await auth.currentUser)!;
    expect(user.role, UserRole.coach);
    expect(user.id, '10000000-0000-4000-8000-000000000002');
    expect(user.name, 'Carlos Mendoza');
  });

  test(
    'la contraseña error, la contraseña vacía y un correo inválido fallan',
    () async {
      for (final (email, password) in [
        ('coach@correo.com', 'error'),
        ('jorge@correo.com', ''),
        ('jorge', 'demo'),
      ]) {
        await expectLater(
          auth.signInWithEmail(email: email, password: password),
          _failure(AuthFailureCode.credencialesInvalidas),
        );
      }
      expect(await auth.currentUser, isNull);
    },
  );

  test(
    'registro espera el código exacto, conserva el rol y registra el progreso',
    () async {
      const email = 'coach-nueva@correo.com';
      const password = 'Prueba123!';
      await auth.signUp(
        role: UserRole.student,
        name: 'Ana Pérez',
        email: email,
        password: password,
      );
      expect(await auth.currentUser, isNull);
      await expectLater(
        auth.signInWithEmail(email: email, password: password),
        _failure(AuthFailureCode.credencialesInvalidas),
      );
      await expectLater(
        auth.signUp(
          role: UserRole.coach,
          name: 'Otra Persona',
          email: ' COACH-NUEVA@CORREO.COM ',
          password: password,
        ),
        _failure(AuthFailureCode.correoEnUso),
      );
      await auth.resendVerificationCode(email: email);
      await expectLater(
        auth.verifyEmailCode(email: email, code: '654321'),
        _failure(AuthFailureCode.codigoInvalido),
      );
      await expectLater(
        auth.verifyEmailCode(email: email, code: '12345'),
        _failure(AuthFailureCode.codigoInvalido),
      );
      expect(await auth.currentUser, isNull);

      await auth.verifyEmailCode(email: email, code: '123456');
      final user = (await auth.currentUser)!;
      expect(user.name, 'Ana Pérez');
      expect(user.role, UserRole.student);
      expect(user.onboardingCompleted, isFalse);
      await expectLater(
        auth.resendVerificationCode(email: email),
        _failure(AuthFailureCode.codigoInvalido),
      );
      final completed = expectLater(
        auth.authStateChanges,
        emits(
          isA<AppUser>().having(
            (user) => user.onboardingCompleted,
            'onboarding',
            true,
          ),
        ),
      );
      await auth.markOnboardingCompleted();
      await completed;
      await auth.signOut();
      await expectLater(
        auth.signInWithEmail(email: email, password: 'incorrecta'),
        _failure(AuthFailureCode.credencialesInvalidas),
      );
      await auth.signInWithEmail(email: email, password: password);
      final returning = (await auth.currentUser)!;
      expect(returning.id, user.id);
      expect(returning.onboardingCompleted, isTrue);
    },
  );

  test('el código válido requiere un registro pendiente', () async {
    await expectLater(
      auth.verifyEmailCode(email: 'otro@correo.com', code: '123456'),
      _failure(AuthFailureCode.codigoInvalido),
    );
    await expectLater(
      auth.resendVerificationCode(email: 'otro@correo.com'),
      _failure(AuthFailureCode.codigoInvalido),
    );
  });

  test(
    'Google y Apple usan perfiles demo, y recuperación no abre sesión',
    () async {
      await auth.sendPasswordReset(email: 'otro@correo.com');
      await expectLater(
        auth.sendPasswordReset(email: 'otro'),
        _failure(AuthFailureCode.credencialesInvalidas),
      );
      expect(await auth.currentUser, isNull);
      await auth.signInWithGoogle();
      expect((await auth.currentUser)?.email, 'jorge.google@correo.com');
      await auth.signOut();
      await auth.signInWithApple();
      expect((await auth.currentUser)?.email, 'jorge.apple@correo.com');
      expect((await auth.currentUser)?.role, UserRole.student);
    },
  );

  test(
    'eliminar desconecta y evita volver a ingresar con el correo eliminado',
    () async {
      const email = 'jorge@correo.com';
      await expectLater(
        auth.deleteAccount(),
        _failure(AuthFailureCode.desconocido),
      );
      await expectLater(
        auth.markOnboardingCompleted(),
        _failure(AuthFailureCode.desconocido),
      );
      await auth.signInWithEmail(email: email, password: 'demo');
      await auth.deleteAccount();
      expect(await auth.currentUser, isNull);
      await expectLater(
        auth.signInWithEmail(email: email, password: 'demo'),
        _failure(AuthFailureCode.credencialesInvalidas),
      );
    },
  );
  test(
    'los cambios de correo y contraseña conservan el ID y requieren reautenticación',
    () async {
      const email = 'original@correo.com';
      const updatedEmail = 'nuevo@correo.com';
      const password = 'Original123!';
      const updatedPassword = 'Actualizada123!';
      await auth.signUp(
        role: UserRole.student,
        name: 'Clara Paz',
        email: email,
        password: password,
      );
      await auth.verifyEmailCode(email: email, code: '123456');
      final id = (await auth.currentUser)!.id;
      await expectLater(
        auth.changeEmail(email: updatedEmail, currentPassword: 'incorrecta'),
        _failure(AuthFailureCode.credencialesInvalidas),
      );
      await auth.changeEmail(email: updatedEmail, currentPassword: password);
      await auth.changePassword(
        password: updatedPassword,
        currentPassword: password,
      );
      await auth.signOut();
      await expectLater(
        auth.signInWithEmail(email: email, password: password),
        _failure(AuthFailureCode.credencialesInvalidas),
      );
      await expectLater(
        auth.signInWithEmail(email: updatedEmail, password: password),
        _failure(AuthFailureCode.credencialesInvalidas),
      );
      await auth.signInWithEmail(
        email: updatedEmail,
        password: updatedPassword,
      );
      expect((await auth.currentUser)?.id, id);
    },
  );
}

class _TestPreferences implements SharedPreferencesAsync {
  final values = <String, String>{};

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> setString(String key, String value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
