import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../domain/services/media_storage.dart';
import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';

enum AwsUploadStage { preparing, uploading, retrying, completed, failed }

typedef AwsUploadProgress = ({
  AwsUploadStage stage,
  int attempt,
  int totalBytes,
});

class AwsMediaStorage implements MediaStorage {
  AwsMediaStorage(
    this._api, {
    http.Client? httpClient,
    Duration uploadTimeout = const Duration(minutes: 2),
  }) : _http = httpClient ?? http.Client(),
       _uploadTimeout = uploadTimeout;

  final AwsApiClient _api;
  final http.Client _http;
  final Duration _uploadTimeout;

  static const _prefixes = {
    'avatars': 'avatars',
    'coach-gallery': 'gallery',
    'verification-docs': 'verification',
    'chat-media': 'chat',
  };
  static const _contentTypes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'mp4': 'video/mp4',
    'mov': 'video/quicktime',
    'webm': 'video/webm',
    '3gp': 'video/3gpp',
    '3gpp': 'video/3gpp',
    'pdf': 'application/pdf',
  };

  @override
  Future<MediaUploadResult> uploadMedia({
    required String ownerId,
    required String fileName,
    required MediaType mediaType,
    required List<int> bytes,
    String folder = 'general',
    void Function(AwsUploadProgress)? onProgress,
  }) async {
    await requireAwsActor(_api, ownerId);
    final bucket = folder == 'general' ? 'avatars' : folder;
    final prefix = _prefixes[bucket];
    if (prefix == null) throw ArgumentError('Carpeta de archivos inválida.');
    final name = fileName.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final dot = name.lastIndexOf('.');
    final declaredType = dot < 0
        ? null
        : _contentTypes[name.substring(dot + 1).toLowerCase()];
    final detectedType = mediaType == MediaType.video
        ? null
        : _imageType(bytes);
    final contentType = detectedType?.mime ?? declaredType;
    final size = bytes.length;
    if (contentType == null || size == 0) {
      throw ArgumentError(
        'Usa un archivo compatible con contenido. Las fotos pueden ser JPEG, PNG o WebP.',
      );
    }
    final isImage = contentType.startsWith('image/');
    final isVideo = contentType.startsWith('video/');
    final allowed = switch (mediaType) {
      MediaType.image => isImage,
      MediaType.video => isVideo && bucket == 'coach-gallery',
      MediaType.document =>
        bucket == 'verification-docs' &&
            (isImage || contentType == 'application/pdf'),
    };
    if (!allowed) {
      throw ArgumentError('Formato de archivo inválido para esta carpeta.');
    }
    final maxMb = bucket == 'verification-docs'
        ? 20
        : isVideo
        ? 50
        : 5;
    if (size > maxMb * 1024 * 1024) {
      throw ArgumentError('El archivo excede el límite de $maxMb MiB.');
    }
    final objectOwner = bucket == 'coach-gallery'
        ? await _coachId(ownerId)
        : ownerId;
    final random = Random.secure();
    final unique = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    // S3 recibe el mismo path en los dos intentos. Evita un segundo objeto
    // cuando el servidor recibió el primer PUT, pero se perdió su respuesta.
    final extension = detectedType != null && detectedType.mime != declaredType
        ? detectedType.extension
        : name.substring(dot);
    final base = dot > 0 ? name.substring(0, dot) : name;
    final stem = base.substring(
      0,
      min(base.length, 200 - unique.length - 1 - extension.length),
    );
    final path = '$prefix/$objectOwner/${unique}_$stem$extension';
    final storagePath = '$bucket/$path';
    final body = Uint8List.fromList(bytes);
    void progress(AwsUploadStage stage, int attempt) =>
        onProgress?.call((stage: stage, attempt: attempt, totalBytes: size));

    for (var attempt = 1; attempt <= 2; attempt++) {
      progress(
        attempt == 1 ? AwsUploadStage.preparing : AwsUploadStage.retrying,
        attempt,
      );
      try {
        final signed = awsObject(
          await _api.call('media', 'presign', {
            'bucket': bucket,
            'path': path,
            'contentType': contentType,
            'sizeBytes': size,
          }),
        );
        final uploadUrl = _httpsUrl(signed['uploadUrl']);
        final url = awsString(signed['publicUrl']);
        if (bucket == 'avatars' || bucket == 'coach-gallery') {
          _httpsUrl(url);
        } else {
          validateAwsMediaReference(url, bucket, ownerId);
          if (url != 'storage://$storagePath') {
            throw const AwsApiException(
              'internal',
              'El servidor devolvió una ruta de archivo inesperada.',
            );
          }
        }
        progress(AwsUploadStage.uploading, attempt);
        await _put(uploadUrl, contentType, body);
        progress(AwsUploadStage.completed, attempt);
        return MediaUploadResult(
          url: url,
          storagePath: storagePath,
          mediaType: mediaType,
          sizeBytes: size,
        );
      } on AwsApiException catch (error) {
        if (attempt == 1 &&
            ({'upload', 'network'}.contains(error.code) ||
                (error.status ?? 0) >= 500)) {
          continue;
        }
        progress(AwsUploadStage.failed, attempt);
        rethrow;
      } catch (_) {
        progress(AwsUploadStage.failed, attempt);
        rethrow;
      }
    }
    throw StateError('No se pudo subir el archivo.');
  }

  ({String mime, String extension})? _imageType(List<int> bytes) {
    bool matches(List<int> signature, [int offset = 0]) =>
        bytes.length >= offset + signature.length &&
        signature.indexed.every((part) => bytes[offset + part.$1] == part.$2);

    if (matches([0xff, 0xd8, 0xff])) {
      return (mime: 'image/jpeg', extension: '.jpg');
    }
    if (matches([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
      return (mime: 'image/png', extension: '.png');
    }
    if (matches([0x52, 0x49, 0x46, 0x46]) &&
        matches([0x57, 0x45, 0x42, 0x50], 8)) {
      return (mime: 'image/webp', extension: '.webp');
    }
    return null;
  }

  Future<String> _coachId(String ownerId) async {
    final id = await _api.call('coach-profile', 'getCoachIdForProfile', {
      'profileId': ownerId,
    });
    if (id is! String || id.isEmpty) {
      throw StateError(
        'Completa el perfil del coach antes de subir archivos a la galería.',
      );
    }
    return id;
  }

  Future<void> _put(Uri url, String contentType, Uint8List bytes) async {
    final abort = Completer<void>();
    final request =
        http.AbortableRequest('PUT', url, abortTrigger: abort.future)
          ..followRedirects = false
          ..headers['Content-Type'] = contentType
          ..bodyBytes = bytes;
    try {
      final response = await _http
          .send(request)
          .then(http.Response.fromStream)
          .timeout(
            _uploadTimeout,
            onTimeout: () {
              abort.complete();
              throw const AwsApiException(
                'upload',
                'La subida del archivo tardó demasiado.',
              );
            },
          );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AwsApiException(
          'upload',
          'El servidor de archivos rechazó la subida.',
          status: response.statusCode,
        );
      }
    } on http.ClientException {
      throw const AwsApiException(
        'upload',
        'Se perdió la conexión al subir el archivo.',
      );
    }
  }

  Uri _httpsUrl(Object? value) {
    final uri = value is String ? Uri.tryParse(value) : null;
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const AwsApiException(
        'internal',
        'El servidor devolvió una URL de archivo inválida.',
      );
    }
    return uri;
  }

  @override
  Future<void> deleteMedia(String storagePath) async {
    final parts = storagePath.split('/');
    if (parts.length != 4 ||
        _prefixes[parts.first] == null ||
        _prefixes[parts.first] != parts[1] ||
        parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
      throw ArgumentError('Ruta de archivo inválida.');
    }
    await _api.call('media', 'deleteMedia', {'storagePath': storagePath});
  }

  @override
  List<int>? resolveLocalBytes(String url) => null;

  @override
  Future<String?> resolveDisplayUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null &&
        uri.hasAuthority &&
        (uri.scheme == 'https' || uri.scheme == 'http')) {
      return url;
    }
    if (uri == null ||
        uri.pathSegments.length != 3 ||
        !{'chat-media', 'verification-docs'}.contains(uri.host)) {
      throw ArgumentError('Ruta de archivo inválida.');
    }
    validateAwsMediaReference(url, uri.host, uri.pathSegments[1]);
    final signed = await _api.call('media', 'resolveDisplayUrl', {'url': url});
    return _httpsUrl(signed).toString();
  }
}
