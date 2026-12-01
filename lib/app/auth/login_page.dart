import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/auth/auth_repository.dart';
import '../../ui/ui.dart';
import '../app_routes.dart';
import '../session_controller.dart';
import 'auth_design.dart';
import 'auth_messages.dart';

enum _LoginMethod { email, google, apple }

/// Acceso por correo o por un proveedor social del puerto de autenticación.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _emailError;
  String? _passwordError;
  String? _error;
  _LoginMethod? _retry;
  _LoginMethod? _pending;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn(_LoginMethod method) async {
    if (_pending != null) return;
    if (method == _LoginMethod.email) {
      setState(() {
        _emailError = emailError(_email.text);
        _passwordError = _password.text.isEmpty
            ? 'La contraseña es obligatoria'
            : null;
        _error = null;
      });
      if (_emailError != null || _passwordError != null) return;
    }
    FocusScope.of(context).unfocus();
    final auth = context.read<AuthRepository>();
    final session = context.read<SessionController>();
    setState(() {
      _pending = method;
      _error = null;
      _retry = null;
    });
    try {
      await switch (method) {
        _LoginMethod.email => auth.signInWithEmail(
          email: _email.text,
          password: _password.text,
        ),
        _LoginMethod.google => auth.signInWithGoogle(),
        _LoginMethod.apple => auth.signInWithApple(),
      };
      if (method == _LoginMethod.email) {
        if (mounted) TextInput.finishAutofillContext();
        if (session.status == SessionStatus.sinSesion) {
          await session.refreshCurrentUser();
          if (session.status == SessionStatus.sinSesion) {
            throw const AuthFailure(AuthFailureCode.desconocido);
          }
        }
      }
    } catch (failure) {
      final error = authFailure(failure);
      if (mounted) {
        setState(() {
          _error = authMessage(error);
          _retry = switch (error.code) {
            AuthFailureCode.sinConexion ||
            AuthFailureCode.desconocido => method,
            _ => null,
          };
        });
      }
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'Iniciar sesión',
    child: AutofillGroup(
      onDisposeAction: AutofillContextAction.cancel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            label: 'Correo',
            hint: 'tu@correo.com',
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username, AutofillHints.email],
            enabled: _pending == null,
            errorText: _emailError,
            onChanged: (value) {
              if (_emailError != null) {
                setState(() => _emailError = emailError(value));
              }
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            label: 'Contraseña',
            hint: 'Tu contraseña',
            controller: _password,
            isPassword: true,
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _signIn(_LoginMethod.email),
            enabled: _pending == null,
            errorText: _passwordError,
            onChanged: (value) {
              if (_passwordError != null && value.isNotEmpty) {
                setState(() => _passwordError = null);
              }
            },
          ),
          if (_error case final error?) ...[
            const SizedBox(height: AppSpacing.lg),
            Semantics(liveRegion: true, child: AppCard(errorText: error)),
            if (_retry case final method?)
              AuthLink(label: 'Reintentar', onPressed: () => _signIn(method)),
          ],
          const SizedBox(height: AppSpacing.lg),
          AuthLink(
            label: '¿Olvidaste tu contraseña?',
            onPressed: _pending == null
                ? () => context.pushNamed(AppRoutes.passwordReset)
                : null,
          ),
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(
            label: _pending == _LoginMethod.email ? 'Entrando…' : 'Entrar',
            onPressed: () => _signIn(_LoginMethod.email),
            enabled: _pending == null,
            isLoading: _pending == _LoginMethod.email,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: Row(
              children: [
                Expanded(child: Divider()),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  child: Text('o', style: AppTypography.secondary),
                ),
                Expanded(child: Divider()),
              ],
            ),
          ),
          SecondaryButton(
            label: 'Continuar con Google',
            onPressed: () => _signIn(_LoginMethod.google),
            enabled: _pending == null,
            isLoading: _pending == _LoginMethod.google,
          ),
          const SizedBox(height: AppSpacing.lg),
          SecondaryButton(
            label: 'Continuar con Apple',
            onPressed: () => _signIn(_LoginMethod.apple),
            enabled: _pending == null,
            isLoading: _pending == _LoginMethod.apple,
          ),
          if (showMockAuthHints) ...[
            const SizedBox(height: AppSpacing.lg),
            Center(
              child: Text(
                'Demo: entra como coach usando un correo que empiece con «coach».',
                textAlign: TextAlign.center,
                style: AppTypography.secondary.copyWith(fontSize: 12),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
