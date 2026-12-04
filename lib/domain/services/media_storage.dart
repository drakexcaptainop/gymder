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
/// Backend: S3 con subida prefirmada para `avatars`, `coach-gallery`,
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

  /// Resuelve los bytes en memoria cuando la URL corresponde a un archivo local/mock.
  /// En almacenamiento remoto devuelve `null`.
  List<int>? resolveLocalBytes(String url) => null;

  /// Resuelve una URL visible (pública o firmada) para almacenamiento remoto.
  Future<String?> resolveDisplayUrl(String url) async => url;
}
