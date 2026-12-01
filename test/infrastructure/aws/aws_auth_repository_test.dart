import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/infrastructure/aws/aws_api_client.dart';
import 'package:gymder/infrastructure/aws/aws_auth_repository.dart';
import 'package:gymder/infrastructure/aws/aws_auth_store.dart';
import 'package:gymder/infrastructure/aws/aws_config.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _config = AwsConfig(
  apiUrl: 'https://api.example.test',
  region: 'us-east-1',
  userPoolId: 'us-east-1_Test',
  userPoolClientId: 'publicClient',
  cognitoDomain: 'https://login.example.test',
);
const _email = 'ana@example.test';
const _originalPassword = 'Secreto100!';
const _newPassword = 'NuevaClave300!';
final _now = DateTime.utc(2026, 11, 30, 12);

class _MemoryStore implements AwsAuthStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

String _encodePart(Object value) =>
    base64UrlEncode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

class _Backend {
  bool registered = false;
  bool confirmed = false;
  bool onboardingCompleted = false;
  String password = _originalPassword;
  String email = _email;
  String name = 'Ana';
  String role = 'student';
  String? profileName;
  String? profileRole;
  String? rejectId;
  String? oauthVerifier;
  bool rejectRefresh = false;
  Completer<void>? pauseRefresh;
  final refreshStarted = Completer<void>();
  int refreshes = 0;
  int number = 0;
  final operations = <String>[];
  final _tokens = <String, String>{};

  late final client = MockClient((request) async {
    expect(request.method, 'POST');
    if (request.url.host == 'login.example.test') {
      expect(request.url.path, '/oauth2/token');
      expect(
        request.headers['content-type'],
        'application/x-www-form-urlencoded',
      );
      final form = Uri.splitQueryString(utf8.decode(request.bodyBytes));
      expect(form, {
        'grant_type': 'authorization_code',
        'client_id': 'publicClient',
        'redirect_uri': 'itsgymtastic://auth/callback',
        'code': 'autorizado',
        'code_verifier': oauthVerifier,
      });
      final tokens = _issueTokens();
      return _response({
        'id_token': tokens['IdToken'],
        'access_token': tokens['AccessToken'],
        'refresh_token': tokens['RefreshToken'],
      });
    }
    final args = jsonDecode(utf8.decode(request.bodyBytes)) as AwsJson;
    if (request.url.host == 'api.example.test') {
      return _api(request, args);
    }

    expect(request.url.host, 'cognito-idp.us-east-1.amazonaws.com');
    expect(request.headers['content-type'], 'application/x-amz-json-1.0');
    final target = request.headers['x-amz-target']!;
    expect(target, startsWith('AWSCognitoIdentityProviderService.'));
    final operation = target.split('.').last;
    operations.add(operation);
    switch (operation) {
      case 'SignUp':
        if (registered) return _error('UsernameExistsException');
        expect(args['ClientId'], _config.userPoolClientId);
        expect(args['Username'], _email);
        expect(args['Password'], _originalPassword);
        _attributes(args);
        registered = true;
        return _response({'UserConfirmed': false, 'UserSub': 'persona'});
      case 'ResendConfirmationCode':
        expect(args, {'ClientId': 'publicClient', 'Username': _email});
        return _response({});
      case 'ConfirmSignUp':
        expect(args['ClientId'], _config.userPoolClientId);
        expect(args['Username'], _email);
        if (args['ConfirmationCode'] != '123456') {
          return _error('CodeMismatchException');
        }
        confirmed = true;
        profileName = name;
        profileRole = role;
        return _response({});
      case 'InitiateAuth':
        expect(args['ClientId'], _config.userPoolClientId);
        expect(args['AuthFlow'], 'USER_PASSWORD_AUTH');
        final params = args['AuthParameters'] as AwsJson;
        expect(params['USERNAME'], email);
        if (!confirmed) return _error('UserNotConfirmedException');
        if (params['PASSWORD'] != password) {
          return _error('NotAuthorizedException');
        }
        return _response({'AuthenticationResult': _issueTokens()});
      case 'GetTokensFromRefreshToken':
        expect(args['ClientId'], _config.userPoolClientId);
        expect(args['RefreshToken'], startsWith('refresh-'));
        refreshes++;
        if (!refreshStarted.isCompleted) refreshStarted.complete();
        await pauseRefresh?.future;
        if (rejectRefresh) return _error('NotAuthorizedException');
        return _response({'AuthenticationResult': _issueTokens()});
      case 'GlobalSignOut':
        expect(args['AccessToken'], _tokens['AccessToken']);
        return _response({});
      case 'ForgotPassword':
        expect(args, {'ClientId': 'publicClient', 'Username': _email});
        return _response({
          'CodeDeliveryDetails': {'DeliveryMedium': 'EMAIL'},
        });
      case 'ConfirmForgotPassword':
        expect(args['ClientId'], _config.userPoolClientId);
        expect(args['Username'], _email);
        if (args['ConfirmationCode'] != '654321') {
          return _error('ExpiredCodeException');
        }
        password = args['Password'] as String;
        return _response({});
      case 'UpdateUserAttributes':
        expect(args['AccessToken'], _tokens['AccessToken']);
        _attributes(args);
        return _response({});
      case 'ChangePassword':
        expect(args['AccessToken'], _tokens['AccessToken']);
        expect(args['PreviousPassword'], password);
        password = args['ProposedPassword'] as String;
        return _response({});
      default:
        fail('Operación inesperada: $operation');
    }
  });

  void _attributes(AwsJson args) {
    final list = args['UserAttributes'] as List;
    final attributes = {
      for (final value in list.cast<AwsJson>()) value['Name']: value['Value'],
    };
    if (attributes['name'] case final String value) name = value;
    if (attributes['custom:role'] case final String value) role = value;
    if (attributes['email'] case final String value) email = value;
  }

  http.Response _api(http.Request request, AwsJson args) {
    final bearer = request.headers['authorization'];
    if (bearer == 'Bearer $rejectId') {
      return _response({'message': 'Unauthorized'}, 401);
    }
    expect(bearer, 'Bearer ${_tokens['IdToken']}');
    final path = request.url.path;
    final data = switch (path) {
      '/v1/account/getProfile' => {
        'id': 'persona',
        'name': profileName ?? name,
        'role': profileRole ?? role,
        'createdAt': '2026-11-30T11:00:00Z',
        'onboardingCompleted': onboardingCompleted,
      },
      '/v1/account/markOnboardingCompleted' => _markOnboardingCompleted(),
      '/v1/account/setRole' => _setRole(args),
      '/v1/coach-profile/ensureCoachProfile' => _ensureCoachProfile(args),
      '/v1/account/deleteAccount' => null,
      '/v1/notifications/getUnreadCount' => 2,
      _ => fail('Ruta API inesperada: $path'),
    };
    return _response({'data': data});
  }

  Object? _markOnboardingCompleted() {
    onboardingCompleted = true;
    return null;
  }

  Object? _setRole(AwsJson args) {
    profileRole = args['role'] as String;
    onboardingCompleted = false;
    return null;
  }

  String _ensureCoachProfile(AwsJson args) {
    expect(profileRole, 'coach');
    expect(args['profileId'], 'persona');
    profileName = args['displayName'] as String;
    return 'ficha';
  }

  AwsJson _issueTokens() {
    number++;
    final body = _encodePart({
      'iss': 'https://cognito-idp.us-east-1.amazonaws.com/us-east-1_Test',
      'aud': 'publicClient',
      'sub': 'persona',
      'token_use': 'id',
      'email': email,
      'exp': _now.add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
      'jti': '$number',
    });
    return _tokens
      ..['IdToken'] = 'header.$body.firma'
      ..['AccessToken'] = 'access-$number'
      ..['RefreshToken'] = 'refresh-$number';
  }

  http.Response _error(String code) =>
      _response({'__type': 'namespace#$code'}, 400);
  http.Response _response(AwsJson body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);
}

Matcher _authFailure(AuthFailureCode code) =>
    isA<AuthFailure>().having((error) => error.code, 'código', code);

void main() {
  test('un refresh en curso no vuelve a abrir una sesión cerrada', () async {
    final releaseRefresh = Completer<void>();
    final backend = _Backend()
      ..confirmed = true
      ..pauseRefresh = releaseRefresh;
    final store = _MemoryStore();
    final auth = AwsAuthRepository(
      _config,
      httpClient: backend.client,
      store: store,
      clock: () => _now,
    );
    addTearDown(auth.dispose);
    await auth.signInWithEmail(email: _email, password: _originalPassword);
    backend.rejectId = (await auth.identity)?.idToken;
    final rejected = expectLater(
      auth.apiClient.call('notifications', 'getUnreadCount'),
      throwsA(isA<AwsApiException>()),
    );
    await backend.refreshStarted.future;
    await auth.signOut();
    releaseRefresh.complete();
    await rejected;
    expect(await auth.identity, isNull);
    expect(store.values, isEmpty);
  });

  test(
    'registro, OTP, sesión persistida, login, refresco, logout y recuperación',
    () async {
      final backend = _Backend();
      final store = _MemoryStore();
      final auth = AwsAuthRepository(
        _config,
        httpClient: backend.client,
        store: store,
        clock: () => _now,
      );
      final restored = AwsAuthRepository(
        _config,
        httpClient: backend.client,
        store: store,
        clock: () => _now,
      );
      addTearDown(auth.dispose);
      addTearDown(restored.dispose);
      final verified = auth.authStateChanges.first;
      expect(await auth.currentUser, isNull);
      await auth.signUp(
        role: UserRole.coach,
        name: ' Ángela ',
        email: ' ANA@EXAMPLE.TEST ',
        password: _originalPassword,
      );
      expect(await auth.currentUser, isNull);
      expect(backend.role, 'coach');
      expect(backend.name, 'Ángela');
      await auth.resendVerificationCode(email: _email);
      await expectLater(
        auth.verifyEmailCode(email: _email, code: '000000'),
        throwsA(_authFailure(AuthFailureCode.codigoInvalido)),
      );
      await auth.verifyEmailCode(email: _email, code: '123456');
      expect((await verified)?.id, 'persona');
      expect((await restored.currentUser)?.role, UserRole.coach);
      expect(store.values.values.single, isNot(contains(_originalPassword)));

      await auth.signInWithEmail(email: _email, password: _originalPassword);
      backend.rejectId = (await auth.identity)?.idToken;
      final results = await Future.wait([
        auth.apiClient.call('notifications', 'getUnreadCount', {
          'recipientId': 'persona',
        }),
        auth.apiClient.call('notifications', 'getUnreadCount', {
          'recipientId': 'persona',
        }),
      ]);
      expect(results, [2, 2]);
      expect(backend.refreshes, 1);

      await auth.markOnboardingCompleted();
      expect((await auth.currentUser)?.onboardingCompleted, isTrue);
      await auth.switchRole(UserRole.student);
      expect((await auth.currentUser)?.role, UserRole.student);
      expect((await auth.currentUser)?.onboardingCompleted, isFalse);
      final signedOut = auth.authStateChanges.first;
      await auth.signOut();
      expect(await signedOut, isNull);
      expect(await auth.currentUser, isNull);
      expect(store.values, isEmpty);

      await auth.sendPasswordReset(email: ' ANA@EXAMPLE.TEST ');
      expect(
        await auth.handleAuthCallback(
          Uri.parse(
            'itsgymtastic://auth/callback?type=recovery&email=ana%40example.test&code=654321',
          ),
        ),
        AuthCallbackResult.passwordRecovery,
      );
      await auth.completePasswordRecovery(_newPassword);
      expect((await auth.currentUser)?.email, _email);
      await expectLater(
        auth.signInWithEmail(email: _email, password: _originalPassword),
        throwsA(_authFailure(AuthFailureCode.credencialesInvalidas)),
      );
      expect(backend.operations, [
        'SignUp',
        'ResendConfirmationCode',
        'ConfirmSignUp',
        'ConfirmSignUp',
        'InitiateAuth',
        'InitiateAuth',
        'GetTokensFromRefreshToken',
        'GlobalSignOut',
        'ForgotPassword',
        'ConfirmForgotPassword',
        'InitiateAuth',
        'InitiateAuth',
      ]);
      await auth.deleteAccount();
      expect(await auth.currentUser, isNull);
      expect(store.values, isEmpty);
    },
  );

  test('corrige el registro pendiente después de confirmar el OTP', () async {
    final backend = _Backend();
    final auth = AwsAuthRepository(
      _config,
      httpClient: backend.client,
      store: _MemoryStore(),
      clock: () => _now,
    );
    addTearDown(auth.dispose);
    await auth.signUp(
      role: UserRole.student,
      name: 'Ana',
      email: _email,
      password: _originalPassword,
    );
    await auth.updatePendingRegistration(
      role: UserRole.coach,
      name: 'Ana María',
      email: _email,
      password: _newPassword,
    );
    expect(backend.name, 'Ana');
    expect(backend.password, _originalPassword);
    await auth.verifyEmailCode(email: _email, code: '123456');
    expect((await auth.currentUser)?.name, 'Ana María');
    expect((await auth.currentUser)?.role, UserRole.coach);
    expect(backend.password, _newPassword);
    expect(backend.operations, [
      'SignUp',
      'ResendConfirmationCode',
      'ConfirmSignUp',
      'InitiateAuth',
      'UpdateUserAttributes',
      'ChangePassword',
      'InitiateAuth',
    ]);
  });

  test('OAuth de Google y Apple usa state, código y PKCE S256', () async {
    for (final provider in ['Google', 'SignInWithApple']) {
      final backend = _Backend();
      final store = _MemoryStore();
      Uri? opened;
      final auth = AwsAuthRepository(
        _config,
        httpClient: backend.client,
        store: store,
        clock: () => _now,
        openUrl: (uri) async {
          opened = uri;
          return true;
        },
      );
      addTearDown(auth.dispose);
      if (provider == 'Google') {
        await auth.signInWithGoogle();
      } else {
        await auth.signInWithApple();
      }
      final url = opened!;
      expect(url.host, 'login.example.test');
      expect(url.path, '/oauth2/authorize');
      expect(url.queryParameters['identity_provider'], provider);
      expect(url.queryParameters['code_challenge_method'], 'S256');
      final authState = url.queryParameters['state'];
      final proof = jsonDecode(store.values.values.single) as AwsJson;
      backend.oauthVerifier = proof['verifier'] as String;
      final challenge = base64UrlEncode(
        sha256.convert(ascii.encode(backend.oauthVerifier!)).bytes,
      ).replaceAll('=', '');
      expect(url.queryParameters['code_challenge'], challenge);
      final callback = Uri.parse(
        _config.callbackUri,
      ).replace(queryParameters: {'code': 'autorizado', 'state': authState});
      await expectLater(
        auth.handleAuthCallback(
          callback.replace(
            queryParameters: {'code': 'autorizado', 'state': 'falso'},
          ),
        ),
        throwsA(_authFailure(AuthFailureCode.codigoInvalido)),
      );
      expect(
        await auth.handleAuthCallback(callback),
        AuthCallbackResult.signedIn,
      );
      expect((await auth.currentUser)?.hasPassword, isFalse);
      await expectLater(
        auth.handleAuthCallback(callback),
        throwsA(_authFailure(AuthFailureCode.codigoInvalido)),
      );
    }
  });

  test('refresh revocado invalida la sesión persistida y emite null', () async {
    final backend = _Backend()..confirmed = true;
    final store = _MemoryStore();
    final auth = AwsAuthRepository(
      _config,
      httpClient: backend.client,
      store: store,
      clock: () => _now,
    );
    addTearDown(auth.dispose);
    await auth.signInWithEmail(email: _email, password: _originalPassword);
    backend.rejectId = (await auth.identity)?.idToken;
    backend.rejectRefresh = true;
    final cleared = auth.authStateChanges.first;
    await expectLater(
      auth.apiClient.call('notifications', 'getUnreadCount'),
      throwsA(
        isA<AwsApiException>().having(
          (error) => error.code,
          'código',
          'unauthenticated',
        ),
      ),
    );
    expect(await cleared, isNull);
    expect(store.values, isEmpty);
    expect(await auth.currentUser, isNull);
  });
}
