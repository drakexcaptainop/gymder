import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'busy_indicator.dart';

/// Etiqueta pill. Por defecto usa lima con texto navy.
class AppBadge extends StatelessWidget {
  const AppBadge({
    super.key,
    required this.label,
    this.background = AppColors.lime,
    this.foreground = AppColors.navy,
    this.isLoading = false,
    this.enabled = true,
    this.compact = false,
  });

  final String label;
  final Color background;
  final Color foreground;
  final bool isLoading;
  final bool enabled;
  final bool compact;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: enabled ? background : AppColors.lightGray,
      borderRadius: BorderRadius.circular(AppRadii.pill),
    ),
    child: Padding(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 4, vertical: 2)
          : const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: isLoading
          ? BusyIndicator(
              size: 12,
              color: enabled ? foreground : AppColors.navy,
            )
          : Text(
              label,
              style: AppTypography.label.copyWith(
                fontSize: compact ? 10 : null,
                color: enabled ? foreground : AppColors.blueGray,
              ),
            ),
    ),
  );
}

/// Badge porcentual para mostrar la compatibilidad de 0 a 100.
class CompatPill extends StatelessWidget {
  const CompatPill({
    super.key,
    required this.percentage,
    this.isLoading = false,
    this.enabled = true,
  });

  final int? percentage;
  final bool isLoading;
  final bool enabled;

  @override
  Widget build(BuildContext context) => AppBadge(
    label: percentage == null
        ? 'Sin compatibilidad'
        : '${percentage!.clamp(0, 100)}% compatible',
    isLoading: isLoading,
    enabled: enabled,
  );
}
