import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/auth/auth_repository.dart';
import '../../ui/ui.dart';
import '../app_routes.dart';
import 'auth_design.dart';
import 'auth_messages.dart';

/// Solicitud de enlace para recuperar la contraseña.
class PasswordResetPage extends StatefulWidget {
  const PasswordResetPage({super.key});

  @override
  State<PasswordResetPage> createState() => _PasswordResetPageState();
}

class _PasswordResetPageState extends State<PasswordResetPage> {
  final _email = TextEditingController();
  bool _sent = false;
  bool _pending = false;
  bool _retry = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_pending) return;
    final error = emailError(_email.text);
    setState(() {
      _error = error;
      _retry = false;
    });
    if (error != null) return;
    FocusScope.of(context).unfocus();
    final auth = context.read<AuthRepository>();
    setState(() => _pending = true);
    try {
      await auth.sendPasswordReset(email: _email.text);
      if (mounted) setState(() => _sent = true);
    } catch (error) {
      final failure = authFailure(error);
      if (mounted) {
        setState(() {
          _error = authMessage(failure);
          _retry = true;
        });
      }
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'Recuperar contraseña',
    child: _sent
        ? Column(
            children: [
              const SizedBox(height: 40),
              const CircleAvatar(
                radius: 32,
                backgroundColor: AppColors.lime,
                foregroundColor: AppColors.navy,
                child: Icon(LucideIcons.check, size: 30),
              ),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'Te enviamos un enlace',
                style: AppTypography.section,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'Revisa tu correo para crear una nueva contraseña.',
                style: AppTypography.secondary,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                label: 'Volver a iniciar sesión',
                onPressed: () => context.goNamed(AppRoutes.login),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Escribe tu correo y te enviaremos un enlace para restablecerla.',
                style: AppTypography.secondary,
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Correo',
                hint: 'tu@correo.com',
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _send(),
                enabled: !_pending,
                errorText: _error,
                onChanged: (_) {
                  if (_error != null) {
                    setState(() {
                      _error = null;
                      _retry = false;
                    });
                  }
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                label: _retry ? 'Reintentar' : 'Enviar enlace',
                onPressed: _send,
                isLoading: _pending,
              ),
            ],
          ),
  );
}
