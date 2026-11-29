import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'skeleton_box.dart';

/// Superficie sin sombra. Acepta contenido, acciones y estados alternativos.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    this.child,
    this.empty,
    this.errorText,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.radius = AppRadii.card,
    this.enabled = true,
    this.isLoading = false,
    this.selected = false,
    this.backgroundColor = AppColors.white,
  });

  final Widget? child;
  final Widget? empty;
  final String? errorText;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool enabled;
  final bool isLoading;
  final bool selected;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    final content = isLoading
        ? SkeletonBox(height: AppSpacing.controlHeight, enabled: enabled)
        : errorText != null
        ? Text(
            errorText!,
            style: AppTypography.secondary.copyWith(color: AppColors.errorText),
          )
        : child ?? empty ?? const SizedBox.shrink();
    final normalBackground = selected
        ? AppColors.selectedSurface
        : backgroundColor;
    final background = enabled ? normalBackground : AppColors.lightGray;
    final shape = RoundedRectangleBorder(
      borderRadius: borderRadius,
      side: BorderSide(
        color: errorText != null && !isLoading
            ? AppColors.error
            : selected
            ? AppColors.navy
            : AppColors.lightGray,
        width: selected ? 2 : 1,
      ),
    );
    if (onTap == null) {
      return Material(
        color: background,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: content),
      );
    }
    return Semantics(
      selected: selected,
      child: TextButton(
        onPressed: enabled && !isLoading ? onTap : null,
        style: ButtonStyle(
          alignment: AlignmentDirectional.centerStart,
          minimumSize: const WidgetStatePropertyAll(
            Size.square(AppSpacing.minTouch),
          ),
          backgroundColor: WidgetStatePropertyAll(background),
          foregroundColor: const WidgetStatePropertyAll(AppColors.navy),
          padding: WidgetStatePropertyAll(padding),
          shape: WidgetStatePropertyAll(shape),
          animationDuration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 100),
          side: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? const BorderSide(color: AppColors.cyan, width: 2)
                : shape.side,
          ),
        ),
        child: content,
      ),
    );
  }
}
