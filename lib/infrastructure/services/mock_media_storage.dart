import '../../domain/services/media_storage.dart';

class MockMediaStorage implements MediaStorage {
  final Map<String, MediaUploadResult> _uploads = {};

  @override
  Future<MediaUploadResult> uploadMedia({
    required String ownerId,
    required String fileName,
    required MediaType mediaType,
    required List<int> bytes,
    String folder = 'general',
  }) async {
    final trimmedOwner = ownerId.trim();
    final sanitizedName = fileName.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    if (trimmedOwner.isEmpty || sanitizedName.isEmpty) {
      throw ArgumentError('ownerId y fileName son obligatorios');
    }
    if (bytes.isEmpty) {
      throw ArgumentError('El archivo no puede estar vacío');
    }

    final cleanFolder = folder.trim().isEmpty ? 'general' : folder.trim();
    final storagePath = '$cleanFolder/$trimmedOwner/$sanitizedName';
    final result = MediaUploadResult(
      url: 'local://media/$storagePath',
      storagePath: storagePath,
      mediaType: mediaType,
      sizeBytes: bytes.length,
    );
    _uploads[storagePath] = result;
    return result;
  }

  @override
  Future<void> deleteMedia(String storagePath) async {
    _uploads.remove(storagePath);
  }

  /// Útil para verificar en pruebas si una ruta existe en memoria.
  bool containsPath(String storagePath) => _uploads.containsKey(storagePath);
}
