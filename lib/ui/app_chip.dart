import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'busy_indicator.dart';

/// Chip de selección con contorno, forma pill y estado activo navy.
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.icon,
    this.enabled = true,
    this.isLoading = false,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final IconData? icon;
  final bool enabled;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final Color foreground = selected ? AppColors.white : AppColors.navy;
    return Semantics(
      selected: selected,
      child: TextButton(
        onPressed: enabled && !isLoading && onSelected != null
            ? () => onSelected!(!selected)
            : null,
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(
            Size.square(AppSpacing.minTouch),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const WidgetStatePropertyAll(StadiumBorder()),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          animationDuration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 100),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled) && !isLoading) {
              return AppColors.lightGray;
            }
            return selected ? AppColors.navy : AppColors.white;
          }),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled) && !isLoading
                ? AppColors.blueGray
                : foreground,
          ),
          side: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? const BorderSide(color: AppColors.cyan, width: 2)
                : BorderSide(
                    color: selected && !states.contains(WidgetState.disabled)
                        ? AppColors.navy
                        : AppColors.lightGray,
                  ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              BusyIndicator(size: 14, color: foreground)
            else if (icon != null)
              Icon(icon, size: 16),
            if (isLoading || icon != null) const SizedBox(width: 6),
            Flexible(child: Text(label)),
          ],
        ),
      ),
    );
  }
}
