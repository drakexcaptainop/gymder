import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import '../core/theme/app_theme.dart';
import 'busy_indicator.dart';
import 'motion.dart';
import 'primary_button.dart';

/// Mensaje de ausencia de datos con una acción opcional.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.icon = LucideIcons.inbox,
    this.actionLabel,
    this.onAction,
    this.enabled = true,
    this.isLoading = false,
  }) : assert(onAction == null || actionLabel != null);

  final String title;
  final String? message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool enabled;
  final bool isLoading;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.xl),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isLoading && actionLabel == null)
          const BusyIndicator()
        else
          EntranceIcon(
            child: Icon(
              icon,
              size: 44,
              color: enabled ? AppColors.navy : AppColors.blueGray,
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        Text(title, style: AppTypography.section, textAlign: TextAlign.center),
        if (message case final text?) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            text,
            style: AppTypography.secondary,
            textAlign: TextAlign.center,
          ),
        ],
        if (actionLabel case final label?) ...[
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(
            label: label,
            onPressed: onAction,
            enabled: enabled,
            isLoading: isLoading,
          ),
        ],
      ],
    ),
  );
}
