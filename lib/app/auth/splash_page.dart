import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../ui/busy_indicator.dart';
import '../../ui/ui.dart';
import '../session_controller.dart';
import 'auth_design.dart';
import 'auth_messages.dart';

/// Presentación inicial mientras se restaura la sesión.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final failure = session.restoreFailure;
    if (failure != null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: ErrorState(
                message: authMessage(failure),
                onRetry: session.restore,
              ),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandMark(size: 72, inverted: true, animated: true),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Its Gymtastic',
                  textAlign: TextAlign.center,
                  style: AppTypography.title.copyWith(
                    color: AppColors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                const BusyIndicator(color: AppColors.lime),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
