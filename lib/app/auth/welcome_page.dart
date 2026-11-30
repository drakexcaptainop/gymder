import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../ui/ui.dart';
import '../app_routes.dart';
import 'auth_design.dart';

/// Bienvenida con accesos al registro y al inicio de sesión.
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            const padding = EdgeInsets.fromLTRB(24, 28, 24, 24);
            return SingleChildScrollView(
              padding: padding,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - padding.vertical).clamp(
                    0,
                    double.infinity,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const BrandMark(),
                            const SizedBox(width: AppSpacing.sm),
                            Flexible(
                              child: Text(
                                'Its Gymtastic',
                                style: AppTypography.title.copyWith(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -.36,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 28),
                        const _WelcomeCover(),
                        const SizedBox(height: 28),
                        Text(
                          'Encuentra al coach que va contigo',
                          style: AppTypography.title.copyWith(
                            fontSize: 30,
                            letterSpacing: -.6,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'Desliza, compara planes y escribe solo a quien te interesa.',
                          style: AppTypography.body.copyWith(
                            fontSize: 16,
                            color: AppColors.blueGray,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      children: [
                        const SizedBox(height: AppSpacing.xl),
                        PrimaryButton(
                          label: 'Crear cuenta',
                          onPressed: () =>
                              context.pushNamed(AppRoutes.register),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        SecondaryButton(
                          label: 'Iniciar sesión',
                          onPressed: () => context.pushNamed(AppRoutes.login),
                        ),
                        TextButton(
                          onPressed: () =>
                              context.pushNamed(AppRoutes.publicCoaches),
                          child: const Text('Explorar coaches sin cuenta'),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Center(
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Al continuar aceptas los',
                                style: AppTypography.secondary.copyWith(
                                  fontSize: 12,
                                ),
                              ),
                              AuthLink(
                                label: 'Términos',
                                onPressed: () =>
                                    context.pushNamed(AppRoutes.terms),
                                small: true,
                              ),
                              Text(
                                'y la',
                                style: AppTypography.secondary.copyWith(
                                  fontSize: 12,
                                ),
                              ),
                              AuthLink(
                                label: 'Privacidad',
                                onPressed: () =>
                                    context.pushNamed(AppRoutes.privacy),
                                small: true,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _WelcomeCover extends StatelessWidget {
  const _WelcomeCover();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 380,
    width: double.infinity,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.swipe),
      child: CustomPaint(
        painter: const _CoverStripes(),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: ExcludeSemantics(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'IG',
                    style: AppTypography.title.copyWith(
                      fontSize: 96,
                      fontWeight: FontWeight.w700,
                      color: AppColors.white.withValues(alpha: .08),
                    ),
                  ),
                ),
              ),
            ),
            const Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: CompatPill(percentage: 92),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CoverStripes extends CustomPainter {
  const _CoverStripes();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = AppColors.photoPlaceholder,
    );
    final stripes = Paint()
      ..color = AppColors.white.withValues(alpha: .05)
      ..strokeWidth = 14;
    for (double x = 0; x < size.width + size.height; x += 39.6) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x - size.height, size.height),
        stripes,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CoverStripes oldDelegate) => false;
}
