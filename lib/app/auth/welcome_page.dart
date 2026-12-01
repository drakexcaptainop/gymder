import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../features/legal/legal_page.dart';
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
                          'Desliza, agrega coaches a Favoritos y compara sus planes.',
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
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Al crear una cuenta aceptas los Términos y la Política de privacidad.',
                          style: AppTypography.secondary.copyWith(fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                        const LegalLinks(),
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
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/welcome_hero.jpg',
            fit: BoxFit.cover,
            semanticLabel: 'Atleta levantando una barra sobre la cabeza',
            errorBuilder: (_, _, _) => const ColoredBox(color: AppColors.navy),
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
  );
}
