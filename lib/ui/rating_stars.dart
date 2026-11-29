import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import '../core/theme/app_theme.dart';
import 'skeleton_box.dart';

/// Calificación de 0 a 5, con modo compacto y texto accesible.
class RatingStars extends StatelessWidget {
  const RatingStars({
    super.key,
    required this.rating,
    this.reviewCount,
    this.compact = false,
    this.onDark = false,
    this.isLoading = false,
    this.enabled = true,
  });

  final double? rating;
  final int? reviewCount;
  final bool compact;
  final bool onDark;
  final bool isLoading;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (isLoading) return SkeletonBox(width: 84, height: 16, enabled: enabled);
    final value = rating;
    final textColor = onDark && enabled ? AppColors.white : AppColors.blueGray;
    if (value == null || !value.isFinite) {
      return Text(
        'Sin calificación',
        style: AppTypography.secondary.copyWith(color: textColor),
      );
    }
    final score = value.clamp(0, 5);
    final display = score.toStringAsFixed(1).replaceFirst('.', ',');
    final activeColor = !enabled
        ? AppColors.blueGray
        : onDark
        ? AppColors.lime
        : AppColors.navy;
    return Semantics(
      label:
          'Calificación: $display de 5${reviewCount == null ? '' : ', $reviewCount reseñas'}',
      child: ExcludeSemantics(
        child: Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (var i = 0; i < (compact ? 1 : 5); i++)
              Icon(
                LucideIcons.star,
                size: 16,
                color: compact || score >= i + .5
                    ? activeColor
                    : textColor.withValues(alpha: .55),
              ),
            Text(
              '$display${reviewCount == null ? '' : ' ($reviewCount)'}',
              style: AppTypography.secondary.copyWith(color: textColor),
            ),
          ],
        ),
      ),
    );
  }
}
