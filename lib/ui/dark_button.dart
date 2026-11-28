import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'app_button.dart';

/// Acción con fondo navy y texto blanco.
class DarkButton extends StatelessWidget {
  const DarkButton({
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
    background: AppColors.navy,
    foreground: AppColors.white,
    hover: const Color(0xFF13305A),
  );
}
