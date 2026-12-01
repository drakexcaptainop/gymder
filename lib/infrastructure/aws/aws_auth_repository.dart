import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../domain/auth/auth_repository.dart';
import '../../domain/models/student_profile.dart';
import 'aws_api_client.dart';
import 'aws_auth_store.dart';
import 'aws_coach_profile_repository.dart';
import 'aws_cognito_client.dart';
import 'aws_config.dart';
import 'aws_json.dart';
import 'aws_student_profile_repository.dart';

typedef _PendingRegistration = ({
  String originalPassword,
  String password,
  String name,
  UserRole role,
  bool confirmed,
  bool needsUpdate,
});

class AwsAuthRepository implements AuthRepository, AwsTokenSource {
  AwsAuthRepository(
    this._config, {
    http.Client? httpClient,
    AwsAuthStore? store,
    Future<bool> Function(Uri)? openUrl,
    DateTime Function()? clock,
  }) : _http = httpClient ?? http.Client(),
       _ownsHttp = httpClient == null,
       _store = store ?? AwsPreferencesAuthStore(),
       _openUrl = openUrl ?? _launch,
       _clock = clock ?? DateTime.now {
    _cognito = AwsCognitoClient(_config, _http);
    apiClient = AwsApiClient(
      apiUrl: _config.apiUrl,
      httpClient: _http,
      tokens: this,
      timeout: _config.requestTimeout,
    );
  }

  final AwsConfig _config;
  final http.Client _http;
  final bool _ownsHttp;
  final AwsAuthStore _store;
  final Future<bool> Function(Uri) _openUrl;
  final DateTime Function() _clock;
  late final AwsCognitoClient _cognito;
  late final AwsApiClient apiClient;
  final _changes = StreamController<AppUser?>.broadcast();
  final _registrations = <String, _PendingRegistration>{};
  late final Future<void> _ready = _restoreSession();
  Future<void> _lastWrite = Future.value();
  ({_Session previous, Future<_Session?> result})? _refresh;
  ({String email, String code, bool confirmed})? _recovery;
  _Session? _session;
  AppUser? _user;
  int _authRevision = 0;
  bool _processingOAuth = false;

  String get _sessionKey =>
      'aws.session.${_config.userPoolId}.${_config.userPoolClientId}';
  String get _oauthKey => '$_sessionKey.oauth';

  static Future<bool> _launch(Uri uri) => launchUrl(
    uri,
    mode: LaunchMode.externalApplication,
    webOnlyWindowName: '_self',
  );

  @override
  Stream<AppUser?> get authStateChanges => _changes.stream;

  @override
  Future<AppUser?> get currentUser => _guard(() async {
    await _ready;
    final session = await _validSession();
    if (session == null) return null;
    return _user ?? _loadProfile(session.identity.userId);
  });

  @override
  Future<AppUser?> refreshCurrentUser() => _guard(() async {
    final session = await _validSession();
    return session == null ? null : _loadProfile(session.identity.userId);
  });

  @override
  Future<AwsIdentity?> get identity async {
    await _ready;
    return _session?.identity;
  }

  Future<_Session?> _validSession() async {
    await _ready;
    final session = _session;
    if (session == null ||
        session.expiresAt.isAfter(_clock().add(const Duration(seconds: 30)))) {
      return session;
    }
    await refreshIdentity(session.identity);
    return _session;
  }

  @override
  Future<AwsIdentity?> refreshIdentity(AwsIdentity rejected) async {
    await _ready;
    final previous = _session;
    if (previous == null || previous.identity.userId != rejected.userId) {
      return null;
    }
    if (previous.identity != rejected) return previous.identity;
    final inFlight = _refresh;
    if (inFlight != null && identical(inFlight.previous, previous)) {
      return (await inFlight.result)?.identity;
    }
    final result = _refreshSession(previous);
    _refresh = (previous: previous, result: result);
    try {
      return (await result)?.identity;
    } finally {
      if (identical(_refresh?.result, result)) _refresh = null;
    }
  }

  Future<_Session?> _refreshSession(_Session previous) async {
    try {
      final response = await _cognito.invoke('GetTokensFromRefreshToken', {
        'ClientId': _config.userPoolClientId,
        'RefreshToken': previous.refreshToken,
      });
      if (!identical(_session, previous)) return null;
      final refreshed = _parseSession(
        awsObject(response['AuthenticationResult']),
        refreshToken: previous.refreshToken,
        hasPassword: previous.hasPassword,
      );
      if (refreshed.identity.userId != previous.identity.userId) {
        await expireIdentity(previous.identity);
        return null;
      }
      await _setSession(refreshed);
      return identical(_session, refreshed) ? refreshed : null;
    } on CognitoException catch (error) {
      if ({
        'NotAuthorizedException',
        'RefreshTokenReuseException',
        'UserNotFoundException',
      }.contains(error.code)) {
        await expireIdentity(previous.identity);
        return null;
      }
      throw const AwsApiException('network', 'No se pudo renovar la sesión.');
    } on TimeoutException {
      throw const AwsApiException('network', 'No se pudo renovar la sesión.');
    } on http.ClientException {
      throw const AwsApiException('network', 'No se pudo renovar la sesión.');
    }
  }

  @override
  Future<void> expireIdentity(AwsIdentity rejected) async {
    if (_session?.identity == rejected) await _clearSession();
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) => _guard(() async {
    await _ready;
    final revision = ++_authRevision;
    final session = await _passwordSession(_email(email), password);
    await _signIn(session, revision);
  });

  Future<_Session> _passwordSession(String email, String password) async {
    final response = await _cognito.invoke('InitiateAuth', {
      'AuthFlow': 'USER_PASSWORD_AUTH',
      'ClientId': _config.userPoolClientId,
      'AuthParameters': {'USERNAME': email, 'PASSWORD': password},
    });
    final result = response['AuthenticationResult'];
    if (result == null) throw const CognitoException('UnsupportedChallenge');
    return _parseSession(awsObject(result), hasPassword: true);
  }

  @override
  Future<void> signUp({
    required UserRole role,
    required String name,
    required String email,
    required String password,
  }) => _guard(() async {
    await _ready;
    final revision = ++_authRevision;
    final normalized = _email(email);
    final attributes = [
      _attribute('email', normalized),
      _attribute('name', name.trim()),
      _attribute('custom:role', role.name),
    ];
    final response = await _cognito.invoke('SignUp', {
      'ClientId': _config.userPoolClientId,
      'Username': normalized,
      'Password': password,
      'UserAttributes': attributes,
    });
    _registrations[normalized] = (
      originalPassword: password,
      password: password,
      name: name.trim(),
      role: role,
      confirmed: response['UserConfirmed'] == true,
      needsUpdate: false,
    );
    if (response['UserConfirmed'] == true) {
      await _signIn(await _passwordSession(normalized, password), revision);
    }
  });

  @override
  Future<void> updatePendingRegistration({
    required UserRole role,
    required String name,
    required String email,
    required String password,
  }) => _guard(() async {
    final normalized = _email(email);
    final pending = _registrations[normalized];
    if (pending == null) {
      await signUp(role: role, name: name, email: email, password: password);
      return;
    }
    await resendVerificationCode(email: normalized);
    _registrations[normalized] = (
      originalPassword: pending.originalPassword,
      password: password,
      name: name.trim(),
      role: role,
      confirmed: pending.confirmed,
      needsUpdate: true,
    );
  });

  @override
  Future<void> verifyEmailCode({
    required String email,
    required String code,
  }) => _guard(() async {
    await _ready;
    final revision = ++_authRevision;
    final normalized = _email(email);
    var pending = _registrations[normalized];
    if (pending?.confirmed != true) {
      try {
        await _cognito.invoke('ConfirmSignUp', {
          'ClientId': _config.userPoolClientId,
          'Username': normalized,
          'ConfirmationCode': code.trim(),
        });
      } on CognitoException catch (error) {
        // Una respuesta perdida puede dejar la cuenta ya confirmada.
        if (error.code != 'NotAuthorizedException' || pending == null) rethrow;
      }
      if (pending != null) {
        pending = (
          originalPassword: pending.originalPassword,
          password: pending.password,
          name: pending.name,
          role: pending.role,
          confirmed: true,
          needsUpdate: pending.needsUpdate,
        );
        _registrations[normalized] = pending;
      }
    }
    if (pending == null) {
      return; // La cuenta confirmada puede entrar con su contraseña.
    }
    var session = await _passwordSession(normalized, pending.originalPassword);
    if (!pending.needsUpdate) {
      await _signIn(session, revision);
      return;
    }
    await _updateAttributes(session, [
      _attribute('name', pending.name),
      _attribute('custom:role', pending.role.name),
    ]);
    if (pending.password != pending.originalPassword) {
      await _cognito.invoke('ChangePassword', {
        'AccessToken': session.accessToken,
        'PreviousPassword': pending.originalPassword,
        'ProposedPassword': pending.password,
      });
      _registrations[normalized] = (
        originalPassword: pending.password,
        password: pending.password,
        name: pending.name,
        role: pending.role,
        confirmed: true,
        needsUpdate: true,
      );
    }
    // Las claims deben incluir los atributos corregidos antes de crear el perfil.
    session = await _passwordSession(normalized, pending.password);
    await _signIn(session, revision, correction: pending);
  });

  @override
  Future<void> resendVerificationCode({required String email}) =>
      _guard(() async {
        await _cognito.invoke('ResendConfirmationCode', {
          'ClientId': _config.userPoolClientId,
          'Username': _email(email),
        });
      });

  @override
  Future<void> signInWithGoogle() => _startOAuth('Google');

  @override
  Future<void> signInWithApple() => _startOAuth('SignInWithApple');

  Future<void> _startOAuth(String provider) => _guard(() async {
    final verifier = _randomUrlToken();
    final state = _randomUrlToken();
    final endpoint = _cognito.hostedDomain;
    await _store.write(
      _oauthKey,
      jsonEncode({
        'verifier': verifier,
        'state': state,
        'expiresAt': _clock()
            .add(const Duration(minutes: 10))
            .millisecondsSinceEpoch,
      }),
    );
    final uri = endpoint.replace(
      path: '/oauth2/authorize',
      queryParameters: {
        'client_id': _config.userPoolClientId,
        'identity_provider': provider,
        'redirect_uri': _config.callbackUri,
        'response_type': 'code',
        'scope': 'openid email profile aws.cognito.signin.user.admin',
        'prompt': 'login',
        'state': state,
        'code_challenge': _urlToken(
          sha256.convert(ascii.encode(verifier)).bytes,
        ),
        'code_challenge_method': 'S256',
      },
    );
    if (!await _openUrl(uri)) {
      await _store.write(_oauthKey, null);
      throw const AuthFailure(AuthFailureCode.desconocido);
    }
  });

  @override
  Future<void> sendPasswordReset({required String email}) => _guard(() async {
    await _cognito.invoke('ForgotPassword', {
      'ClientId': _config.userPoolClientId,
      'Username': _email(email),
    });
  });

  @override
  Future<AuthCallbackResult> handleAuthCallback(Uri uri) => _guard(() async {
    final callback = Uri.parse(_config.callbackUri);
    final route = (uri.scheme, uri.authority, uri.path);
    if (route != (callback.scheme, callback.authority, callback.path) &&
        route != ('itsgymtastic', 'auth', '/callback')) {
      throw const AuthFailure(AuthFailureCode.codigoInvalido);
    }
    final params = uri.queryParameters;
    final code = params['code'];
    if (params['type'] == 'recovery') {
      final email = params['email'];
      if (email == null ||
          email.trim().isEmpty ||
          code == null ||
          !RegExp(r'^\d{6}$').hasMatch(code)) {
        throw const AuthFailure(AuthFailureCode.codigoInvalido);
      }
      _recovery = (email: _email(email), code: code, confirmed: false);
      return AuthCallbackResult.passwordRecovery;
    }
    if (code == null || code.isEmpty || _processingOAuth) {
      throw const AuthFailure(AuthFailureCode.codigoInvalido);
    }
    _processingOAuth = true;
    try {
      await _ready;
      final saved = await _store.read(_oauthKey);
      if (saved == null) {
        throw const AuthFailure(AuthFailureCode.codigoInvalido);
      }
      final proof = awsObject(jsonDecode(saved));
      if (params['state'] != proof['state'] ||
          awsInt(proof['expiresAt']) <= _clock().millisecondsSinceEpoch) {
        throw const AuthFailure(AuthFailureCode.codigoInvalido);
      }
      final revision = ++_authRevision;
      final response = await _cognito.exchange({
        'grant_type': 'authorization_code',
        'client_id': _config.userPoolClientId,
        'redirect_uri': _config.callbackUri,
        'code': code,
        'code_verifier': awsString(proof['verifier']),
      });
      final session = _parseSession({
        'IdToken': response['id_token'],
        'AccessToken': response['access_token'],
        'RefreshToken': response['refresh_token'],
      }, hasPassword: false);
      await _store.write(_oauthKey, null);
      await _signIn(session, revision);
      return AuthCallbackResult.signedIn;
    } finally {
      _processingOAuth = false;
    }
  });

  @override
  Future<void> completePasswordRecovery(String password) => _guard(() async {
    await _ready;
    final recovery = _recovery;
    if (recovery == null) {
      throw const AuthFailure(AuthFailureCode.codigoInvalido);
    }
    final revision = ++_authRevision;
    if (!recovery.confirmed) {
      await _cognito.invoke('ConfirmForgotPassword', {
        'ClientId': _config.userPoolClientId,
        'Username': recovery.email,
        'ConfirmationCode': recovery.code,
        'Password': password,
      });
      _recovery = (email: recovery.email, code: recovery.code, confirmed: true);
    }
    await _signIn(await _passwordSession(recovery.email, password), revision);
  });

  @override
  Future<void> changeEmail({required String email, String? currentPassword}) =>
      _guard(() async {
        final session = await _requireSession();
        if (session.hasPassword) {
          await _reauthenticate(session, currentPassword);
        }
        await _updateAttributes(session, [_attribute('email', _email(email))]);
        await refreshIdentity(session.identity);
        await _publishRefreshedProfile(session.identity.userId);
      });

  @override
  Future<void> changePassword({
    required String password,
    String? currentPassword,
  }) => _guard(() async {
    final session = await _requireSession();
    if (session.hasPassword &&
        (currentPassword == null || currentPassword.isEmpty)) {
      throw const AuthFailure(AuthFailureCode.credencialesInvalidas);
    }
    await _cognito.invoke('ChangePassword', {
      'AccessToken': session.accessToken,
      'ProposedPassword': password,
      if (currentPassword != null && currentPassword.isNotEmpty)
        'PreviousPassword': currentPassword,
    });
    if (!session.hasPassword && identical(_session, session)) {
      await _setSession(session.withPassword());
    }
    await _publishRefreshedProfile(session.identity.userId);
  });

  @override
  Future<void> signOut() => _guard(() async {
    await _ready;
    final session = _session;
    final revision = ++_authRevision;
    try {
      final valid = await _validSession();
      if (valid != null && session?.identity.userId == valid.identity.userId) {
        await _cognito.invoke('GlobalSignOut', {
          'AccessToken': valid.accessToken,
        });
      }
    } finally {
      if (_authRevision == revision) await _clearSession();
    }
  });

  @override
  Future<void> deleteAccount() => _guard(() async {
    final session = await _requireSession();
    final revision = _authRevision;
    await apiClient.call('account', 'deleteAccount');
    if (_authRevision == revision &&
        _session?.identity.userId == session.identity.userId) {
      await _clearSession();
    }
  });

  @override
  Future<void> markOnboardingCompleted() => _guard(() async {
    final session = await _requireSession();
    await apiClient.call('account', 'markOnboardingCompleted');
    await _publishRefreshedProfile(session.identity.userId);
  });

  Future<void> switchRole(UserRole role) => _guard(() async {
    final session = await _requireSession();
    await apiClient.call('account', 'setRole', {'role': role.name});
    await _publishRefreshedProfile(session.identity.userId);
  });

  Future<void> dispose() async {
    if (_ownsHttp) _http.close();
    await _changes.close();
  }

  Future<_Session> _requireSession() async =>
      await _validSession() ??
      (throw const AuthFailure(AuthFailureCode.credencialesInvalidas));

  Future<void> _reauthenticate(_Session session, String? password) async {
    if (password == null || password.isEmpty) {
      throw const AuthFailure(AuthFailureCode.credencialesInvalidas);
    }
    final proof = await _passwordSession(session.email, password);
    if (proof.identity.userId != session.identity.userId) {
      throw const AuthFailure(AuthFailureCode.credencialesInvalidas);
    }
  }

  Future<void> _updateAttributes(
    _Session session,
    List<AwsJson> attributes,
  ) async {
    await _cognito.invoke('UpdateUserAttributes', {
      'AccessToken': session.accessToken,
      'UserAttributes': attributes,
    });
  }

  Future<void> _signIn(
    _Session session,
    int revision, {
    _PendingRegistration? correction,
  }) async {
    if (_authRevision != revision) return;
    _user = null;
    await _setSession(session);
    var profile = await _loadProfile(session.identity.userId);
    if (_authRevision != revision || profile == null) return;
    if (correction != null) {
      // PostConfirmation puede crear el perfil antes de corregir las claims.
      await _applyRegistrationCorrection(profile, correction);
      profile = await _loadProfile(session.identity.userId);
    }
    if (_authRevision == revision && profile != null) {
      _registrations.clear();
      _recovery = null;
      _emit(profile);
    }
  }

  Future<void> _applyRegistrationCorrection(
    AppUser profile,
    _PendingRegistration correction,
  ) async {
    if (profile.role != correction.role) {
      await apiClient.call('account', 'setRole', {
        'role': correction.role.name,
      });
    }
    if (profile.name == correction.name) return;
    if (correction.role == UserRole.coach) {
      await AwsCoachProfileRepository(
        apiClient,
      ).ensureCoachProfile(profileId: profile.id, displayName: correction.name);
    } else {
      final repository = AwsStudentProfileRepository(apiClient);
      final student =
          await repository.getStudentProfile(profile.id) ??
          StudentProfile(userId: profile.id);
      await repository.updateStudentProfile(
        student.copyWith(name: correction.name),
      );
    }
  }

  Future<void> _publishRefreshedProfile(String userId) async {
    final profile = await _loadProfile(userId);
    if (profile != null) _emit(profile);
  }

  Future<AppUser?> _loadProfile(String userId) async {
    final revision = _authRevision;
    if (_session?.identity.userId != userId) return null;
    final data = awsObject(await apiClient.call('account', 'getProfile'));
    final session = _session;
    if (session?.identity.userId != userId || _authRevision != revision) {
      return null;
    }
    if (data['id'] != userId) {
      throw const AuthFailure(AuthFailureCode.credencialesInvalidas);
    }
    return _user = decodeAppUser({
      ...data,
      'email': session!.email,
      'hasPassword': session.hasPassword,
    });
  }

  void _emit(AppUser? user) {
    if (!_changes.isClosed) _changes.add(user);
  }

  Future<void> _restoreSession() async {
    final saved = await _store.read(_sessionKey);
    if (saved == null) return;
    try {
      final json = awsObject(jsonDecode(saved));
      _session = _parseSession(json, hasPassword: awsBool(json['hasPassword']));
    } on FormatException {
      await _store.write(_sessionKey, null);
    } on TypeError {
      await _store.write(_sessionKey, null);
    }
  }

  Future<void> _clearSession() async {
    _authRevision++;
    _user = null;
    _registrations.clear();
    _recovery = null;
    final clearing = _setSession(null);
    _emit(null);
    await clearing;
    await _store.write(_oauthKey, null);
  }

  Future<void> _setSession(_Session? session) {
    _session = session;
    final stored = session == null ? null : jsonEncode(session.toJson());
    final write = _lastWrite.then((_) => _store.write(_sessionKey, stored));
    _lastWrite = write.then((_) {}, onError: (Object _, StackTrace _) {});
    return write;
  }

  _Session _parseSession(
    AwsJson values, {
    required bool hasPassword,
    String? refreshToken,
  }) {
    final token = awsString(values['IdToken']);
    final parts = token.split('.');
    if (parts.length != 3) {
      throw const FormatException('Token de Cognito inválido.');
    }
    final claims = awsObject(
      jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1])))),
    );
    if (claims['iss'] !=
            'https://cognito-idp.${_config.region}.amazonaws.com/${_config.userPoolId}' ||
        claims['aud'] != _config.userPoolClientId ||
        claims['token_use'] != 'id') {
      throw const FormatException('El token pertenece a otro proveedor.');
    }
    return _Session(
      identity: (userId: awsString(claims['sub']), idToken: token),
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        awsInt(claims['exp']) * 1000,
        isUtc: true,
      ),
      email: claims['email'] as String? ?? '',
      accessToken: awsString(values['AccessToken']),
      refreshToken:
          (values['RefreshToken'] as String?) ?? awsString(refreshToken),
      hasPassword: hasPassword,
    );
  }

  static AwsJson _attribute(String name, String value) => {
    'Name': name,
    'Value': value,
  };
  static String _email(String email) => email.trim().toLowerCase();
  static String _urlToken(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  static String _randomUrlToken() {
    final random = Random.secure();
    return _urlToken(List.generate(32, (_) => random.nextInt(256)));
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on CognitoException catch (error) {
      throw AuthFailure(switch (error.code) {
        'UsernameExistsException' ||
        'AliasExistsException' => AuthFailureCode.correoEnUso,
        'NotAuthorizedException' ||
        'UserNotFoundException' ||
        'UserNotConfirmedException' ||
        'InvalidPasswordException' => AuthFailureCode.credencialesInvalidas,
        'CodeMismatchException' ||
        'ExpiredCodeException' ||
        'invalid_grant' => AuthFailureCode.codigoInvalido,
        'Unavailable' => AuthFailureCode.sinConexion,
        _ => AuthFailureCode.desconocido,
      });
    } on AwsApiException catch (error) {
      throw AuthFailure(switch (error.code) {
        'unauthenticated' => AuthFailureCode.credencialesInvalidas,
        'network' => AuthFailureCode.sinConexion,
        _ => AuthFailureCode.desconocido,
      });
    } on AuthFailure {
      rethrow;
    } catch (error) {
      throw AuthFailure(
        error is http.ClientException || isConnectionFailure(error)
            ? AuthFailureCode.sinConexion
            : AuthFailureCode.desconocido,
      );
    }
  }
}

class _Session {
  const _Session({
    required this.identity,
    required this.expiresAt,
    required this.email,
    required this.accessToken,
    required this.refreshToken,
    required this.hasPassword,
  });
  final AwsIdentity identity;
  final DateTime expiresAt;
  final String email;
  final String accessToken;
  final String refreshToken;
  final bool hasPassword;

  AwsJson toJson() => {
    'IdToken': identity.idToken,
    'AccessToken': accessToken,
    'RefreshToken': refreshToken,
    'hasPassword': hasPassword,
  };

  _Session withPassword() => _Session(
    identity: identity,
    expiresAt: expiresAt,
    email: email,
    accessToken: accessToken,
    refreshToken: refreshToken,
    hasPassword: true,
  );
}
