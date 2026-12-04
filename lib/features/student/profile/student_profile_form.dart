import '../../../app/role_switch_button.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../app/session_controller.dart';
import '../../../core/dependencies.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/auth/auth_repository.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/student_profile.dart';
import '../../../domain/services/analytics_service.dart';
import '../../../domain/services/media_storage.dart';
import '../../../ui/ui.dart';
import '../../messages/utils/media_picker_helper.dart';
import '../student_support.dart';

class StudentProfileForm extends StatelessWidget {
  const StudentProfileForm({
    super.key,
    this.onboarding = false,
    this.pickImage,
  });
  final bool onboarding;
  final PickImageCallback? pickImage;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    if (user == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      key: ValueKey((user.id, onboarding)),
      create: (context) => StudentProfileEditor(
        user: user,
        dependencies: context.read<AppDependencies>(),
        auth: context.read<AuthRepository>(),
        activity: context.read<StudentActivity>(),
        pickImage: pickImage,
        confirmOnboarding: () async {
          final session = context.read<SessionController>();
          if (session.status == SessionStatus.enOnboarding) {
            await session.refreshCurrentUser();
          }
          if (session.status != SessionStatus.autenticado) {
            throw const AuthFailure(AuthFailureCode.desconocido);
          }
        },
      )..load(),
      child: _EditorView(onboarding: onboarding),
    );
  }
}

class StudentProfileEditor extends ChangeNotifier {
  StudentProfileEditor({
    required this.user,
    required this.dependencies,
    required this.auth,
    required this.activity,
    this.pickImage,
    this.confirmOnboarding,
  });

  final AppUser user;
  final AppDependencies dependencies;
  final AuthRepository auth;
  final StudentActivity activity;
  final PickImageCallback? pickImage;
  final Future<void> Function()? confirmOnboarding;
  final name = TextEditingController();
  final city = TextEditingController();
  final cityFocus = FocusNode();
  final age = TextEditingController();
  StudentProfile? current;
  Object? error;
  Object? saveError;
  Set<String> goals = {};
  StudentLevel level = StudentLevel.beginner;
  CoachModality modality = CoachModality.hybrid;
  double radius = 10;
  RangeValues budget = const RangeValues(0, 300);
  List<String> cities = const [];
  String? gender;
  String? validation;
  int step = 1;
  bool loading = true;
  bool saving = false;
  bool pickingPhoto = false;
  Uint8List? photo;
  String? photoName;
  String? photoPickerError;
  bool photoUploadFailed = false;
  MediaUploadResult? _uploadedPhoto;
  bool _disposed = false;
  static const maxBudget = 2000.0;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final stored = await dependencies.getStudentProfile(user.id);
      if (_disposed) return;
      final profile =
          stored ??
          StudentProfile(
            userId: user.id,
            name: user.name,
            city: user.city,
            photoUrl: user.photoUrl,
            adFree: user.adFree,
          );
      current = profile;
      name.text = profile.name ?? user.name;
      city.text = profile.city ?? '';
      age.text = profile.age?.toString() ?? '';
      goals = profile.goals.toSet();
      gender = profile.gender;
      level = profile.level;
      modality = profile.modality;
      radius = profile.radiusKm.toDouble().clamp(1, 100);
      budget = RangeValues(
        profile.budgetMin.clamp(0, budgetLimit),
        profile.budgetMax.clamp(0, budgetLimit),
      );
      unawaited(_loadCities());
    } catch (failure) {
      error = failure;
    } finally {
      loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  double get budgetLimit {
    final existing = current?.budgetMax ?? 0;
    return existing > maxBudget ? existing : maxBudget;
  }

  Future<void> _loadCities() async {
    try {
      final coaches = await dependencies.getDiscoveryCoaches();
      if (_disposed) return;
      cities =
          coaches
              .map((coach) => coach.city)
              .whereType<String>()
              .where((city) => city.trim().isNotEmpty)
              .toSet()
              .toList()
            ..sort();
      notifyListeners();
    } catch (_) {
      // La ciudad también se puede ingresar manualmente.
    }
  }

  void edit(VoidCallback action) {
    action();
    validation = null;
    saveError = null;
    notifyListeners();
  }

  void back() {
    if (!saving && step > 1) edit(() => step--);
  }

  Future<bool> next({required bool onboarding, bool skip = false}) async {
    if (saving || pickingPhoto) return false;
    if (goals.isEmpty) return _invalid('Selecciona al menos un objetivo.');
    if (onboarding && step < 3) {
      edit(() => step++);
      return false;
    }
    if (modality != CoachModality.online && city.text.trim().isEmpty) {
      return _invalid('Escribe tu ciudad.');
    }
    if (onboarding && step == 3) {
      edit(() => step++);
      return false;
    }
    final displayName = name.text.trim();
    if (displayName.isEmpty) return _invalid('Escribe tu nombre.');
    final enteredAge = int.tryParse(age.text.trim());
    if (!skip &&
        age.text.trim().isNotEmpty &&
        (enteredAge == null || enteredAge < 18 || enteredAge > 120)) {
      return _invalid('Indica una edad entre 18 y 120 años.');
    }

    saving = true;
    saveError = null;
    photoUploadFailed = false;
    var uploadingPhoto = false;
    notifyListeners();
    try {
      final base = current!;
      var photoUrl = base.photoUrl;
      final selectedPhoto = photo;
      if (!skip && selectedPhoto != null) {
        uploadingPhoto = true;
        final uploaded = _uploadedPhoto ??= await dependencies.mediaStorage
            .uploadMedia(
              ownerId: user.id,
              fileName: photoName!,
              mediaType: MediaType.image,
              bytes: selectedPhoto,
              folder: 'avatars',
            );
        uploadingPhoto = false;
        photoUrl = uploaded.url;
        if (mediaUri(photoUrl) == null && !_disposed) {
          activity.localAvatars[photoUrl] = MemoryImage(selectedPhoto);
        }
      }
      current = await dependencies.updateStudentProfile(
        StudentProfile(
          userId: user.id,
          name: displayName,
          goals: goals.toList(),
          level: level,
          modality: modality,
          city: _optional(city.text),
          radiusKm: radius.round(),
          budgetMin: budget.start,
          budgetMax: budget.end,
          currencyCode: base.currencyCode,
          age: skip ? base.age : enteredAge,
          gender: skip ? base.gender : gender,
          photoUrl: photoUrl,
          adFree: base.adFree,
          onboardingCompleted: onboarding || base.onboardingCompleted,
        ),
      );
      photo = null;
      photoName = null;
      _uploadedPhoto = null;
      if (onboarding) {
        await auth.markOnboardingCompleted();
        if (!_disposed) await confirmOnboarding?.call();
        unawaited(
          trackStudentEvent(
            () => dependencies.analyticsService.track(
              name: AnalyticsEventName.onboardingCompleted,
              userId: user.id,
              properties: {'role': user.role.name},
            ),
          ),
        );
      }
      if (!_disposed) activity.changed(catalog: true);
      return true;
    } catch (failure) {
      photoUploadFailed = uploadingPhoto;
      saveError = failure;
      return false;
    } finally {
      saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  static String? _optional(String value) =>
      value.trim().isEmpty ? null : value.trim();

  bool _invalid(String text) {
    validation = text;
    notifyListeners();
    return false;
  }

  Future<void> pickPhoto() async {
    if (pickingPhoto || saving) return;
    pickingPhoto = true;
    photoPickerError = null;
    notifyListeners();
    try {
      final result = await runMediaPicker(
        pickImage,
        fallback: defaultPickImageResult,
      );
      if (_disposed) return;
      photoPickerError = result.errorMessage;
      if (result.file case final file?) {
        photo = Uint8List.fromList(file.bytes);
        photoName = file.fileName;
        _uploadedPhoto = null;
        saveError = null;
      }
    } finally {
      pickingPhoto = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    name.dispose();
    city.dispose();
    cityFocus.dispose();
    age.dispose();
    super.dispose();
  }
}

String levelLabel(StudentLevel level) => switch (level) {
  StudentLevel.beginner => 'Principiante',
  StudentLevel.intermediate => 'Intermedio',
  StudentLevel.advanced => 'Avanzado',
};

class _EditorView extends StatelessWidget {
  const _EditorView({required this.onboarding});
  final bool onboarding;

  Future<void> _save(
    BuildContext context,
    StudentProfileEditor editor, {
    bool skip = false,
  }) async {
    FocusScope.of(context).unfocus();
    final saved = await editor.next(onboarding: onboarding, skip: skip);
    if (!onboarding && saved && context.mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<StudentProfileEditor>();
    return PopScope(
      canPop: !editor.saving && (!onboarding || editor.step == 1),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && onboarding) editor.back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            onboarding ? 'Paso ${editor.step} de 4' : 'Editar perfil',
          ),
          automaticallyImplyLeading: !onboarding,
          leading: onboarding && editor.step > 1
              ? IconButton(
                  tooltip: 'Volver',
                  onPressed: editor.saving ? null : editor.back,
                  icon: const Icon(LucideIcons.chevronLeft),
                )
              : null,
          actions: [
            if (onboarding && editor.step == 4)
              TextButton(
                onPressed: editor.saving || editor.pickingPhoto
                    ? null
                    : () => _save(context, editor, skip: true),
                child: const Text('Saltar'),
              ),
          ],
        ),
        body: SafeArea(
          child: _withRoleSwitch(
            editor.loading
                ? const StudentSkeleton()
                : editor.error != null
                ? StudentProblem(editor.error!, retry: editor.load)
                : Column(
                    children: [
                      if (onboarding)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.page,
                          ),
                          child: StepProgress(
                            step: editor.step,
                            totalSteps: 4,
                            showLabel: false,
                          ),
                        ),
                      Expanded(
                        child: IgnorePointer(
                          ignoring: editor.saving,
                          child: ListView(
                            key: ValueKey(editor.step),
                            padding: const EdgeInsets.all(AppSpacing.page),
                            children: [
                              if (!onboarding || editor.step == 4)
                                _basics(editor),
                              if (!onboarding || editor.step == 1)
                                _goals(editor),
                              if (!onboarding || editor.step == 2)
                                _level(editor),
                              if (!onboarding || editor.step == 3)
                                _preferences(context, editor),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (editor.validation case final problem?)
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  problem,
                                  style: AppTypography.secondary.copyWith(
                                    color: AppColors.errorText,
                                  ),
                                ),
                              ),
                            if (editor.saveError case final error?)
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  isOffline(error)
                                      ? 'Sin conexión'
                                      : editor.photoUploadFailed
                                      ? 'No pudimos subir tu foto. Intenta de nuevo.'
                                      : 'No se pudo guardar tu perfil.',
                                  style: AppTypography.secondary.copyWith(
                                    color: AppColors.errorText,
                                  ),
                                ),
                              ),
                            PrimaryButton(
                              label: editor.saveError != null
                                  ? 'Reintentar'
                                  : !onboarding
                                  ? 'Guardar cambios'
                                  : editor.step == 4
                                  ? 'Empezar a descubrir'
                                  : 'Continuar',
                              onPressed: () => _save(context, editor),
                              enabled:
                                  !editor.pickingPhoto &&
                                  (!onboarding ||
                                      editor.step != 1 ||
                                      editor.goals.isNotEmpty),
                              isLoading: editor.saving,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  /// En el onboarding se puede volver al otro rol aunque la carga falle.
  Widget _withRoleSwitch(Widget content) => !onboarding
      ? content
      : Column(
          children: [
            const RoleSwitchButton(target: UserRole.coach),
            Expanded(child: content),
          ],
        );

  Widget _goals(StudentProfileEditor editor) => _FormSection(
    title: '¿Qué quieres lograr?',
    subtitle: 'Elige uno o varios.',
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final goal in {...studentGoals, ...editor.goals})
          AppChip(
            label: goal,
            selected: editor.goals.contains(goal),
            onSelected: (selected) => editor.edit(() {
              selected ? editor.goals.add(goal) : editor.goals.remove(goal);
            }),
          ),
      ],
    ),
  );

  Widget _level(StudentProfileEditor editor) => _FormSection(
    title: '¿Cuál es tu nivel?',
    child: RadioGroup<StudentLevel>(
      groupValue: editor.level,
      onChanged: (level) {
        if (level != null) editor.edit(() => editor.level = level);
      },
      child: Column(
        children: [
          for (final level in StudentLevel.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                selected: editor.level == level,
                padding: EdgeInsets.zero,
                child: RadioListTile<StudentLevel>(
                  value: level,
                  title: Text(levelLabel(level)),
                  subtitle: Text(switch (level) {
                    StudentLevel.beginner => 'Estoy empezando o volviendo',
                    StudentLevel.intermediate => 'Entreno con constancia',
                    StudentLevel.advanced => 'Llevo años y busco rendimiento',
                  }),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _preferences(
    BuildContext context,
    StudentProfileEditor editor,
  ) => _FormSection(
    title: onboarding
        ? '¿Cómo quieres entrenar?'
        : 'Preferencias de entrenamiento',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Modalidad', style: AppTypography.label),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final mode in [
              CoachModality.inPerson,
              CoachModality.online,
              CoachModality.hybrid,
            ])
              AppChip(
                label: mode == CoachModality.hybrid
                    ? 'Ambas'
                    : modalityLabel(mode),
                selected: mode == editor.modality,
                onSelected: (_) => editor.edit(() => editor.modality = mode),
              ),
          ],
        ),
        const SizedBox(height: 16),
        RawAutocomplete<String>(
          textEditingController: editor.city,
          focusNode: editor.cityFocus,
          optionsBuilder: (value) {
            final text = value.text.trim().toLowerCase();
            if (text.isEmpty) return const [];
            return editor.cities.where(
              (city) => city.toLowerCase().contains(text),
            );
          },
          fieldViewBuilder: (context, text, focus, submit) => AppTextField(
            label: editor.modality == CoachModality.online
                ? 'Ciudad (opcional)'
                : 'Ciudad',
            controller: text,
            focusNode: focus,
            onSubmitted: (_) => submit(),
          ),
          optionsViewBuilder: (context, select, options) => Align(
            alignment: Alignment.topLeft,
            child: Material(
              elevation: 4,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: 160,
                  maxWidth: 260,
                ),
                child: ListView(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  children: [
                    for (final option in options)
                      ListTile(
                        title: Text(option),
                        onTap: () => select(option),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (editor.modality != CoachModality.online) ...[
          const SizedBox(height: 16),
          Text(
            'Radio de búsqueda · ${editor.radius.round()} km',
            style: AppTypography.label,
          ),
          Slider(
            value: editor.radius,
            min: 1,
            max: 100,
            divisions: 99,
            onChanged: (value) => editor.edit(() => editor.radius = value),
            semanticFormatterCallback: (value) => '${value.round()} kilómetros',
          ),
        ],
        const SizedBox(height: 12),
        Text(
          'Presupuesto mensual · ${priceLabel(editor.budget.start, editor.current!.currencyCode)} a '
          '${priceLabel(editor.budget.end, editor.current!.currencyCode)}',
          style: AppTypography.label,
        ),
        RangeSlider(
          values: editor.budget,
          max: editor.budgetLimit,
          divisions: 100,
          onChanged: (value) => editor.edit(() => editor.budget = value),
          semanticFormatterCallback: (value) =>
              priceLabel(value, editor.current!.currencyCode),
        ),
      ],
    ),
  );

  Widget _basics(StudentProfileEditor editor) => _FormSection(
    title: onboarding ? 'Tu foto y datos' : 'Datos personales',
    subtitle: onboarding
        ? 'Opcional. Ayuda a que los coaches te conozcan.'
        : null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (editor.photo case final photo?)
          AppAvatar(name: editor.name.text, image: MemoryImage(photo), size: 72)
        else
          StudentAvatar(name: editor.name.text, url: editor.current?.photoUrl),
        const SizedBox(height: 8),
        SecondaryButton(
          label: editor.photoPickerError == null
              ? 'Elegir foto'
              : 'Reintentar selector',
          icon: LucideIcons.image,
          onPressed: editor.pickPhoto,
          isLoading: editor.pickingPhoto,
          expand: false,
        ),
        if (editor.photoPickerError case final error?)
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: AppTypography.secondary.copyWith(
                color: AppColors.errorText,
              ),
            ),
          ),
        if (!onboarding ||
            (editor.current?.name ?? editor.user.name).trim().length < 3) ...[
          const SizedBox(height: 16),
          AppTextField(label: 'Nombre', controller: editor.name),
        ],
        const SizedBox(height: 16),
        AppTextField(
          label: 'Edad (opcional)',
          controller: editor.age,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          icon: const Icon(LucideIcons.chevronDown),
          initialValue: editor.gender ?? '',
          decoration: const InputDecoration(labelText: 'Género (opcional)'),
          isExpanded: true,
          items: [
            const DropdownMenuItem(
              value: '',
              child: Text('Prefiero no indicar'),
            ),
            for (final label in {
              'Mujer',
              'Hombre',
              'No binario',
              'Otro',
              ?editor.gender,
            })
              DropdownMenuItem(value: label, child: Text(label)),
          ],
          onChanged: (value) =>
              editor.edit(() => editor.gender = value == '' ? null : value),
        ),
      ],
    ),
  );
}

class _FormSection extends StatelessWidget {
  const _FormSection({required this.title, this.subtitle, required this.child});
  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: AppTypography.section),
        ),
        if (subtitle case final text?) ...[
          const SizedBox(height: 8),
          Text(text, style: AppTypography.secondary),
        ],
        const SizedBox(height: 14),
        child,
      ],
    ),
  );
}
