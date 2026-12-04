import '../../../domain/auth/app_user.dart';
import '../../../app/role_switch_button.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../app/app_routes.dart';
import '../../../app/session_controller.dart';
import '../../../core/dependencies.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/services/consent_service.dart';
import '../../../ui/ui.dart';
import '../../legal/legal_content.dart';
import '../student_support.dart';

const studentConsentPolicyVersion = '1.0';
// La fila existente conserva la versión aceptada y el estado de las preferencias.
const _registrationWithPreferences = '$legalPolicyVersion+preferencias';

String studentConsentKey(
  String userId, [
  String version = studentConsentPolicyVersion,
]) => 'student_consent_${version}_$userId';

class StudentConsentGate extends StatelessWidget {
  const StudentConsentGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    if (user == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      key: ValueKey(user.id),
      create: (context) => _ConsentController(
        user.id,
        context.read<AppDependencies>().consentService,
        context.read<AppPreferences>(),
        context.read<TrackingTransparencyService?>(),
      )..load(),
      child: _ConsentView(child: child),
    );
  }
}

class StudentConsentPage extends StatelessWidget {
  const StudentConsentPage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    if (user == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      key: ValueKey(user.id),
      create: (context) => _ConsentController(
        user.id,
        context.read<AppDependencies>().consentService,
        context.read<AppPreferences>(),
        context.read<TrackingTransparencyService?>(),
      )..load(),
      child: const _ConsentView(),
    );
  }
}

class _ConsentController extends ChangeNotifier {
  _ConsentController(
    this.userId,
    this.service,
    this.preferences,
    this.tracking,
  );

  final String userId;
  final ConsentService service;
  final AppPreferences preferences;
  final TrackingTransparencyService? tracking;
  TrackingAuthorizationStatus? trackingStatus;
  bool data = false;
  bool ads = false;
  bool reviewed = false;
  bool _registeredWithPolicy = false;
  bool loading = true;
  bool saving = false;
  Object? error;
  Object? saveError;
  bool _disposed = false;
  int _loadRevision = 0;

  String get _key => studentConsentKey(userId);

  Future<void> load() async {
    final revision = ++_loadRevision;
    loading = true;
    error = null;
    notifyListeners();
    try {
      var stored = await service.getConsent(userId);
      final registeredWithPolicy =
          stored.policyVersion == legalPolicyVersion ||
          stored.policyVersion == _registrationWithPreferences;
      if (stored.policyVersion != studentConsentPolicyVersion &&
          !registeredWithPolicy) {
        final local = await preferences.getString(_key);
        if (_disposed || revision != _loadRevision) return;
        if (local?.length == 2) {
          stored = await service.updateConsent(
            userId: userId,
            policyVersion: studentConsentPolicyVersion,
            dataProcessingAccepted: local![0] == '1',
            personalizedAdsAccepted: local[1] == '1',
          );
        }
      }
      if (_disposed || revision != _loadRevision) return;
      _registeredWithPolicy = registeredWithPolicy;
      reviewed =
          stored.policyVersion == studentConsentPolicyVersion ||
          stored.policyVersion == _registrationWithPreferences;
      data = stored.dataProcessingAccepted;
      ads = stored.personalizedAdsAccepted;
      trackingStatus = stored.trackingStatus;
    } catch (failure) {
      if (revision == _loadRevision) error = failure;
    } finally {
      if (!_disposed && revision == _loadRevision) {
        loading = false;
        notifyListeners();
      }
    }
  }

  void change({bool? data, bool? ads}) {
    this.data = data ?? this.data;
    this.ads = ads ?? this.ads;
    notifyListeners();
  }

  Future<bool> save() async {
    if (saving) return false;
    saving = true;
    saveError = null;
    notifyListeners();
    try {
      final status = ads
          ? await tracking?.authorizationStatus(requestIfUndetermined: true)
          : null;
      if (_disposed) return false;
      await service.updateConsent(
        userId: userId,
        dataProcessingAccepted: data,
        personalizedAdsAccepted: ads,
        trackingStatus: status,
        policyVersion: _registeredWithPolicy
            ? _registrationWithPreferences
            : studentConsentPolicyVersion,
      );
      await preferences.setString(_key, '${data ? 1 : 0}${ads ? 1 : 0}');
      trackingStatus = status ?? trackingStatus;
      reviewed = true;
      return true;
    } catch (failure) {
      saveError = failure;
      return false;
    } finally {
      saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _ConsentView extends StatelessWidget {
  const _ConsentView({this.child});
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<_ConsentController>();
    final gate = child != null;
    if (gate && editor.reviewed) return child!;
    return Scaffold(
      appBar: AppBar(
        title: Text(gate ? 'Tus datos y tu privacidad' : 'Consentimiento'),
      ),
      body: SafeArea(
        child: _withRoleSwitch(
          gate,
          editor.loading
              ? const StudentSkeleton()
              : editor.error != null
              ? StudentProblem(editor.error!, retry: editor.load)
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    const Text(
                      'Elige tus preferencias',
                      style: AppTypography.section,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Puedes cambiar tus decisiones en cualquier momento desde Perfil.',
                      style: AppTypography.secondary,
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Permitir uso adicional de mis datos'),
                      subtitle: const Text(
                        'Autoriza vincular métricas publicitarias a tu perfil.',
                      ),
                      value: editor.data,
                      onChanged: editor.saving
                          ? null
                          : (value) => editor.change(data: value),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Publicidad personalizada'),
                      subtitle: const Text(
                        'Si también autorizas el seguimiento en tu dispositivo, las campañas pueden adaptarse a tus intereses.',
                      ),
                      value: editor.ads,
                      onChanged: editor.saving
                          ? null
                          : (value) => editor.change(ads: value),
                    ),
                    if (!gate)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => context.pushNamed(AppRoutes.privacy),
                          child: const Text('Leer la política de privacidad'),
                        ),
                      ),
                    const SizedBox(height: 16),
                    if (editor.saveError case final error?)
                      Text(
                        isOffline(error)
                            ? 'Sin conexión'
                            : 'No se pudieron guardar tus preferencias.',
                        style: AppTypography.secondary.copyWith(
                          color: AppColors.errorText,
                        ),
                      ),
                    PrimaryButton(
                      label: editor.saveError != null
                          ? 'Reintentar'
                          : gate
                          ? 'Continuar'
                          : 'Guardar preferencias',
                      isLoading: editor.saving,
                      onPressed: () async {
                        final saved = await editor.save();
                        if (saved && context.mounted) {
                          context.read<StudentActivity?>()?.changed(
                            catalog: true,
                          );
                          if (editor.ads &&
                              editor.trackingStatus !=
                                  TrackingAuthorizationStatus.authorized &&
                              editor.trackingStatus != null) {
                            AppSnack.show(
                              context,
                              'Verás publicidad sin personalizar.',
                            );
                          }
                          if (!gate) Navigator.of(context).pop();
                        }
                      },
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  /// Antes de entrar como estudiante todavía se puede volver a coach.
  Widget _withRoleSwitch(bool gate, Widget content) => !gate
      ? content
      : Column(
          children: [
            const RoleSwitchButton(target: UserRole.coach),
            Expanded(child: content),
          ],
        );
}
