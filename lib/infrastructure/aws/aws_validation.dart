import 'aws_api_client.dart';

Future<String> requireAwsActor(AwsApiClient api, [String? expected]) async {
  final actor = await api.currentUserId;
  if (actor == null || (expected != null && expected != actor)) {
    throw StateError('Identidad no válida');
  }
  return actor;
}

String? awsOptionalText(String? value) {
  final text = value?.trim();
  return text == null || text.isEmpty ? null : text;
}

void validateAwsMediaReference(String value, String bucket, String ownerId) {
  final uri = Uri.tryParse(value);
  final prefix = switch (bucket) {
    'chat-media' => 'chat',
    'verification-docs' => 'verification',
    _ => throw ArgumentError('Carpeta privada inválida.'),
  };
  if (uri == null ||
      uri.scheme != 'storage' ||
      uri.authority != bucket ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.pathSegments.length != 3 ||
      uri.pathSegments.first != prefix ||
      uri.pathSegments[1] != ownerId ||
      !RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(uri.pathSegments.last) ||
      {'.', '..'}.contains(uri.pathSegments.last)) {
    throw ArgumentError('Ruta de archivo inválida');
  }
}
