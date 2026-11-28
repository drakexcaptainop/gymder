import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/auth/auth_repository.dart';
import '../../ui/ui.dart';
import 'auth_messages.dart';

/// Punto de entrada temporal al onboarding del rol autenticado.
class OnboardingPlaceholderPage extends StatefulWidget {
  const OnboardingPlaceholderPage({super.key, required this.role});

  final UserRole role;

  @override
  State<OnboardingPlaceholderPage> createState() =>
      _OnboardingPlaceholderPageState();
}

class _OnboardingPlaceholderPageState extends State<OnboardingPlaceholderPage> {
  bool _loading = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _loading = true);
    try {
      await action();
    } on AuthFailure catch (error) {
      if (mounted) AppSnack.show(context, authMessage(error), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // TODO(fase2): reemplazar con la incorporación del rol correspondiente.
    final auth = context.read<AuthRepository>();
    return Scaffold(
      appBar: AppBar(title: const Text('Configura tu perfil')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.page),
          children: [
            StepProgress(
              step: 1,
              totalSteps: widget.role == UserRole.student ? 4 : 5,
            ),
            const SizedBox(height: AppSpacing.xl),
            const Text('Completa tu perfil', style: AppTypography.title),
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'La configuración del perfil estará disponible en la siguiente fase.',
            ),
            const SizedBox(height: AppSpacing.xl),
            PrimaryButton(
              label: 'Continuar en modo demo',
              onPressed: () => _run(auth.markOnboardingCompleted),
              isLoading: _loading,
            ),
            const SizedBox(height: AppSpacing.md),
            SecondaryButton(
              label: 'Cerrar sesión',
              onPressed: () => _run(auth.signOut),
              enabled: !_loading,
            ),
          ],
        ),
      ),
    );
  }
}
