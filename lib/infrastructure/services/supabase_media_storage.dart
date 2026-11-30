import 'dart:math';
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/services/media_storage.dart';
import '../supabase_coach_support.dart';

class SupabaseMediaStorage implements MediaStorage {
  SupabaseMediaStorage(this._client);
  final SupabaseClient _client;
  static const _mimes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'heic': 'image/heic',
    'heif': 'image/heif',
    'gif': 'image/gif',
    'mp4': 'video/mp4',
    'mov': 'video/quicktime',
    'webm': 'video/webm',
    '3gp': 'video/3gpp',
    '3gpp': 'video/3gpp',
    'pdf': 'application/pdf',
  };
  static const _images = {'jpg', 'jpeg', 'png', 'webp', 'heic', 'heif'};
  static const _buckets = {
    'avatars',
    'coach-gallery',
    'verification-docs',
    'chat-media',
  };
  @override
  Future<MediaUploadResult> uploadMedia({
    required String ownerId,
    required String fileName,
    required MediaType mediaType,
    required List<int> bytes,
    String folder = 'general',
  }) async {
    coachActor(_client, ownerId);
    final bucket = folder == 'general' || folder == 'avatars'
        ? 'avatars'
        : folder;
    if (!_buckets.contains(bucket)) throw ArgumentError('Carpeta inválida');
    final name = fileName.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    final allowed = {
      ..._images,
      if (bucket != 'verification-docs') 'gif',
      if (bucket == 'verification-docs') 'pdf',
      if (bucket == 'coach-gallery') ...{'mp4', 'mov', 'webm', '3gp', '3gpp'},
    };
    final mime = _mimes[ext];
    final actualType = mime?.startsWith('image/') == true
        ? MediaType.image
        : mime?.startsWith('video/') == true
        ? MediaType.video
        : MediaType.document;
    final max =
        (bucket == 'coach-gallery'
            ? 50
            : bucket == 'verification-docs'
            ? 20
            : 10) *
        1024 *
        1024;
    if (name.isEmpty ||
        bytes.isEmpty ||
        bytes.length > max ||
        !allowed.contains(ext) ||
        (mediaType != actualType &&
            !(bucket == 'verification-docs' &&
                mediaType == MediaType.document &&
                actualType == MediaType.image)))
      throw ArgumentError('Archivo inválido o excede el límite del bucket');
    final random = Random.secure();
    final unique =
        '${DateTime.now().microsecondsSinceEpoch}_${List.generate(4, (_) => random.nextInt(1 << 32).toRadixString(16)).join()}_$name';
    final object = '$ownerId/$unique';
    await _client.storage
        .from(bucket)
        .uploadBinary(
          object,
          Uint8List.fromList(bytes),
          fileOptions: FileOptions(contentType: mime, upsert: false),
        );
    final url = bucket == 'avatars' || bucket == 'coach-gallery'
        ? _client.storage.from(bucket).getPublicUrl(object)
        : 'storage://$bucket/$object';
    return MediaUploadResult(
      url: url,
      storagePath: '$bucket/$object',
      mediaType: mediaType,
      sizeBytes: bytes.length,
    );
  }

  @override
  Future<void> deleteMedia(String storagePath) async {
    final parts = storagePath.split('/');
    if (parts.length < 3 ||
        !_buckets.contains(parts.first) ||
        parts.skip(1).any((p) => p.isEmpty || p == '.' || p == '..'))
      throw ArgumentError('Ruta inválida');
    await _client.storage.from(parts.first).remove([parts.skip(1).join('/')]);
  }

  @override
  List<int>? resolveLocalBytes(String url) => null;
  @override
  Future<String?> resolveDisplayUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) throw ArgumentError('URL inválida');
    if (uri.scheme == 'http' || uri.scheme == 'https') return url;
    if (uri.scheme != 'storage' ||
        !{'verification-docs', 'chat-media'}.contains(uri.host) ||
        uri.pathSegments.length < 2 ||
        uri.pathSegments.any((p) => p.isEmpty || p == '.' || p == '..') ||
        uri.hasQuery ||
        uri.hasFragment)
      throw ArgumentError('Ruta inválida');
    return _client.storage
        .from(uri.host)
        .createSignedUrl(uri.pathSegments.join('/'), 60);
  }
}
