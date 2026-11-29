import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'busy_indicator.dart';

/// Muestra un aviso flotante sobre la pantalla actual.
abstract final class AppSnack {
  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> show(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    bool enabled = true,
    bool isLoading = false,
    bool isError = false,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    return messenger.showSnackBar(
      SnackBar(
        content: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading) ...[
              const BusyIndicator(size: 14, color: AppColors.white),
              const SizedBox(width: AppSpacing.sm),
            ],
            Flexible(child: Text(message, textAlign: TextAlign.center)),
          ],
        ),
        backgroundColor: isError ? AppColors.errorText : AppColors.navy,
        action: enabled && !isLoading && actionLabel != null && onAction != null
            ? SnackBarAction(label: actionLabel, onPressed: onAction)
            : null,
      ),
      snackBarAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(),
    );
  }
}
