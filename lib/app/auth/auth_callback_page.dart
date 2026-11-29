import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../domain/auth/auth_repository.dart';
import '../../ui/busy_indicator.dart';
import '../../ui/ui.dart';
import '../app_routes.dart';
import '../session_controller.dart';
import 'auth_design.dart';
import 'auth_messages.dart';

class AuthCallbackPage extends StatefulWidget {
  const AuthCallbackPage({super.key, required this.uri});

  final Uri uri;

  @override
  State<AuthCallbackPage> createState() => _AuthCallbackPageState();
}

class _AuthCallbackPageState extends State<AuthCallbackPage> {
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_process());
    });
  }

  Future<void> _process() async {
    try {
      final callback = Uri.parse(AppRoutes.oauthCallbackUri).replace(
        query: widget.uri.hasQuery ? widget.uri.query : null,
        fragment: widget.uri.hasFragment ? widget.uri.fragment : null,
      );
      final result = await context.read<SessionController>().handleAuthCallback(
        callback,
      );
      if (mounted) {
        context.goNamed(switch (result) {
          AuthCallbackResult.signedIn => AppRoutes.splash,
          AuthCallbackResult.passwordRecovery => AppRoutes.newPassword,
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = authMessage(authFailure(error)));
    }
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'Verificar enlace',
    onBack: () => context.goNamed(AppRoutes.welcome),
    child: _error == null
        ? const Center(child: BusyIndicator())
        : ErrorState(
            title: 'No pudimos verificar el enlace',
            message: _error!,
            onRetry: () {
              setState(() => _error = null);
              unawaited(_process());
            },
          ),
  );
}

class NewPasswordPage extends StatefulWidget {
  const NewPasswordPage({super.key});

  @override
  State<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends State<NewPasswordPage> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final password = _password.text;
    if (password.length < 8) {
      setState(() => _error = 'Usa al menos 8 caracteres');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<SessionController>().completePasswordRecovery(
        password,
      );
    } catch (error) {
      if (mounted) setState(() => _error = authMessage(authFailure(error)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'Nueva contraseña',
    onBack: () async {
      if (_busy) return;
      setState(() => _busy = true);
      try {
        await context.read<AuthRepository>().signOut();
      } catch (error) {
        if (mounted) setState(() => _error = authMessage(authFailure(error)));
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    },
    child: Column(
      children: [
        AppTextField(
          label: 'Nueva contraseña',
          controller: _password,
          isPassword: true,
          errorText: _error,
          enabled: !_busy,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'Guardar contraseña',
          onPressed: _save,
          isLoading: _busy,
        ),
      ],
    ),
  );
}
