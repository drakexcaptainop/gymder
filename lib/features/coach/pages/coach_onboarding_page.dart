import '../../../app/role_switch_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../app/session_controller.dart';
import '../../../core/dependencies.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/auth/auth_repository.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/coach_profile.dart';
import '../../../ui/ui.dart';
import '../../messages/utils/media_picker_helper.dart';
import '../controllers/coach_onboarding_controller.dart';
import '../widgets/coach_catalog_constants.dart';
import '../widgets/coach_photo_box.dart';
import '../widgets/coach_photo_upload.dart';
import '../widgets/segmented_selector.dart';

/// Onboarding de 5 pasos del coach con guardado automático de borrador (§6.2).
class CoachOnboardingPage extends StatefulWidget {
  const CoachOnboardingPage({
    super.key,
    this.onCompleted,
    this.coachId,
    this.profileId,
    this.displayName,
    this.preferences,
    this.pickImage,
    this.pickVideo,
  });

  /// Se ejecuta al finalizar el onboarding (tras `AuthRepository.markOnboardingCompleted`).
  final VoidCallback? onCompleted;

  final String? coachId;
  final String? profileId;
  final String? displayName;
  final AppPreferences? preferences;
  final PickImageCallback? pickImage;
  final PickVideoCallback? pickVideo;

  @override
  State<CoachOnboardingPage> createState() => _CoachOnboardingPageState();
}

class _CoachOnboardingPageState extends State<CoachOnboardingPage> {
  late CoachOnboardingController _controller;

  final _nameCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _expCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _zoneCtrl = TextEditingController();
  final _priceMinCtrl = TextEditingController();
  final _priceMaxCtrl = TextEditingController();
  bool _fieldsHydrated = false;
  final _photos = CoachPhotoSelection();

  void _updatePhotos() => setState(() {});

  @override
  void initState() {
    super.initState();
    _photos.addListener(_updatePhotos);
    _initController();
  }

  void _initController() {
    final deps = context.read<AppDependencies>();
    final auth = context.read<AuthRepository>();
    final hasExplicitIdentity =
        widget.coachId != null || widget.profileId != null;
    final effectiveProfileId = widget.profileId ?? deps.currentCoachProfileId;
    final effectiveCoachId = hasExplicitIdentity
        ? widget.coachId
        : deps.currentCoachId;
    _fieldsHydrated = false;
    _controller = CoachOnboardingController(
      coachId: effectiveCoachId,
      profileId: effectiveProfileId,
      displayName: widget.displayName,
      ensureCoachProfile: deps.ensureCoachProfile,
      getCoachProfile: deps.getCoachProfile,
      updateCoachProfile: deps.updateCoachProfile,
      mediaStorage: deps.mediaStorage,
      analyticsService: deps.analyticsService,
      authRepository: auth,
      preferences: widget.preferences ?? deps.preferences,
    );
    _controller.addListener(_hydrateFieldsOnce);
    _controller.init();
  }

  @override
  void didUpdateWidget(covariant CoachOnboardingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coachId != widget.coachId ||
        oldWidget.profileId != widget.profileId) {
      _controller.removeListener(_hydrateFieldsOnce);
      _controller.dispose();
      _initController();
    }
  }

  void _hydrateFieldsOnce() {
    if (_fieldsHydrated || _controller.isLoading) return;
    _fieldsHydrated = true;
    final d = _controller.draft;
    _nameCtrl.text = d.publicName;
    _cityCtrl.text = d.city;
    _expCtrl.text = d.experienceYears;
    _bioCtrl.text = d.bio;
    _zoneCtrl.text = d.zone;
    _priceMinCtrl.text = d.priceMin;
    _priceMaxCtrl.text = d.priceMax;
  }

  @override
  void dispose() {
    _controller.removeListener(_hydrateFieldsOnce);
    _controller.dispose();
    _photos.dispose();
    _nameCtrl.dispose();
    _cityCtrl.dispose();
    _expCtrl.dispose();
    _bioCtrl.dispose();
    _zoneCtrl.dispose();
    _priceMinCtrl.dispose();
    _priceMaxCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() => _photos.select(
    kind: CoachPhotoKind.avatar,
    picker: widget.pickImage,
    upload: (file) async => await _controller.uploadAvatar(file)
        ? null
        : _controller.stepValidationError ??
              'No pudimos subir tu foto de perfil.',
  );

  Future<void> _pickGalleryPhoto() => _photos.select(
    kind: CoachPhotoKind.gallery,
    picker: widget.pickImage,
    upload: (file) async => await _controller.addGalleryPhoto(file)
        ? null
        : _controller.stepValidationError ?? 'No pudimos subir la foto.',
  );

  Future<void> _pickShortVideo() async {
    final result = await runMediaPicker(
      widget.pickVideo,
      fallback: defaultPickShortVideoResult,
    );
    if (!mounted) return;
    if (result.isError) {
      AppSnack.show(
        context,
        result.errorMessage ?? 'No pudimos seleccionar el video.',
        isError: true,
        actionLabel: 'Reintentar',
        onAction: _pickShortVideo,
      );
      return;
    }
    if (result.isPicked) {
      await _controller.uploadShortVideo(result.file!);
    }
  }

  Future<void> _handlePrimaryAction() async {
    if (_controller.step < CoachOnboardingController.totalSteps) {
      _controller.nextStep();
      return;
    }
    final session = context.read<SessionController?>();
    final ok = await _controller.finish(publishNow: true);
    if (ok && mounted && await _refreshSession(session) && mounted) {
      AppSnack.show(context, 'Perfil publicado en el feed');
      widget.onCompleted?.call();
    }
  }

  Future<void> _handleSaveForLater() async {
    final session = context.read<SessionController?>();
    final ok = await _controller.finish(publishNow: false);
    if (ok && mounted && await _refreshSession(session) && mounted) {
      AppSnack.show(
        context,
        'Perfil guardado. Estará oculto hasta completarlo.',
      );
      widget.onCompleted?.call();
    }
  }

  Future<bool> _refreshSession(SessionController? session) async {
    if (session?.status != SessionStatus.enOnboarding) return true;
    try {
      await session!.refreshCurrentUser();
      if (session.status == SessionStatus.autenticado) return true;
      if (mounted && session.status == SessionStatus.enOnboarding) {
        AppSnack.show(
          context,
          'No pudimos confirmar el perfil. Intenta de nuevo.',
          isError: true,
        );
      }
    } catch (_) {
      if (mounted) {
        AppSnack.show(
          context,
          'No pudimos actualizar tu sesión. Intenta de nuevo.',
          isError: true,
        );
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<CoachOnboardingController>.value(
      value: _controller,
      child: Consumer<CoachOnboardingController>(
        builder: (context, controller, _) {
          return Scaffold(
            appBar: AppBar(
              leading: controller.step > 1
                  ? IconButton(
                      tooltip: 'Paso anterior',
                      onPressed: controller.isSaving || _photos.busy
                          ? null
                          : controller.previousStep,
                      icon: const Icon(LucideIcons.chevronLeft, size: 24),
                    )
                  : null,
              automaticallyImplyLeading: false,
              title: Text(
                switch (controller.draftSaveStatus) {
                  DraftSaveStatus.saving =>
                    'Paso ${controller.step} de ${CoachOnboardingController.totalSteps} · Guardando…',
                  DraftSaveStatus.saved =>
                    'Paso ${controller.step} de ${CoachOnboardingController.totalSteps} · Borrador guardado',
                  DraftSaveStatus.error =>
                    'Paso ${controller.step} de ${CoachOnboardingController.totalSteps} · Sin guardar localmente',
                  DraftSaveStatus.idle =>
                    'Paso ${controller.step} de ${CoachOnboardingController.totalSteps}',
                },
                style: AppTypography.secondary.copyWith(
                  color: controller.draftSaveStatus == DraftSaveStatus.error
                      ? AppColors.errorText
                      : AppColors.navy,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            body: SafeArea(
              child: _withRoleSwitch(
                controller.isLoading
                    ? const _OnboardingSkeleton()
                    : controller.errorMessage != null
                    ? Center(
                        child: ErrorState(
                          message: controller.errorMessage!,
                          onRetry: controller.init,
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.page,
                            ),
                            child: StepProgress(
                              step: controller.step,
                              totalSteps: CoachOnboardingController.totalSteps,
                              showLabel: false,
                            ),
                          ),
                          Expanded(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(AppSpacing.page),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (controller.step == 1)
                                    _buildStep1(controller)
                                  else if (controller.step == 2)
                                    _buildStep2(controller)
                                  else if (controller.step == 3)
                                    _buildStep3(controller)
                                  else if (controller.step == 4)
                                    _buildStep4(controller)
                                  else
                                    _buildStep5(controller),
                                  if (controller.stepValidationError != null &&
                                      _photos.error == null) ...[
                                    const SizedBox(height: AppSpacing.md),
                                    AppCard(
                                      errorText: controller.stepValidationError,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.page,
                              AppSpacing.sm,
                              AppSpacing.page,
                              AppSpacing.lg,
                            ),
                            decoration: const BoxDecoration(
                              color: AppColors.white,
                              border: Border(
                                top: BorderSide(color: AppColors.lightGray),
                              ),
                            ),
                            child: Row(
                              children: [
                                if (controller.step == 5) ...[
                                  Expanded(
                                    child: SecondaryButton(
                                      label: 'Terminar después',
                                      onPressed: _handleSaveForLater,
                                      enabled:
                                          !controller.isSaving &&
                                          !controller.isUploadingMedia &&
                                          !_photos.busy,
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                ],
                                Expanded(
                                  child: PrimaryButton(
                                    label: controller.step == 5
                                        ? 'Publicar perfil'
                                        : 'Continuar',
                                    onPressed: _handlePrimaryAction,
                                    isLoading: controller.isSaving,
                                    enabled:
                                        !controller.isUploadingMedia &&
                                        !_photos.busy,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Permite volver a estudiante en cualquier paso, aunque la carga falle.
  Widget _withRoleSwitch(Widget content) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const RoleSwitchButton(target: UserRole.student),
      Expanded(child: content),
    ],
  );

  Widget _buildStep1(CoachOnboardingController controller) {
    final d = controller.draft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Tu identidad', style: AppTypography.title),
        const SizedBox(height: AppSpacing.xs),
        const Text(
          'Esta información aparecerá en tu tarjeta de descubrimiento.',
          style: AppTypography.secondary,
        ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            CoachAvatar(
              name: d.publicName.isEmpty ? 'Coach' : d.publicName,
              url: d.avatarUrl,
              size: 80,
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: SecondaryButton(
                label: d.avatarUrl == null
                    ? 'Subir foto de perfil'
                    : 'Cambiar foto de perfil',
                icon: LucideIcons.camera,
                onPressed: _pickAvatar,
                enabled: !_photos.busy,
                isLoading: controller.isUploadingMedia,
              ),
            ),
          ],
        ),
        CoachPhotoUploadStatus(selection: _photos, kind: CoachPhotoKind.avatar),
        const SizedBox(height: AppSpacing.lg),
        AppTextField(
          label: 'Nombre público',
          hint: 'Ej. Valeria Ríos',
          controller: _nameCtrl,
          onChanged: (v) => controller.updateIdentity(publicName: v),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          label: 'Ciudad',
          hint: 'Ej. Cochabamba',
          controller: _cityCtrl,
          onChanged: (v) => controller.updateIdentity(city: v),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          label: 'Años de experiencia',
          hint: 'Ej. 5',
          controller: _expCtrl,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (v) => controller.updateIdentity(experienceYears: v),
        ),
      ],
    );
  }

  Widget _buildStep2(CoachOnboardingController controller) {
    final selected = controller.draft.specialties;
    final atMax = selected.length >= CoachProfile.maxSpecialties;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Especialidades', style: AppTypography.title),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Elige hasta 5 especialidades (${selected.length}/5).',
          style: AppTypography.secondary,
        ),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final specialty in CoachCatalog.specialties)
              AppChip(
                label: specialty,
                selected: selected.contains(specialty),
                enabled: selected.contains(specialty) || !atMax,
                onSelected: (_) => controller.toggleSpecialty(specialty),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep3(CoachOnboardingController controller) {
    final d = controller.draft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Bio y credenciales', style: AppTypography.title),
        const SizedBox(height: AppSpacing.lg),
        AppTextField(
          label: 'Bio',
          hint: 'Cuéntales cómo trabajas y a quién acompañas',
          controller: _bioCtrl,
          maxLines: 4,
          maxLength: CoachProfile.maxBioLength,
          onChanged: controller.updateBio,
        ),
        const SizedBox(height: AppSpacing.lg),
        const Text('Certificaciones', style: AppTypography.section),
        const SizedBox(height: AppSpacing.sm),
        for (var i = 0; i < d.certifications.length; i++) ...[
          _CertificationDraftCard(
            key: ValueKey(d.certifications[i].id),
            index: i,
            cert: d.certifications[i],
            canDelete: d.certifications.length > 1,
            onChanged: (name, inst, year) => controller.updateCertification(
              i,
              name: name,
              institution: inst,
              year: year,
            ),
            onRemove: () => controller.removeCertification(i),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        SecondaryButton(
          label: 'Agregar certificación',
          icon: LucideIcons.plus,
          onPressed: controller.addCertification,
        ),
        const SizedBox(height: AppSpacing.lg),
        const Text('Idiomas', style: AppTypography.section),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final lang in CoachCatalog.languages)
              AppChip(
                label: lang,
                selected: d.languages.contains(lang),
                onSelected: (_) => controller.toggleLanguage(lang),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep4(CoachOnboardingController controller) {
    final d = controller.draft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Modalidad y tarifas', style: AppTypography.title),
        const SizedBox(height: AppSpacing.lg),
        const Text('Modalidad', style: AppTypography.label),
        const SizedBox(height: AppSpacing.sm),
        CoachSegmentedSelector<CoachModality>(
          options: const [
            (value: CoachModality.inPerson, label: 'Presencial'),
            (value: CoachModality.online, label: 'Online'),
            (value: CoachModality.hybrid, label: 'Ambas'),
          ],
          selected: d.modality,
          onSelected: (m) => controller.updateModalityAndRates(modality: m),
        ),
        if (d.modality != CoachModality.online) ...[
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            label: 'Lugar de entrenamiento',
            hint: 'Gimnasio, parque o zona aproximada',
            controller: _zoneCtrl,
            onChanged: (v) => controller.updateModalityAndRates(zone: v),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(
              child: AppTextField(
                label: 'Desde (Bs/mes)',
                hint: '150',
                controller: _priceMinCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (v) =>
                    controller.updateModalityAndRates(priceMin: v),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: AppTextField(
                label: 'Hasta (Bs/mes)',
                hint: '450',
                controller: _priceMaxCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (v) =>
                    controller.updateModalityAndRates(priceMax: v),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep5(CoachOnboardingController controller) {
    final d = controller.draft;
    final missingPhotos = controller.missingPhotosCount;
    final eligible = controller.isEligibleForFeed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Galería', style: AppTypography.title),
        const SizedBox(height: AppSpacing.xs),
        const Text(
          'Sube de 3 a 6 fotos o un video corto de hasta 30 s. La primera foto será tu portada.',
          style: AppTypography.secondary,
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          selected: eligible,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                eligible ? LucideIcons.circleCheck : LucideIcons.info,
                size: 20,
                color: AppColors.navy,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  eligible
                      ? 'Tu perfil cumple todos los requisitos y ya puede aparecer en el feed.'
                      : 'Regla de publicación: tu perfil no aparecerá en el feed hasta completar los pasos 1–3 y subir al menos 3 fotos'
                            '${missingPhotos > 0 ? ' (te faltan $missingPhotos).' : '.'}',
                  style: AppTypography.secondary.copyWith(
                    color: AppColors.navy,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        CoachPhotoUploadStatus(
          selection: _photos,
          kind: CoachPhotoKind.gallery,
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: CoachProfile.maxGalleryPhotos,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: AppSpacing.sm,
            crossAxisSpacing: AppSpacing.sm,
            childAspectRatio: 4 / 5,
          ),
          itemBuilder: (context, index) {
            if (index < d.gallery.length) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  CoachPhotoBox(
                    url: d.gallery[index],
                    fallbackLabel: index == 0 ? 'Portada' : 'Foto ${index + 1}',
                  ),
                  if (index == 0)
                    const Positioned(
                      left: 6,
                      bottom: 6,
                      child: AppBadge(label: 'Portada', compact: true),
                    ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: SizedBox(
                      width: AppSpacing.minTouch,
                      height: AppSpacing.minTouch,
                      child: IconButton(
                        tooltip: 'Quitar foto ${index + 1}',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: AppSpacing.minTouch,
                          minHeight: AppSpacing.minTouch,
                        ),
                        style: ButtonStyle(
                          backgroundColor: WidgetStatePropertyAll(
                            AppColors.white.withValues(alpha: 0.92),
                          ),
                          foregroundColor: const WidgetStatePropertyAll(
                            AppColors.navy,
                          ),
                          side: WidgetStateProperty.resolveWith(
                            (states) => states.contains(WidgetState.focused)
                                ? const BorderSide(
                                    color: AppColors.cyan,
                                    width: 2,
                                  )
                                : BorderSide.none,
                          ),
                        ),
                        onPressed: controller.isUploadingMedia || _photos.busy
                            ? null
                            : () => controller.removeGalleryPhoto(index),
                        icon: const Icon(LucideIcons.x, size: 18),
                      ),
                    ),
                  ),
                ],
              );
            }
            return Semantics(
              button: true,
              label: 'Subir foto ${index + 1}',
              child: InkWell(
                onTap: controller.isUploadingMedia || _photos.busy
                    ? null
                    : _pickGalleryPhoto,
                borderRadius: BorderRadius.circular(AppRadii.control),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.lightGray.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(AppRadii.control),
                    border: Border.all(color: AppColors.lightGray, width: 1.5),
                  ),
                  child: const Center(
                    child: Icon(
                      LucideIcons.plus,
                      size: 24,
                      color: AppColors.blueGray,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        if (d.shortVideoUrl != null)
          AppCard(
            child: Row(
              children: [
                const Icon(LucideIcons.video, size: 20, color: AppColors.navy),
                const SizedBox(width: AppSpacing.sm),
                const Expanded(
                  child: Text(
                    'Video corto adjunto (máx. 30 s)',
                    style: AppTypography.body,
                  ),
                ),
                IconButton(
                  tooltip: 'Quitar video',
                  onPressed: controller.removeShortVideo,
                  icon: const Icon(
                    LucideIcons.trash2,
                    size: 18,
                    color: AppColors.errorText,
                  ),
                ),
              ],
            ),
          )
        else
          SecondaryButton(
            label: 'Subir video corto (máx. 30 s, opcional)',
            icon: LucideIcons.video,
            onPressed: _pickShortVideo,
            enabled: !_photos.busy,
            isLoading: controller.isUploadingMedia,
          ),
      ],
    );
  }
}

class _CertificationDraftCard extends StatelessWidget {
  const _CertificationDraftCard({
    super.key,
    required this.index,
    required this.cert,
    required this.canDelete,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final DraftCertification cert;
  final bool canDelete;
  final void Function(String? name, String? inst, String? year) onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Certificación ${index + 1}',
                  style: AppTypography.label,
                ),
              ),
              if (canDelete)
                IconButton(
                  tooltip: 'Eliminar certificación',
                  onPressed: onRemove,
                  icon: const Icon(
                    LucideIcons.trash2,
                    size: 18,
                    color: AppColors.errorText,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            initialValue: cert.name,
            decoration: const InputDecoration(
              hintText: 'Nombre de la certificación',
            ),
            onChanged: (v) => onChanged(v, null, null),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  initialValue: cert.institution,
                  decoration: const InputDecoration(hintText: 'Institución'),
                  onChanged: (v) => onChanged(null, v, null),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              SizedBox(
                width: 96,
                child: TextFormField(
                  initialValue: cert.year,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: const InputDecoration(hintText: 'Año'),
                  onChanged: (v) => onChanged(null, null, v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OnboardingSkeleton extends StatelessWidget {
  const _OnboardingSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(AppSpacing.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SkeletonBox(height: 6, radius: 3),
          SizedBox(height: AppSpacing.xl),
          SkeletonBox(width: 180, height: 28, radius: 8),
          SizedBox(height: AppSpacing.lg),
          SkeletonBox(height: 52, radius: 12),
          SizedBox(height: AppSpacing.md),
          SkeletonBox(height: 52, radius: 12),
          SizedBox(height: AppSpacing.md),
          SkeletonBox(height: 52, radius: 12),
        ],
      ),
    );
  }
}
