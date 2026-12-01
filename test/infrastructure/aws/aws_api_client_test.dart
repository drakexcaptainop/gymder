import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/infrastructure/aws/aws_api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Tokens implements AwsTokenSource {
  AwsIdentity? current = (userId: 'persona', idToken: 'anterior');
  int refreshes = 0;
  int expirations = 0;

  @override
  Future<AwsIdentity?> get identity async => current;

  @override
  Future<AwsIdentity?> refreshIdentity(AwsIdentity rejected) async {
    expect(rejected.idToken, 'anterior');
    refreshes++;
    return current = (userId: 'persona', idToken: 'nuevo');
  }

  @override
  Future<void> expireIdentity(AwsIdentity rejected) async {
    expect(rejected, current);
    expirations++;
    current = null;
  }
}

http.Response _json(Object? data, int status) =>
    http.Response.bytes(utf8.encode(jsonEncode(data)), status);

void main() {
  test('envía JSON UTF-8 por POST sin Authorization para invitados', () async {
    final client = AwsApiClient(
      apiUrl: 'https://api.example.test/prod/',
      httpClient: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/prod/v1/coaches/getCoachesBySpecialty');
        expect(request.headers['content-type'], 'application/json');
        expect(request.headers['authorization'], isNull);
        expect(jsonDecode(utf8.decode(request.bodyBytes)), {
          'specialty': 'Nutrición',
        });
        return _json({
          'data': ['Campeón'],
        }, 200);
      }),
    );
    expect(
      await client.call('coaches', 'getCoachesBySpecialty', {
        'specialty': 'Nutrición',
      }),
      ['Campeón'],
    );
  });

  test(
    'mapea errores Dart y conserva el mensaje y detalle de errores remotos',
    () async {
      String code = 'state_error';
      final client = AwsApiClient(
        apiUrl: 'https://api.example.test',
        httpClient: MockClient(
          (_) async => _json({
            'error': {
              'code': code,
              'message': 'Operación inválida',
              'detail': 'detalle',
            },
          }, 400),
        ),
      );

      await expectLater(
        client.call('plans', 'createPlan'),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'mensaje',
            'Operación inválida',
          ),
        ),
      );
      code = 'argument_error';
      await expectLater(
        client.call('plans', 'createPlan'),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'mensaje',
            'Operación inválida',
          ),
        ),
      );
      for (final remoteCode in ['forbidden', 'not_found', 'internal']) {
        code = remoteCode;
        await expectLater(
          client.call('plans', 'createPlan'),
          throwsA(
            isA<AwsApiException>()
                .having((error) => error.code, 'código', remoteCode)
                .having(
                  (error) => error.message,
                  'mensaje',
                  'Operación inválida',
                )
                .having((error) => error.detail, 'detalle', 'detalle'),
          ),
        );
      }
    },
  );

  test('401 nativo refresca la identidad y reintenta una sola vez', () async {
    final tokens = _Tokens();
    final headers = <String?>[];
    final client = AwsApiClient(
      apiUrl: 'https://api.example.test',
      tokens: tokens,
      httpClient: MockClient((request) async {
        headers.add(request.headers['authorization']);
        if (headers.length == 1) return _json({'message': 'Unauthorized'}, 401);
        return _json({'data': 8}, 200);
      }),
    );
    expect(await client.call('notifications', 'getUnreadCount'), 8);
    expect(headers, ['Bearer anterior', 'Bearer nuevo']);
    expect(tokens.refreshes, 1);
    expect(tokens.expirations, 0);
  });

  test('dos rechazos invalidan la sesión y terminan la solicitud', () async {
    final tokens = _Tokens();
    var calls = 0;
    final client = AwsApiClient(
      apiUrl: 'https://api.example.test',
      tokens: tokens,
      httpClient: MockClient((_) async {
        calls++;
        return _json({
          'error': {'code': 'unauthenticated', 'message': 'Sesión expirada'},
        }, 401);
      }),
    );
    await expectLater(
      client.call('chat', 'getMessages'),
      throwsA(isA<AwsApiException>()),
    );
    expect(calls, 2);
    expect(tokens.refreshes, 1);
    expect(tokens.expirations, 1);
    expect(await client.currentUserId, isNull);
  });

  test('traduce tiempo de espera y fallo de conexión', () async {
    final pending = Completer<http.Response>();
    final client = AwsApiClient(
      apiUrl: 'https://api.example.test',
      timeout: const Duration(milliseconds: 10),
      httpClient: MockClient((_) => pending.future),
    );
    await expectLater(
      client.call('coaches', 'getDiscoveryCoaches'),
      throwsA(
        isA<AwsApiException>().having(
          (error) => error.code,
          'código',
          'network',
        ),
      ),
    );
    pending.complete(_json({'data': []}, 200));

    final offline = AwsApiClient(
      apiUrl: 'https://api.example.test',
      httpClient: MockClient(
        (_) async => throw http.ClientException('sin red'),
      ),
    );
    await expectLater(
      offline.call('coaches', 'getDiscoveryCoaches'),
      throwsA(
        isA<AwsApiException>().having(
          (error) => error.code,
          'código',
          'network',
        ),
      ),
    );
  });
}
