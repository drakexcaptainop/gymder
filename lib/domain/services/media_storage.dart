/// Tipo de archivo multimedia permitido.
enum MediaType { image, video, document }

/// Resultado de subir un archivo al almacenamiento de medios.
class MediaUploadResult {
  final String url;
  final String storagePath;
  final MediaType mediaType;
  final int sizeBytes;

  const MediaUploadResult({
    required this.url,
    required this.storagePath,
    required this.mediaType,
    required this.sizeBytes,
  });
}

/// Puerto de almacenamiento multimedia (fotos de perfil, galería, videos y
/// documentos de verificación).
/// Supabase: Supabase Storage buckets `avatars`, `coach-gallery`,
/// `verification-docs` y `chat-media` (upload / remove / public or signed URL).
abstract class MediaStorage {
  /// Sube bytes y devuelve la URL pública o firmada y su ruta interna.
  Future<MediaUploadResult> uploadMedia({
    required String ownerId,
    required String fileName,
    required MediaType mediaType,
    required List<int> bytes,
    String folder = 'general',
  });

  /// Elimina un archivo previamente subido por su [storagePath].
  Future<void> deleteMedia(String storagePath);
}
