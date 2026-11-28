import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../ui/ui.dart';
import '../app_routes.dart';

/// Marca cuadrada del prototipo con colores intercambiables para el splash.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 32, this.inverted = false});

  final double size;
  final bool inverted;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: inverted ? AppColors.lime : AppColors.navy,
      borderRadius: BorderRadius.circular(size * .28),
    ),
    child: Container(
      width: size * .4,
      height: size * .4,
      decoration: BoxDecoration(
        color: inverted ? AppColors.navy : AppColors.lime,
        borderRadius: BorderRadius.circular(size * .09),
      ),
    ),
  );
}

/// Cabecera y cuerpo desplazable compartidos por las páginas de autenticación.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.child,
    this.onBack,
    this.subtitle,
    this.topPadding = AppSpacing.page,
  });

  final String title;
  final Widget child;
  final VoidCallback? onBack;
  final String? subtitle;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final titleHeight = scaler.scale(20) * 1.2;
    final subtitleHeight = subtitle == null ? 0 : scaler.scale(13) * 1.2;
    final toolbarHeight = (titleHeight + subtitleHeight + 28).clamp(
      72.0,
      double.infinity,
    );
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: toolbarHeight,
        centerTitle: false,
        leadingWidth: 68,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title),
            if (subtitle case final text?)
              ExcludeSemantics(
                child: Text(text, style: AppTypography.secondary),
              ),
          ],
        ),
        leading: Padding(
          padding: const EdgeInsets.only(left: 16, right: 8),
          child: Center(
            child: SizedBox.square(
              dimension: AppSpacing.minTouch,
              child: IconButton(
                tooltip: 'Volver',
                icon: const Icon(LucideIcons.chevronLeft),
                onPressed:
                    onBack ??
                    () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.goNamed(AppRoutes.welcome);
                      }
                    },
                style: ButtonStyle(
                  side: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.focused)
                        ? const BorderSide(color: AppColors.cyan, width: 2)
                        : BorderSide.none,
                  ),
                ),
              ),
            ),
          ),
        ),
        shape: const Border(bottom: BorderSide(color: AppColors.lightGray)),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.page,
            topPadding,
            AppSpacing.page,
            AppSpacing.page,
          ),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [child],
        ),
      ),
    );
  }
}

/// Acción de texto para enlaces de autenticación.
class AuthLink extends StatelessWidget {
  const AuthLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.small = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool small;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(
        Size.square(AppSpacing.minTouch),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? AppColors.blueGray
            : AppColors.navy,
      ),
      textStyle: WidgetStatePropertyAll(
        small
            ? AppTypography.label.copyWith(decoration: TextDecoration.underline)
            : AppTypography.button,
      ),
      animationDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : null,
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? const BorderSide(color: AppColors.cyan, width: 2)
            : BorderSide.none,
      ),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );
}
