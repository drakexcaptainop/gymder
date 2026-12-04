import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../features/legal/legal_page.dart';
import '../../ui/ui.dart';
import '../app_routes.dart';
import 'auth_design.dart';
import 'welcome_deck.dart';

/// Bienvenida con accesos al registro y al inicio de sesión.
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // El mazo absorbe el alto disponible; en pantallas bajas se
            // reduce hasta su mínimo y la página se desplaza.
            final deck = (constraints.maxHeight - 465).clamp(180.0, 420.0);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 32).clamp(
                    0,
                    double.infinity,
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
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
                        const SizedBox(height: AppSpacing.xl),
                        SizedBox(height: deck, child: const WelcomeDeck()),
                        const SizedBox(height: AppSpacing.xl),
                        Text(
                          'Encuentra al coach que va contigo',
                          textAlign: TextAlign.center,
                          style: AppTypography.title.copyWith(
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.6,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'Desliza, agrega coaches a Favoritos y compara sus planes.',
                          textAlign: TextAlign.center,
                          style: AppTypography.body.copyWith(
                            fontSize: 16,
                            height: 1.4,
                            color: AppColors.blueGray,
                          ),
                        ),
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
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Al crear una cuenta aceptas los Términos y la Política de privacidad.',
                          style: AppTypography.secondary.copyWith(fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                        const LegalLinks(),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
