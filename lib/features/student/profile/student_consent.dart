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
import '../student_support.dart';

const _policy = 'demo-1';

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
      )..load(),
      child: _ConsentView(child: child),
    );
  }
}

class StudentConsentPage extends StatelessWidget {
  const StudentConsentPage({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => _ConsentController(
      context.read<SessionController>().user!.id,
      context.read<AppDependencies>().consentService,
      context.read<AppPreferences>(),
    )..load(),
    child: const _ConsentView(),
  );
}

class _ConsentController extends ChangeNotifier {
  _ConsentController(this.userId, this.service, this.preferences);

  final String userId;
  final ConsentService service;
  final AppPreferences preferences;
  bool data = false;
  bool ads = false;
  bool reviewed = false;
  bool loading = true;
  bool saving = false;
  Object? error;
  Object? saveError;
  bool _disposed = false;

  String get _key => 'student_consent_${_policy}_$userId';

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      var stored = await service.getConsent(userId);
      if (stored.policyVersion != _policy) {
        final local = await preferences.getString(_key);
        if (local?.length == 2) {
          stored = await service.updateConsent(
            userId: userId,
            policyVersion: _policy,
            dataProcessingAccepted: local![0] == '1',
            personalizedAdsAccepted: local[1] == '1',
          );
        }
      }
      reviewed = stored.policyVersion == _policy;
      data = stored.dataProcessingAccepted;
      ads = stored.personalizedAdsAccepted;
    } catch (failure) {
      error = failure;
    } finally {
      loading = false;
      if (!_disposed) notifyListeners();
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
      await service.updateConsent(
        userId: userId,
        dataProcessingAccepted: data,
        personalizedAdsAccepted: ads,
        policyVersion: _policy,
      );
      await preferences.setString(_key, '${data ? 1 : 0}${ads ? 1 : 0}');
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
        child: editor.loading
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
                      if (!gate && saved && context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                ],
              ),
      ),
    );
  }
}
