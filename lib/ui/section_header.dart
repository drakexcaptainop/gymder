import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'secondary_button.dart';
import 'skeleton_box.dart';

/// Encabezado de sección con subtítulo y acción opcionales.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.enabled = true,
    this.isLoading = false,
  }) : assert(onAction == null || actionLabel != null);

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool enabled;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return SkeletonBox(width: 120, height: 24, radius: 4, enabled: enabled);
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: AppTypography.section),
            ),
            if (subtitle case final text?) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(text, style: AppTypography.secondary),
            ],
          ],
        ),
        if (actionLabel case final label?)
          SecondaryButton(
            label: label,
            onPressed: onAction,
            enabled: enabled,
            expand: false,
          ),
      ],
    );
  }
}
