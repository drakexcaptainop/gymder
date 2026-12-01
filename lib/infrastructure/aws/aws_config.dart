class AwsConfig {
  const AwsConfig({
    required this.apiUrl,
    required this.region,
    required this.userPoolId,
    required this.userPoolClientId,
    required this.cognitoDomain,
    this.callbackUri = 'itsgymtastic://auth/callback',
    this.requestTimeout = const Duration(seconds: 20),
    this.uploadTimeout = const Duration(minutes: 2),
    this.chatPollInterval = const Duration(seconds: 3),
    this.listPollInterval = const Duration(seconds: 15),
  });

  const AwsConfig.fromEnvironment()
    : this(
        apiUrl: const String.fromEnvironment('AWS_API_URL'),
        region: const String.fromEnvironment('AWS_REGION'),
        userPoolId: const String.fromEnvironment('AWS_USER_POOL_ID'),
        userPoolClientId: const String.fromEnvironment(
          'AWS_USER_POOL_CLIENT_ID',
        ),
        cognitoDomain: const String.fromEnvironment('AWS_COGNITO_DOMAIN'),
        callbackUri: const String.fromEnvironment(
          'AWS_AUTH_CALLBACK_URL',
          defaultValue: 'itsgymtastic://auth/callback',
        ),
      );

  final String apiUrl;
  final String region;
  final String userPoolId;
  final String userPoolClientId;
  final String cognitoDomain;
  final String callbackUri;
  final Duration requestTimeout;
  final Duration uploadTimeout;
  final Duration chatPollInterval;
  final Duration listPollInterval;

  bool get isConfigured =>
      apiUrl.isNotEmpty &&
      region.isNotEmpty &&
      userPoolId.isNotEmpty &&
      userPoolClientId.isNotEmpty;
}
