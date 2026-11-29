import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Fila accesible con interruptor (pista lima cuando está activo, navy/gris).
class CoachToggleRow extends StatelessWidget {
  const CoachToggleRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: AppTypography.body.copyWith(
                    fontWeight: FontWeight.w500,
                    color: enabled ? AppColors.navy : AppColors.blueGray,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: AppTypography.secondary),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Semantics(
            toggled: value,
            label: title,
            child: Switch(
              value: value,
              onChanged: enabled ? onChanged : null,
              activeThumbColor: AppColors.navy,
              activeTrackColor: AppColors.lime,
              inactiveThumbColor: AppColors.white,
              inactiveTrackColor: AppColors.lightGray,
              trackOutlineColor: const WidgetStatePropertyAll(
                Colors.transparent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
