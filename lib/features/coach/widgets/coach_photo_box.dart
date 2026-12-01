import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/dependencies.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/services/media_storage.dart';
import '../../../ui/ui.dart';

/// Avatar remoto o cargado en memoria por el almacenamiento local.
class CoachAvatar extends StatelessWidget {
  const CoachAvatar({
    super.key,
    required this.name,
    required this.url,
    required this.size,
  });

  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final reference = url;
    final bytes = reference == null
        ? null
        : context.read<AppDependencies?>()?.mediaStorage.resolveLocalBytes(
            reference,
          );
    return AppAvatar(
      name: name,
      imageUrl: reference,
      image: bytes == null ? null : MemoryImage(Uint8List.fromList(bytes)),
      size: size,
    );
  }
}

/// Caja fotográfica común que carga imágenes HTTP/HTTPS y bytes locales subidos
/// al [MediaStorage], con un respaldo consistente basado en tokens del tema.
class CoachPhotoBox extends StatelessWidget {
  const CoachPhotoBox({
    super.key,
    this.url,
    this.fallbackLabel,
    this.borderRadius = AppRadii.control,
    this.fit = BoxFit.cover,
    this.mediaStorage,
    this.placeholderColor,
    this.onNetworkError,
  });

  final String? url;
  final String? fallbackLabel;
  final double borderRadius;
  final BoxFit fit;
  final MediaStorage? mediaStorage;
  final Color? placeholderColor;
  final VoidCallback? onNetworkError;

  MediaStorage? _resolveStorage(BuildContext context) {
    if (mediaStorage != null) return mediaStorage;
    try {
      return Provider.of<AppDependencies>(context, listen: false).mediaStorage;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final rawUrl = url ?? '';
    final uri = Uri.tryParse(rawUrl);
    final isNetwork =
        uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
    final localBytes = rawUrl.isNotEmpty
        ? _resolveStorage(context)?.resolveLocalBytes(rawUrl)
        : null;

    final placeholder = Container(
      color: placeholderColor ?? AppColors.navy,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.image, color: AppColors.white, size: 22),
            if (fallbackLabel != null && fallbackLabel!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                fallbackLabel!,
                style: AppTypography.label.copyWith(color: AppColors.white),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );

    Widget content;
    if (localBytes != null && localBytes.isNotEmpty) {
      content = Image.memory(
        Uint8List.fromList(localBytes),
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        semanticLabel: fallbackLabel,
        errorBuilder: (_, _, _) => placeholder,
      );
    } else if (isNetwork) {
      content = Image.network(
        rawUrl,
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        semanticLabel: fallbackLabel,
        errorBuilder: (_, _, _) {
          if (onNetworkError != null) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => onNetworkError!(),
            );
          }
          return placeholder;
        },
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return placeholder;
        },
      );
    } else {
      content = placeholder;
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: content,
    );
  }
}
