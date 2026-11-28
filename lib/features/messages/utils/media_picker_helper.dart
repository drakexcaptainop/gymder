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

/// Callback inyectable para seleccionar una imagen desde galería/cámara.
typedef PickImageCallback = Future<PickedMediaFile?> Function();

/// Callback inyectable para seleccionar un video corto (máx. 30 s).
typedef PickVideoCallback = Future<PickedMediaFile?> Function();

/// Selecciona una imagen usando `image_picker` con manejo seguro de errores
/// de plataforma o cancelación.
Future<PickedMediaFile?> defaultPickImage({
  ImageSource source = ImageSource.gallery,
}) async {
  try {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    return PickedMediaFile(
      fileName: file.name,
      bytes: bytes,
      localPath: file.path,
    );
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
}

/// Selecciona un video de hasta 30 segundos usando `image_picker`.
Future<PickedMediaFile?> defaultPickShortVideo({
  ImageSource source = ImageSource.gallery,
}) async {
  try {
    final picker = ImagePicker();
    final file = await picker.pickVideo(
      source: source,
      maxDuration: const Duration(seconds: 30),
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    return PickedMediaFile(
      fileName: file.name,
      bytes: bytes,
      localPath: file.path,
    );
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
}
