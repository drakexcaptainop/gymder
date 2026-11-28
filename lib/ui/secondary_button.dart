import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'app_button.dart';

/// Acción secundaria con fondo blanco y borde gris claro.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.enabled = true,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final bool enabled;
  final bool expand;

  @override
  Widget build(BuildContext context) => AppButton(
    label: label,
    onPressed: onPressed,
    icon: icon,
    isLoading: isLoading,
    enabled: enabled,
    expand: expand,
    background: AppColors.white,
    foreground: AppColors.navy,
    hover: const Color(0xFFF5F7FA),
    border: AppColors.lightGray,
  );
}
