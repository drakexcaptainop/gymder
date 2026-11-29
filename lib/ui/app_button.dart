import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'busy_indicator.dart';
import 'motion.dart';

/// Implementación compartida por las tres variantes de botón.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    required this.background,
    required this.foreground,
    required this.hover,
    this.border = Colors.transparent,
    this.icon,
    this.isLoading = false,
    this.enabled = true,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color background;
  final Color foreground;
  final Color hover;
  final Color border;
  final IconData? icon;
  final bool isLoading;
  final bool enabled;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(
        Size(44, AppSpacing.controlHeight),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      ),
      textStyle: const WidgetStatePropertyAll(AppTypography.button),
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.control)),
        ),
      ),
      animationDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 100),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled) && !isLoading) {
          return Color.alphaBlend(
            background.withValues(alpha: .45),
            AppColors.white,
          );
        }
        if (states.contains(WidgetState.pressed) ||
            states.contains(WidgetState.hovered)) {
          return hover;
        }
        return background;
      }),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled) && !isLoading
            ? AppColors.blueGray
            : foreground,
      ),
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? const BorderSide(color: AppColors.cyan, width: 2)
            : BorderSide(color: border),
      ),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    );
    final interactive = enabled && !isLoading && onPressed != null;
    return PressScale(
      enabled: interactive,
      pressedScale: .97,
      child: SizedBox(
        width: expand ? double.infinity : null,
        child: TextButton(
          onPressed: enabled && !isLoading ? onPressed : null,
          style: style,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading)
                BusyIndicator(color: foreground)
              else if (icon != null)
                // El ícono rebota cuando la acción cambia de estado
                // (por ejemplo, «Guardar» → «Guardado»).
                PopOnChange(
                  trigger: label,
                  scale: 1.4,
                  child: Icon(icon, size: 18),
                ),
              if (isLoading || icon != null)
                const SizedBox(width: AppSpacing.sm),
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          ),
        ),
      ),
    );
  }
}
