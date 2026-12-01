import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../ui/ui.dart';
import '../../messages/utils/media_picker_helper.dart';

enum CoachPhotoKind { avatar, gallery }

/// Conserva los bytes de una selección mientras se sube o se reintenta.
class CoachPhotoSelection extends ChangeNotifier {
  CoachPhotoKind? kind;
  PickedMediaFile? file;
  String? error;
  bool busy = false;
  bool _disposed = false;
  Future<void> Function()? _retry;

  Future<void> select({
    required CoachPhotoKind kind,
    required PickImageCallback? picker,
    required Future<String?> Function(PickedMediaFile) upload,
    VoidCallback? onSuccess,
  }) async {
    if (busy) return;
    this.kind = kind;
    file = null;
    error = null;
    busy = true;
    notifyListeners();

    final result = await runMediaPicker(
      picker,
      fallback: defaultPickImageResult,
    );
    if (_disposed) return;
    busy = false;
    if (result.file case final selected?) {
      file = selected;
      _retry = () => _upload(selected, upload, onSuccess);
      await retry();
    } else {
      error = result.errorMessage;
      _retry = () => select(
        kind: kind,
        picker: picker,
        upload: upload,
        onSuccess: onSuccess,
      );
      notifyListeners();
    }
  }

  Future<void> retry() async {
    if (!busy) await _retry?.call();
  }

  Future<void> _upload(
    PickedMediaFile selected,
    Future<String?> Function(PickedMediaFile) upload,
    VoidCallback? onSuccess,
  ) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      final failure = await upload(selected);
      if (_disposed) return;
      if (failure == null) {
        file = null;
        _retry = null;
        onSuccess?.call();
      } else {
        error = failure;
      }
    } catch (_) {
      if (!_disposed) error = 'No pudimos subir la foto. Intenta de nuevo.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  void clear() {
    if (busy) return;
    kind = null;
    file = null;
    error = null;
    _retry = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class CoachPhotoUploadStatus extends StatelessWidget {
  const CoachPhotoUploadStatus({
    super.key,
    required this.selection,
    required this.kind,
  });

  final CoachPhotoSelection selection;
  final CoachPhotoKind kind;

  @override
  Widget build(BuildContext context) {
    if (selection.kind != kind) return const SizedBox.shrink();
    final file = selection.file;
    final error = selection.error;
    if (file == null && error == null && !selection.busy) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (file != null)
            SizedBox.square(
              dimension: 88,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.control),
                child: Image.memory(
                  Uint8List.fromList(file.bytes),
                  fit: BoxFit.cover,
                  semanticLabel: 'Vista previa de la foto seleccionada',
                  errorBuilder: (_, _, _) => const Icon(LucideIcons.image),
                ),
              ),
            ),
          if (selection.busy)
            Semantics(
              liveRegion: true,
              child: Text(
                file == null ? 'Abriendo galería…' : 'Subiendo foto…',
              ),
            ),
          if (error != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: AppTypography.secondary.copyWith(
                  color: AppColors.errorText,
                ),
              ),
            ),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                SecondaryButton(
                  label: 'Reintentar foto',
                  onPressed: selection.retry,
                  expand: false,
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size.square(AppSpacing.minTouch),
                  ),
                  onPressed: selection.clear,
                  child: const Text('Descartar selección'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
