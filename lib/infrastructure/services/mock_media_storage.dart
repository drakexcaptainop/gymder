import '../../domain/services/media_storage.dart';

class MockMediaStorage implements MediaStorage {
  final Map<String, MediaUploadResult> _uploads = {};
  final Map<String, List<int>> _bytesByUrl = {};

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
    final url = 'local://media/$storagePath';
    final result = MediaUploadResult(
      url: url,
      storagePath: storagePath,
      mediaType: mediaType,
      sizeBytes: bytes.length,
    );
    _uploads[storagePath] = result;
    _bytesByUrl[url] = List<int>.unmodifiable(bytes);
    return result;
  }

  @override
  Future<void> deleteMedia(String storagePath) async {
    final removed = _uploads.remove(storagePath);
    if (removed != null) {
      _bytesByUrl.remove(removed.url);
    }
  }

  @override
  List<int>? resolveLocalBytes(String url) => _bytesByUrl[url];

  @override
  Future<String?> resolveDisplayUrl(String url) async => url;

  /// Útil para verificar en pruebas si una ruta existe en memoria.
  bool containsPath(String storagePath) => _uploads.containsKey(storagePath);
}
