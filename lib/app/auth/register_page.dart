import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/dependencies.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/auth/auth_repository.dart';
import '../../domain/services/analytics_service.dart';
import '../../features/legal/legal_content.dart';
import '../../features/legal/legal_page.dart';
import '../../ui/ui.dart';
import '../app_routes.dart';
import '../session_controller.dart';
import 'auth_design.dart';
import 'auth_messages.dart';

enum _RegistrationAction { register, verify, resend }

typedef _RegistrationDraft = ({
  UserRole role,
  String name,
  String email,
  String password,
});

/// Registro en tres pasos con selección de rol y verificación de correo.
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _resendSeconds = ValueNotifier(0);
  final _verificationEmails = <String>{};
  int _step = 1;
  UserRole? _role;
  bool _terms = false;
  bool _confirmed = false;
  String? _nameError;
  String? _emailError;
  String? _passwordError;
  String? _termsError;
  String? _codeError;
  String? _requestError;
  _RegistrationAction? _failedAction;
  _RegistrationAction? _pending;
  _RegistrationDraft? _submitted;
  DateTime? _resendAt;
  Timer? _timer;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _code.dispose();
    _timer?.cancel();
    _resendSeconds.dispose();
    super.dispose();
  }

  void _back() {
    if (_pending != null || _confirmed) return;
    if (_step > 1) {
      FocusScope.of(context).unfocus();
      setState(() => _step--);
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRoutes.welcome);
    }
  }

  void _startCooldown() {
    _timer?.cancel();
    _resendAt = DateTime.now().add(const Duration(seconds: 30));
    _resendSeconds.value = 30;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final wallClockSeconds =
          (_resendAt!.difference(DateTime.now()).inMilliseconds / 1000).ceil();
      final seconds = wallClockSeconds.clamp(0, 30 - timer.tick.clamp(0, 30));
      _resendSeconds.value = seconds;
      if (seconds <= 0) timer.cancel();
    });
  }

  Future<void> _register() async {
    if (_pending != null || _role == null) return;
    final draft = (
      role: _role!,
      name: _name.text.trim(),
      email: _email.text.trim().toLowerCase(),
      password: _password.text,
    );
    setState(() {
      _nameError = draft.name.length < 3 ? 'Escribe tu nombre completo' : null;
      _emailError = emailError(draft.email);
      _passwordError = draft.password.length < 8
          ? 'Usa al menos 8 caracteres'
          : null;
      _termsError = _terms
          ? null
          : 'Confirma tu edad y acepta los términos y la política de privacidad.';
      _requestError = null;
      _failedAction = null;
    });
    if ([
      _nameError,
      _emailError,
      _passwordError,
      _termsError,
    ].any((error) => error != null)) {
      return;
    }
    if (draft == _submitted) {
      setState(() => _step = 3);
      return;
    }
    FocusScope.of(context).unfocus();
    final auth = context.read<AuthRepository>();
    final session = context.read<SessionController>();
    final deps = context.read<AppDependencies>();
    session.beginRegistration();
    setState(() => _pending = _RegistrationAction.register);
    try {
      var user = await auth.currentUser;
      if (!_matchesDraft(user, draft)) {
        final submit = _verificationEmails.contains(draft.email)
            ? auth.updatePendingRegistration
            : auth.signUp;
        await submit(
          role: draft.role,
          name: draft.name,
          email: draft.email,
          password: draft.password,
        );
        user = null;
      }
      if (!mounted) return;
      _code.clear();
      _startCooldown();
      setState(() {
        _verificationEmails.add(draft.email);
        _submitted = draft;
        _codeError = null;
        _step = 3;
      });
      user ??= await auth.currentUser;
      if (mounted && _matchesDraft(user, draft)) {
        setState(() => _confirmed = true);
        await _saveAcceptance(user!, deps, session);
      }
    } catch (failure) {
      final error = authFailure(failure);
      if (!mounted) return;
      setState(() {
        if (_confirmed) {
          _requestError = _acceptanceError;
          _failedAction = _RegistrationAction.verify;
        } else if (_step == 3) {
          _requestError = authMessage(error);
          _failedAction = _RegistrationAction.verify;
        } else if (error.code == AuthFailureCode.correoEnUso) {
          _emailError = authMessage(error);
        } else {
          _requestError = authMessage(error);
          _failedAction = _RegistrationAction.register;
        }
      });
    } finally {
      if (!_confirmed) session.endRegistration();
      if (mounted) setState(() => _pending = null);
    }
  }

  static const _acceptanceError =
      'No pudimos guardar tu aceptación. Reintenta para continuar.';

  bool _matchesDraft(AppUser? user, _RegistrationDraft draft) =>
      user != null &&
      user.email.toLowerCase() == draft.email &&
      user.role == draft.role;

  Future<void> _saveAcceptance(
    AppUser user,
    AppDependencies deps,
    SessionController session,
  ) async {
    await deps.consentService.updateConsent(
      userId: user.id,
      policyVersion: legalPolicyVersion,
    );
    if (mounted) TextInput.finishAutofillContext();
    session.completeRegistration(user);
    unawaited(
      deps.analyticsService
          .track(
            name: AnalyticsEventName.signUp,
            userId: user.id,
            properties: {'role': user.role.name},
          )
          .catchError((Object _) {}),
    );
  }

  Future<void> _verification(_RegistrationAction action) async {
    if (_pending != null || _submitted == null) return;
    final isResend = action == _RegistrationAction.resend;
    if (isResend && (_confirmed || _resendSeconds.value > 0)) return;
    if (!isResend && !_confirmed && _code.text.length != 6) {
      setState(() => _codeError = 'Escribe los 6 dígitos');
      return;
    }
    FocusScope.of(context).unfocus();
    final auth = context.read<AuthRepository>();
    final deps = context.read<AppDependencies>();
    final session = context.read<SessionController>();
    final draft = _submitted!;
    if (!isResend) session.beginRegistration();
    setState(() {
      _pending = action;
      _codeError = null;
      _requestError = null;
      _failedAction = null;
    });
    try {
      if (isResend) {
        await auth.resendVerificationCode(email: draft.email);
        if (mounted) {
          _startCooldown();
          AppSnack.show(context, 'Código reenviado');
        }
      } else {
        var user = await auth.currentUser;
        if (!_confirmed && !_matchesDraft(user, draft)) {
          await auth.verifyEmailCode(email: draft.email, code: _code.text);
          _confirmed = true;
          user = await auth.currentUser;
        }
        if (!_matchesDraft(user, draft)) {
          throw const AuthFailure(AuthFailureCode.desconocido);
        }
        _confirmed = true;
        await _saveAcceptance(user!, deps, session);
      }
    } catch (failure) {
      final error = authFailure(failure);
      if (!mounted) return;
      setState(() {
        if (_confirmed) {
          _requestError = _acceptanceError;
          _failedAction = action;
        } else if (error.code == AuthFailureCode.codigoInvalido && !isResend) {
          _codeError = authMessage(error);
        } else {
          _requestError = authMessage(error);
          _failedAction = action;
        }
      });
    } finally {
      if (!isResend && !_confirmed) session.endRegistration();
      if (mounted) setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _pending == null && _step == 1,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop && _step > 1) _back();
    },
    child: AuthScaffold(
      title: 'Crear cuenta',
      onBack: _back,
      subtitle: 'Paso $_step de 3',
      topPadding: AppSpacing.md,
      child: AutofillGroup(
        onDisposeAction: AutofillContextAction.cancel,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StepProgress(step: _step, totalSteps: 3, showLabel: false),
            const SizedBox(height: AppSpacing.page),
            ...switch (_step) {
              1 => _roleFields(),
              2 => _accountFields(),
              _ => _verificationFields(),
            },
          ],
        ),
      ),
    ),
  );

  List<Widget> _roleFields() => [
    const Text('¿Cómo vas a usar la app?', style: AppTypography.title),
    const SizedBox(height: AppSpacing.lg),
    _roleCard(
      UserRole.student,
      'Soy estudiante, busco coach',
      'Desliza perfiles, compara planes y contacta.',
    ),
    const SizedBox(height: AppSpacing.md),
    _roleCard(
      UserRole.coach,
      'Soy coach, quiero conseguir estudiantes',
      'Arma tu perfil, publica planes y recibe favoritos.',
    ),
    const SizedBox(height: AppSpacing.xl),
    PrimaryButton(
      label: 'Continuar',
      onPressed: () => setState(() => _step = 2),
      enabled: _role != null,
    ),
  ];

  Widget _roleCard(UserRole role, String title, String description) {
    final selected = _role == role;
    return SizedBox(
      width: double.infinity,
      child: AppCard(
        selected: selected,
        padding: const EdgeInsets.all(AppSpacing.page),
        onTap: () => setState(() => _role = role),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: AppTypography.button.copyWith(fontSize: 17),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: AppSpacing.sm),
                  const CircleAvatar(
                    radius: 12,
                    backgroundColor: AppColors.lime,
                    foregroundColor: AppColors.navy,
                    child: Icon(LucideIcons.check, size: 16),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text(description, style: AppTypography.secondary),
          ],
        ),
      ),
    );
  }

  List<Widget> _accountFields() => [
    const Text('Tus datos', style: AppTypography.title),
    const SizedBox(height: AppSpacing.lg),
    AppTextField(
      label: 'Nombre completo',
      controller: _name,
      errorText: _nameError,
      enabled: _pending == null,
      autofillHints: const [AutofillHints.name],
      textInputAction: TextInputAction.next,
      onChanged: (value) {
        if (_nameError != null) {
          setState(
            () => _nameError = value.trim().length < 3
                ? 'Escribe tu nombre completo'
                : null,
          );
        }
      },
    ),
    const SizedBox(height: AppSpacing.lg),
    AppTextField(
      label: 'Correo',
      controller: _email,
      errorText: _emailError,
      enabled: _pending == null,
      autofillHints: const [AutofillHints.email],
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      onChanged: (value) {
        if (_emailError != null) {
          setState(() => _emailError = emailError(value));
        }
      },
    ),
    const SizedBox(height: AppSpacing.lg),
    AppTextField(
      label: 'Contraseña',
      controller: _password,
      errorText: _passwordError,
      hint: 'Mínimo 8 caracteres',
      isPassword: true,
      enabled: _pending == null,
      autofillHints: const [AutofillHints.newPassword],
      textInputAction: TextInputAction.done,
      onChanged: (value) {
        if (_passwordError != null && value.length >= 8) {
          setState(() => _passwordError = null);
        }
      },
    ),
    const SizedBox(height: 6),
    ValueListenableBuilder(
      valueListenable: _password,
      builder: (context, value, _) => _PasswordStrength(password: value.text),
    ),
    const SizedBox(height: AppSpacing.md),
    CheckboxListTile(
      value: _terms,
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      title: const Text(
        'Tengo 18 años o más y acepto los Términos y la Política de privacidad',
      ),
      checkboxScaleFactor: 1.1,
      side: const BorderSide(color: AppColors.blueGray),
      onChanged: _pending == null
          ? (value) => setState(() {
              _terms = value ?? false;
              if (_terms) _termsError = null;
            })
          : null,
    ),
    LegalLinks(enabled: _pending == null),
    if (_termsError case final error?)
      Text(
        error,
        style: AppTypography.secondary.copyWith(color: AppColors.errorText),
      ),
    if (_requestError case final error?)
      Semantics(liveRegion: true, child: AppCard(errorText: error)),
    const SizedBox(height: AppSpacing.lg),
    PrimaryButton(
      label: _failedAction == _RegistrationAction.register
          ? 'Reintentar'
          : 'Continuar',
      onPressed: _register,
      isLoading: _pending == _RegistrationAction.register,
    ),
  ];

  List<Widget> _verificationFields() => [
    Semantics(
      header: true,
      child: Text(
        _confirmed ? 'Finaliza el registro' : 'Verifica tu correo',
        style: AppTypography.title,
      ),
    ),
    const SizedBox(height: AppSpacing.lg),
    if (!_confirmed)
      Text.rich(
        TextSpan(
          text: 'Enviamos un código de 6 dígitos a ',
          children: [
            TextSpan(
              text: _submitted!.email,
              style: AppTypography.body.copyWith(fontWeight: FontWeight.w700),
            ),
            const TextSpan(text: '.'),
          ],
        ),
        style: AppTypography.body.copyWith(color: AppColors.blueGray),
      ),
    const SizedBox(height: AppSpacing.lg),
    if (!_confirmed)
      SegmentedCodeField(
        controller: _code,
        errorText: _codeError,
        enabled: _pending == null,
        onChanged: (_) {
          if (_codeError != null) setState(() => _codeError = null);
        },
        onSubmitted: (_) => _verification(_RegistrationAction.verify),
      ),
    if (!_confirmed && showMockAuthHints && _codeError == null) ...[
      const SizedBox(height: AppSpacing.md),
      const Text('Demo: usa el código 123456.', style: AppTypography.secondary),
    ],
    if (_requestError case final error?) ...[
      const SizedBox(height: AppSpacing.md),
      Semantics(liveRegion: true, child: AppCard(errorText: error)),
      if (_failedAction == _RegistrationAction.resend)
        AuthLink(
          label: 'Reintentar',
          onPressed: () => _verification(_RegistrationAction.resend),
        ),
    ],
    const SizedBox(height: AppSpacing.md),
    if (!_confirmed)
      ValueListenableBuilder(
        valueListenable: _resendSeconds,
        builder: (context, seconds, _) => AuthLink(
          label: seconds > 0
              ? 'Reenviar código en $seconds s'
              : 'Reenviar código',
          onPressed: seconds == 0 && _pending == null
              ? () => _verification(_RegistrationAction.resend)
              : null,
        ),
      ),
    const SizedBox(height: AppSpacing.md),
    PrimaryButton(
      label: _failedAction == _RegistrationAction.verify
          ? 'Reintentar'
          : 'Verificar',
      onPressed: () => _verification(_RegistrationAction.verify),
      enabled: _pending == null,
      isLoading: _pending == _RegistrationAction.verify,
    ),
  ];
}

class _PasswordStrength extends StatelessWidget {
  const _PasswordStrength({required this.password});
  final String password;

  @override
  Widget build(BuildContext context) {
    final strength = switch (password.length) {
      0 => 0,
      < 8 => 1,
      _ =>
        1 +
            [
              RegExp(r'[A-Z]').hasMatch(password),
              RegExp(r'\d').hasMatch(password),
              RegExp(r'[^A-Za-z0-9]').hasMatch(password),
            ].where((rule) => rule).length,
    };
    final color = switch (strength) {
      1 => AppColors.error,
      2 => AppColors.cyan,
      _ => AppColors.lime,
    };
    const labels = [
      'Escribe una contraseña',
      'Débil',
      'Aceptable',
      'Buena',
      'Muy buena',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var index = 0; index < 4; index++) ...[
              if (index > 0) const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: index < strength ? color : AppColors.lightGray,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Semantics(
          liveRegion: true,
          child: Text(labels[strength], style: AppTypography.secondary),
        ),
      ],
    );
  }
}
