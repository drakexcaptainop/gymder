import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import '../core/theme/app_theme.dart';
import 'skeleton_box.dart';

/// Avatar circular con iniciales o un icono si la imagen falta o falla.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    this.name,
    this.imageUrl,
    this.image,
    this.size = 44,
    this.isLoading = false,
    this.enabled = true,
  });

  final String? name;
  final String? imageUrl;
  final ImageProvider<Object>? image;
  final double size;
  final bool isLoading;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return SkeletonBox(
        width: size,
        height: size,
        radius: size / 2,
        enabled: enabled,
      );
    }
    final words = name
        ?.trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty);
    final initials =
        words
            ?.take(2)
            .map((word) => word.characters.first.toUpperCase())
            .join() ??
        '';
    final foreground = enabled ? AppColors.white : AppColors.blueGray;
    final placeholder = ColoredBox(
      color: enabled ? AppColors.photoPlaceholder : AppColors.lightGray,
      child: Center(
        child: initials.isEmpty
            ? Icon(LucideIcons.user, size: size * .5, color: foreground)
            : Padding(
                padding: const EdgeInsets.all(4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    initials,
                    style: AppTypography.button.copyWith(
                      fontSize: size * .34,
                      color: foreground,
                    ),
                  ),
                ),
              ),
      ),
    );
    final uri = Uri.tryParse(imageUrl ?? '');
    final online =
        uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
    final source = image ?? (online ? NetworkImage(imageUrl!) : null);
    return Semantics(
      label: name,
      image: true,
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: ClipOval(
            child: source == null
                ? placeholder
                : Image(
                    image: source,
                    fit: BoxFit.cover,
                    opacity: enabled ? null : const AlwaysStoppedAnimation(.45),
                    frameBuilder: (context, child, frame, sync) =>
                        sync || frame != null ? child : placeholder,
                    errorBuilder: (context, error, stackTrace) => placeholder,
                  ),
          ),
        ),
      ),
    );
  }
}
