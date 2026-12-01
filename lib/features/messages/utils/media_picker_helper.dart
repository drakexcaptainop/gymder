import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// Archivo multimedia seleccionado desde el dispositivo (o inyectado en tests).
class PickedMediaFile {
  final String fileName;
  final List<int> bytes;
  final String? localPath;

  const PickedMediaFile({
    required this.fileName,
    required this.bytes,
    this.localPath,
  });
}

/// Estado explícito del selector de archivos (diferencia cancelación de fallo).
enum MediaPickStatus { picked, cancelled, error }

/// Resultado de seleccionar un archivo multimedia.
class MediaPickResult {
  final MediaPickStatus status;
  final PickedMediaFile? file;
  final String? errorMessage;

  const MediaPickResult.picked(PickedMediaFile this.file)
    : status = MediaPickStatus.picked,
      errorMessage = null;

  const MediaPickResult.cancelled()
    : status = MediaPickStatus.cancelled,
      file = null,
      errorMessage = null;

  const MediaPickResult.error(String this.errorMessage)
    : status = MediaPickStatus.error,
      file = null;

  bool get isPicked => status == MediaPickStatus.picked && file != null;
  bool get isCancelled => status == MediaPickStatus.cancelled;
  bool get isError => status == MediaPickStatus.error;
}

/// Callback inyectable para seleccionar una imagen desde galería/cámara.
typedef PickImageCallback = Future<PickedMediaFile?> Function();

/// Callback inyectable para seleccionar un video corto (máx. 30 s).
typedef PickVideoCallback = Future<PickedMediaFile?> Function();

/// Ejecuta un callback inyectado o el selector nativo distinguiendo cancelación de error.
Future<MediaPickResult> runMediaPicker(
  Future<PickedMediaFile?> Function()? customPicker, {
  required Future<MediaPickResult> Function() fallback,
}) async {
  if (customPicker == null) return fallback();
  try {
    final file = await customPicker();
    if (file == null) return const MediaPickResult.cancelled();
    if (file.bytes.isEmpty) {
      return const MediaPickResult.error(
        'El archivo seleccionado está vacío. Intenta con otro.',
      );
    }
    return MediaPickResult.picked(file);
  } catch (_) {
    return const MediaPickResult.error(
      'No pudimos abrir el selector de archivos. Intenta nuevamente.',
    );
  }
}

/// Selecciona una imagen diferenciando selección, cancelación y error de plataforma.
Future<MediaPickResult> defaultPickImageResult({
  ImageSource source = ImageSource.gallery,
}) async {
  try {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 85,
      requestFullMetadata: false,
    );
    if (file == null) return const MediaPickResult.cancelled();
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      return const MediaPickResult.error(
        'La imagen seleccionada está vacía. Intenta con otra.',
      );
    }
    return MediaPickResult.picked(
      PickedMediaFile(
        fileName: file.name,
        bytes: bytes,
        localPath: file.path,
      ),
    );
  } on PlatformException {
    return const MediaPickResult.error(
      'No pudimos acceder a tu galería. Revisa los permisos e intenta nuevamente.',
    );
  } on MissingPluginException {
    return const MediaPickResult.error(
      'El selector de imágenes no está disponible en este dispositivo.',
    );
  } catch (_) {
    return const MediaPickResult.error(
      'No pudimos seleccionar la imagen. Intenta nuevamente.',
    );
  }
}

/// Selecciona una imagen usando `image_picker` (compatibilidad con [PickImageCallback]).
Future<PickedMediaFile?> defaultPickImage({
  ImageSource source = ImageSource.gallery,
}) async {
  final result = await defaultPickImageResult(source: source);
  return result.file;
}

/// Selecciona un video corto diferenciando selección, cancelación y error.
Future<MediaPickResult> defaultPickShortVideoResult({
  ImageSource source = ImageSource.gallery,
}) async {
  try {
    final picker = ImagePicker();
    final file = await picker.pickVideo(
      source: source,
      maxDuration: const Duration(seconds: 30),
    );
    if (file == null) return const MediaPickResult.cancelled();
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      return const MediaPickResult.error(
        'El video seleccionado está vacío. Intenta con otro.',
      );
    }
    return MediaPickResult.picked(
      PickedMediaFile(
        fileName: file.name,
        bytes: bytes,
        localPath: file.path,
      ),
    );
  } on PlatformException {
    return const MediaPickResult.error(
      'No pudimos acceder a tus videos. Revisa los permisos e intenta nuevamente.',
    );
  } on MissingPluginException {
    return const MediaPickResult.error(
      'El selector de video no está disponible en este dispositivo.',
    );
  } catch (_) {
    return const MediaPickResult.error(
      'No pudimos seleccionar el video. Intenta nuevamente.',
    );
  }
}

/// Selecciona un video de hasta 30 segundos usando `image_picker`.
Future<PickedMediaFile?> defaultPickShortVideo({
  ImageSource source = ImageSource.gallery,
}) async {
  final result = await defaultPickShortVideoResult(source: source);
  return result.file;
}
