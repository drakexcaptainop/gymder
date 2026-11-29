import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../ui/ui.dart';

/// Caja fotográfica que carga imágenes HTTP/HTTPS y ofrece un respaldo
/// consistente para rutas locales/mock (`local://media/...`) o sin conexión.
class CoachPhotoBox extends StatelessWidget {
  const CoachPhotoBox({
    super.key,
    this.url,
    this.fallbackLabel,
    this.borderRadius = AppRadii.control,
    this.fit = BoxFit.cover,
  });

  final String? url;
  final String? fallbackLabel;
  final double borderRadius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(url ?? '');
    final isNetwork =
        uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;

    final placeholder = Container(
      color: const Color(0xFF33496A),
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

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: isNetwork
          ? Image.network(
              url!,
              fit: fit,
              width: double.infinity,
              height: double.infinity,
              errorBuilder: (_, _, _) => placeholder,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return placeholder;
              },
            )
          : placeholder,
    );
  }
}
