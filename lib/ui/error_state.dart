import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import '../core/theme/app_theme.dart';
import 'motion.dart';
import 'dark_button.dart';

/// Error recuperable con feedback accesible y acción «Reintentar».
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    this.title = 'Algo salió mal',
    this.message = 'Vuelve a intentarlo en un momento.',
    required this.onRetry,
    this.icon = LucideIcons.circleAlert,
    this.enabled = true,
    this.isLoading = false,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final IconData icon;
  final bool enabled;
  final bool isLoading;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.xl),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        EntranceIcon(
          child: Icon(
            icon,
            size: 44,
            color: enabled ? AppColors.navy : AppColors.blueGray,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Semantics(
          liveRegion: true,
          child: Text(
            title,
            style: AppTypography.section,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          message,
          style: AppTypography.secondary,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.lg),
        DarkButton(
          label: 'Reintentar',
          onPressed: onRetry,
          enabled: enabled,
          isLoading: isLoading,
        ),
      ],
    ),
  );
}
