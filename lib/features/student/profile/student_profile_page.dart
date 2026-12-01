import '../../../app/role_switch_button.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../app/app_routes.dart';
import '../../../app/auth/auth_messages.dart';
import '../../../app/session_controller.dart';
import '../../../core/dependencies.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/auth/auth_repository.dart';
import '../../../domain/models/student_profile.dart';
import '../../../domain/services/analytics_service.dart';
import '../../../domain/services/push_notification_service.dart';
import '../../../ui/busy_indicator.dart';
import '../../../ui/ui.dart';
import '../student_actions.dart';
import '../student_resource.dart';
import '../student_support.dart';
import 'student_profile_form.dart';
import 'student_consent.dart';

class StudentProfilePage extends StatelessWidget {
  const StudentProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    if (user == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      key: ValueKey(user.id),
      create: (context) => StudentSettingsController(
        user.id,
        context.read<AppDependencies>(),
        context.read<AppPreferences>(),
        context.read<AuthRepository>(),
        pushTokens: context.read<DevicePushTokenSource?>(),
      )..load(),
      child: _ProfileView(user: user),
    );
  }
}

class StudentSettingsController extends ChangeNotifier {
  StudentSettingsController(
    this.userId,
    this.dependencies,
    this.preferences,
    this.auth, {
    this.pushTokens,
  });

  final String userId;
  final AppDependencies dependencies;
  final AppPreferences preferences;
  final AuthRepository auth;
  final DevicePushTokenSource? pushTokens;
  StudentProfile? profile;
  bool notifications = true;
  String privacy = 'matches';
  bool loading = true;
  bool busy = false;
  Object? error;
  Object? actionError;
  Future<void> Function()? retry;
  bool _disposed = false;
  int _loadRevision = 0;

  String get _notificationsKey => '${PrefKeys.notificationsEnabled}_$userId';
  String get _privacyKey => '${PrefKeys.messagePrivacy}_$userId';

  Future<void> load() async {
    if (_disposed || busy) return;
    final revision = ++_loadRevision;
    loading = true;
    error = null;
    _notify();
    try {
      final loaded = await (
        dependencies.getStudentProfile(userId),
        preferences.getBool(_notificationsKey, defaultValue: true),
        preferences.getString(_privacyKey),
      ).wait;
      if (_disposed || revision != _loadRevision) return;
      profile = loaded.$1;
      notifications = loaded.$2;
      privacy = loaded.$3 ?? 'matches';
    } catch (failure) {
      if (revision == _loadRevision) error = failure;
    } finally {
      if (revision == _loadRevision) {
        loading = false;
        _notify();
      }
    }
  }

  Future<void> setNotifications(bool enabled) => _run(() async {
    final service = dependencies.pushNotificationService;
    if (enabled) {
      final current = await pushTokens?.currentToken();
      if (current != null) {
        await service.registerToken(
          userId: userId,
          token: current.token,
          platform: current.platform,
        );
      }
    } else {
      await _revokePush();
    }
    await preferences.setBool(_notificationsKey, enabled);
    notifications = enabled;
  }, () => setNotifications(enabled));

  Future<void> setPrivacy(String value) => _run(() async {
    await preferences.setString(_privacyKey, value);
    privacy = value;
  }, () => setPrivacy(value));

  Future<void> _revokePush() async {
    final service = dependencies.pushNotificationService;
    final token = await service.getRegisteredToken(userId);
    if (token != null) {
      await service.unregisterToken(userId: userId, token: token);
    }
  }

  Future<void> signOut() => _run(() async {
    await _revokePush();
    await auth.signOut();
  }, signOut);

  Future<void> deleteAccount() => _run(() async {
    final requests = await dependencies.getMyContactRequests(userId);
    await _revokePush();
    await auth.deleteAccount();
    await Future.wait([
      dependencies.consentService.clearConsent(userId),
      for (final key in [
        _notificationsKey,
        _privacyKey,
        studentConsentKey(userId),
        studentConsentKey(userId, 'demo-1'),
        for (final request in requests) pendingPlanDraftKey(request.id),
      ])
        preferences.remove(key),
    ]);
    unawaited(
      trackStudentEvent(
        () => dependencies.analyticsService.track(
          name: AnalyticsEventName.accountDeleted,
        ),
      ),
    );
  }, deleteAccount);

  Future<void> _run(
    Future<void> Function() operation,
    Future<void> Function() onRetry,
  ) async {
    if (busy || loading || _disposed) return;
    busy = true;
    actionError = null;
    retry = null;
    _notify();
    try {
      await operation();
    } catch (failure) {
      actionError = failure;
      retry = onRetry;
    } finally {
      busy = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _BlockedUsersSheet extends StatelessWidget {
  const _BlockedUsersSheet({
    required this.userId,
    required this.dependencies,
    required this.onChanged,
  });

  final String userId;
  final AppDependencies dependencies;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => StudentResource<Map<String, String>>(() async {
      final ids = await dependencies.getBlockedUsers(userId);
      if (ids.isEmpty) return null;
      final coaches = await dependencies.getDiscoveryCoaches();
      final names = {
        for (final coach in coaches) ...{
          coach.id: coach.name,
          coach.profileId: coach.name,
        },
      };
      return {for (final id in ids) id: names[id] ?? 'Usuario bloqueado'};
    })..load(),
    child: Consumer<StudentResource<Map<String, String>>>(
      builder: (context, resource, _) {
        Future<void> unblock(String id) async {
          final result = await resource.act(() async {
            await dependencies.unblockUser(
              blockerId: userId,
              blockedUserId: id,
            );
            onChanged();
            return true;
          }, retry: () => unblock(id));
          if (result == true && context.mounted) await resource.load();
        }

        return SizedBox(
          height: MediaQuery.sizeOf(context).height * .45,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: const Text(
                    'Usuarios bloqueados',
                    style: AppTypography.section,
                  ),
                ),
                if (resource.actionError case final error?)
                  StudentActionError(error, retry: resource.retryAction),
                Expanded(
                  child: StudentResourceBody(
                    resource: resource,
                    emptyTitle: 'No tienes usuarios bloqueados',
                    builder: (users) => ListView(
                      children: [
                        for (final user in users.entries)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(user.value),
                            trailing: TextButton(
                              onPressed: resource.busy
                                  ? null
                                  : () => unblock(user.key),
                              child: const Text('Desbloquear'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _ProfileView extends StatelessWidget {
  const _ProfileView({required this.user});
  final AppUser user;

  Future<void> _edit(
    BuildContext context,
    StudentSettingsController controller,
  ) async {
    final changed = await context.pushNamed<bool>(AppRoutes.studentProfileEdit);
    if (changed == true && context.mounted) await controller.load();
  }

  Future<void> _delete(
    BuildContext context,
    StudentSettingsController controller,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar cuenta'),
        content: const Text(
          'Se eliminará tu cuenta. Esta acción es permanente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.errorText),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Eliminar cuenta'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) await controller.deleteAccount();
  }

  Future<void> _privacy(
    BuildContext context,
    StudentSettingsController controller,
  ) async {
    final selection = await showAppBottomSheet<String>(
      context,
      builder: (sheet) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Privacidad', style: AppTypography.section),
          const SizedBox(height: 10),
          const Text('Quién puede escribirme'),
          RadioGroup<String>(
            groupValue: controller.privacy,
            onChanged: (value) => Navigator.of(sheet).pop(value),
            child: const Column(
              children: [
                RadioListTile(value: 'matches', title: Text('Mis matches')),
                RadioListTile(
                  value: 'coaches',
                  title: Text('Coaches contactados'),
                ),
              ],
            ),
          ),
          SecondaryButton(
            label: 'Usuarios bloqueados',
            onPressed: () {
              Navigator.of(sheet).pop();
              showAppBottomSheet<void>(
                context,
                builder: (_) => _BlockedUsersSheet(
                  userId: controller.userId,
                  dependencies: controller.dependencies,
                  onChanged: () {
                    if (context.mounted) {
                      context.read<StudentActivity>().changed(catalog: true);
                    }
                  },
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          SecondaryButton(
            label: 'Consentimiento de datos y publicidad',
            onPressed: () {
              Navigator.of(sheet).pop();
              context.pushNamed(AppRoutes.studentConsent);
            },
          ),
        ],
      ),
    );
    if (selection != null && context.mounted) {
      await controller.setPrivacy(selection);
    }
  }

  void _info(BuildContext context, String title, String body) {
    showDialog<void>(
      context: context,
      animationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<StudentSettingsController>();
    final profile = controller.profile;
    final name = profile?.name ?? user.name;
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil')),
      body: SafeArea(
        top: false,
        child: controller.loading
            ? const StudentSkeleton()
            : controller.error != null
            ? StudentProblem(controller.error!, retry: controller.load)
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  Row(
                    children: [
                      StudentAvatar(
                        name: name,
                        url: profile?.photoUrl ?? user.photoUrl,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, style: AppTypography.section),
                            Text(
                              [
                                ?(profile?.city ?? user.city),
                                if (profile != null)
                                  'Nivel ${levelLabel(profile.level).toLowerCase()}',
                              ].join(' · '),
                              style: AppTypography.secondary,
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: controller.busy
                            ? null
                            : () => _edit(context, controller),
                        child: const Text('Editar'),
                      ),
                    ],
                  ),
                  const RoleSwitchButton(target: UserRole.coach),
                  const SizedBox(height: 16),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: const Text(
                            'Objetivos',
                            style: AppTypography.section,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (profile == null || profile.goals.isEmpty)
                          const Text(
                            'Aún no indicaste tus objetivos.',
                            style: AppTypography.secondary,
                          )
                        else
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final goal in profile.goals)
                                AppBadge(
                                  label: goal,
                                  background: AppColors.lightGray,
                                ),
                            ],
                          ),
                        if (profile != null) ...[
                          const SizedBox(height: 12),
                          _PreferenceLine(
                            'Modalidad',
                            modalityLabel(profile.modality),
                          ),
                          _PreferenceLine('Radio', '${profile.radiusKm} km'),
                          _PreferenceLine(
                            'Presupuesto',
                            '${priceLabel(profile.budgetMin, profile.currencyCode)} a ${priceLabel(profile.budgetMax, profile.currencyCode)} / mes',
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Semantics(
                    header: true,
                    child: const Text('Ajustes', style: AppTypography.section),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Notificaciones'),
                    value: controller.notifications,
                    onChanged: controller.busy
                        ? null
                        : controller.setNotifications,
                  ),
                  _item(
                    'Privacidad',
                    subtitle: 'Quién puede escribirme',
                    onTap: controller.busy
                        ? null
                        : () => _privacy(context, controller),
                  ),
                  _item(
                    'Idioma',
                    subtitle: 'Español',
                    onTap: controller.busy
                        ? null
                        : () => _info(
                            context,
                            'Idioma',
                            'Español es el idioma disponible en esta versión.',
                          ),
                  ),
                  _item(
                    'Cuenta',
                    subtitle: 'Correo y contraseña',
                    onTap: controller.busy
                        ? null
                        : () => showAppBottomSheet<void>(
                            context,
                            builder: (_) => _CredentialSheet(
                              auth: controller.auth,
                              email: user.email,
                              hasPassword: user.hasPassword,
                            ),
                          ),
                  ),
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    enabled: false,
                    title: Text('Quitar anuncios'),
                    trailing: AppBadge(
                      label: 'Próximamente',
                      background: AppColors.lightGray,
                    ),
                  ),
                  _item(
                    'Ayuda',
                    onTap: controller.busy
                        ? null
                        : () => _info(
                            context,
                            'Ayuda',
                            'Para informar de un problema abre el menú del perfil del coach o el botón de reporte de un anuncio.',
                          ),
                  ),
                  _item(
                    'Términos y condiciones',
                    onTap: controller.busy
                        ? null
                        : () => context.pushNamed(AppRoutes.terms),
                  ),
                  _item(
                    'Política de privacidad',
                    onTap: controller.busy
                        ? null
                        : () => context.pushNamed(AppRoutes.privacy),
                  ),
                  _item(
                    'Cerrar sesión',
                    onTap: controller.busy ? null : controller.signOut,
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    enabled: !controller.busy,
                    textColor: AppColors.errorText,
                    title: const Text('Eliminar cuenta'),
                    onTap: controller.busy
                        ? null
                        : () => _delete(context, controller),
                  ),
                  if (controller.busy) const Center(child: BusyIndicator()),
                  if (controller.actionError case final error?) ...[
                    Text(
                      isOffline(error)
                          ? 'Sin conexión'
                          : 'No se pudo completar la acción.',
                      style: AppTypography.secondary.copyWith(
                        color: AppColors.errorText,
                      ),
                    ),
                    TextButton(
                      onPressed: controller.retry,
                      child: const Text('Reintentar'),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _item(String label, {String? subtitle, VoidCallback? onTap}) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        subtitle: subtitle == null ? null : Text(subtitle),
        trailing: const Icon(LucideIcons.chevronRight, size: 18),
        enabled: onTap != null,
        onTap: onTap,
      );
}

class _PreferenceLine extends StatelessWidget {
  const _PreferenceLine(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: AppTypography.secondary)),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: AppTypography.label,
          ),
        ),
      ],
    ),
  );
}

class _CredentialSheet extends StatefulWidget {
  const _CredentialSheet({
    required this.auth,
    required this.email,
    required this.hasPassword,
  });
  final AuthRepository auth;
  final String email;
  final bool hasPassword;

  @override
  State<_CredentialSheet> createState() => _CredentialSheetState();
}

class _CredentialSheetState extends State<_CredentialSheet> {
  final _value = TextEditingController();
  final _password = TextEditingController();
  bool _email = true;
  bool _saving = false;
  String? _error;
  String? _valueError;

  @override
  void dispose() {
    _value.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _error = null;
      _valueError = _email
          ? emailError(_value.text)
          : _value.text.length < 8
          ? 'Usa al menos 8 caracteres'
          : null;
      if (widget.hasPassword && _password.text.isEmpty) {
        _error = 'Escribe tu contraseña actual.';
      }
    });
    if (_error != null || _valueError != null) return;
    setState(() => _saving = true);
    try {
      final currentPassword = widget.hasPassword ? _password.text : null;
      if (_email) {
        await widget.auth.changeEmail(
          email: _value.text,
          currentPassword: currentPassword,
        );
      } else {
        await widget.auth.changePassword(
          password: _value.text,
          currentPassword: currentPassword,
        );
      }
      if (!mounted) return;
      AppSnack.show(
        context,
        _email ? 'Cambio de correo solicitado' : 'Contraseña actualizada',
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is AuthFailure
              ? authMessage(error)
              : 'No se pudo guardar el cambio.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.all(20),
    children: [
      const Text('Cuenta', style: AppTypography.section),
      Text(widget.email, style: AppTypography.secondary),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final email in [true, false])
            AppChip(
              label: email ? 'Cambiar correo' : 'Cambiar contraseña',
              selected: email == _email,
              enabled: !_saving,
              onSelected: (_) => setState(() {
                _email = email;
                _value.clear();
                _error = null;
                _valueError = null;
              }),
            ),
        ],
      ),
      const SizedBox(height: 12),
      AppTextField(
        label: _email ? 'Nuevo correo' : 'Nueva contraseña',
        controller: _value,
        isPassword: !_email,
        errorText: _valueError,
        enabled: !_saving,
        keyboardType: _email ? TextInputType.emailAddress : null,
      ),
      if (widget.hasPassword) ...[
        const SizedBox(height: 12),
        AppTextField(
          label: 'Contraseña actual',
          controller: _password,
          isPassword: true,
          enabled: !_saving,
        ),
      ],
      if (_error case final error?)
        Text(
          error,
          style: AppTypography.secondary.copyWith(color: AppColors.errorText),
        ),
      const SizedBox(height: 16),
      PrimaryButton(
        label: _error == null ? 'Guardar cambios' : 'Reintentar',
        onPressed: _save,
        isLoading: _saving,
      ),
    ],
  );
}
