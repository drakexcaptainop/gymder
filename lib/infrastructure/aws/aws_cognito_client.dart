import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'aws_api_client.dart';
import 'aws_config.dart';
import 'aws_json.dart';

class CognitoException implements Exception {
  const CognitoException(this.code);

  final String code;
}

class AwsCognitoClient {
  AwsCognitoClient(this._config, this._http);

  final AwsConfig _config;
  final http.Client _http;

  Uri get hostedDomain {
    final domain = _config.cognitoDomain.trim();
    final uri = Uri.tryParse(
      domain.contains('://') ? domain : 'https://$domain',
    );
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const CognitoException('MissingHostedDomain');
    }
    return uri;
  }

  Future<AwsJson> invoke(String operation, AwsJson body) =>
      _post(Uri.https('cognito-idp.${_config.region}.amazonaws.com', '/'), {
        'X-Amz-Target': 'AWSCognitoIdentityProviderService.$operation',
        'Content-Type': 'application/x-amz-json-1.0',
      }, jsonEncode(body));

  Future<AwsJson> exchange(Map<String, String> form) => _post(
    hostedDomain.replace(path: '/oauth2/token'),
    {'Content-Type': 'application/x-www-form-urlencoded'},
    Uri(queryParameters: form).query,
  );

  Future<AwsJson> _post(
    Uri uri,
    Map<String, String> headers,
    String body,
  ) async {
    final abort = Completer<void>();
    final request =
        http.AbortableRequest('POST', uri, abortTrigger: abort.future)
          ..headers.addAll(headers)
          ..bodyBytes = utf8.encode(body);
    final response = await _http
        .send(request)
        .then(http.Response.fromStream)
        .timeout(
          _config.requestTimeout,
          onTimeout: () {
            abort.complete();
            throw TimeoutException('Cognito tardó demasiado en responder.');
          },
        );
    final json = response.bodyBytes.isEmpty
        ? const <String, Object?>{}
        : awsObject(jsonDecode(utf8.decode(response.bodyBytes)));
    if (response.statusCode != 200) {
      if (response.statusCode >= 500) {
        throw const CognitoException('Unavailable');
      }
      final type = (json['__type'] ?? json['error']) as String?;
      throw CognitoException(type?.split('#').last ?? 'Unknown');
    }
    return json;
  }
}
