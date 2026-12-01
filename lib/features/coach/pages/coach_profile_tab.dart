import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../app/app_routes.dart';
import '../../../app/role_switch_button.dart';
import '../../../core/dependencies.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/auth/auth_repository.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/coach_profile.dart';
import '../../../domain/models/plan.dart';
import '../../../domain/models/review.dart';
import '../../../ui/ui.dart';
import '../../messages/utils/adaptive_route.dart';
import '../../messages/utils/media_picker_helper.dart';
import '../controllers/coach_profile_controller.dart';
import '../widgets/coach_catalog_constants.dart';
import '../widgets/coach_photo_box.dart';
import '../widgets/coach_photo_upload.dart';
import '../widgets/coach_toggle_row.dart';
import '../widgets/segmented_selector.dart';
import 'coach_plan_form_page.dart';
import 'coach_profile_review_page.dart';
import 'coach_student_preview_page.dart';

/// Pestaña "Mi perfil" del coach con editor completo, CRUD de planes,
/// galería ordenable, reseñas con respuesta, verificación y ajustes (§8.4).
class CoachProfileTab extends StatefulWidget {
  const CoachProfileTab({
    super.key,
    this.coachId,
    this.coachProfileId,
    this.displayName,
    this.preferences,
    this.pickImage,
    this.onSignedOut,
    this.onAccountDeleted,
  });

  final String? coachId;
  final String? coachProfileId;
  final String? displayName;
  final AppPreferences? preferences;
  final PickImageCallback? pickImage;
  final VoidCallback? onSignedOut;
  final VoidCallback? onAccountDeleted;

  @override
  State<CoachProfileTab> createState() => _CoachProfileTabState();
}

class _CoachProfileTabState extends State<CoachProfileTab> {
  late CoachProfileController _controller;

  final _nameCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _expCtrl = TextEditingController();
  final _zoneCtrl = TextEditingController();
  final _scheduleCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();

  CoachModality _modality = CoachModality.inPerson;
  List<String> _languages = const ['Español'];
  List<String> _specialties = const [];
  List<CoachCertification> _certifications = const [];
  bool _hydrated = false;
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
        widget.coachId != null || widget.coachProfileId != null;
    _hydrated = false;
    _controller = CoachProfileController(
      coachId: hasExplicitIdentity ? widget.coachId : deps.currentCoachId,
      coachProfileId: widget.coachProfileId ?? deps.currentCoachProfileId,
      displayName: widget.displayName,
      ensureCoachProfile: deps.ensureCoachProfile,
      getCoachProfile: deps.getCoachProfile,
      updateCoachProfile: deps.updateCoachProfile,
      reorderCoachGallery: deps.reorderCoachGallery,
      setCoachPaused: deps.setCoachPaused,
      setCoachVisibility: deps.setCoachVisibility,
      submitCoachVerification: deps.submitCoachVerification,
      deleteCoachAccountData: deps.deleteCoachAccountData,
      getCoachDetail: deps.getCoachDetail,
      getAllCoachPlans: deps.getAllCoachPlans,
      createCoachPlan: deps.createCoachPlan,
      updateCoachPlan: deps.updateCoachPlan,
      setPlanActive: deps.setPlanActive,
      setPopularPlan: deps.setPopularPlan,
      reorderCoachPlans: deps.reorderCoachPlans,
      deleteCoachPlan: deps.deleteCoachPlan,
      getCoachReviews: deps.getCoachReviews,
      replyToReview: deps.replyToReview,
      mediaStorage: deps.mediaStorage,
      pushService: deps.pushNotificationService,
      analyticsService: deps.analyticsService,
      authRepository: auth,
      preferences: widget.preferences ?? deps.preferences,
      onProfileChanged: deps.coachProfileRepository.onProfileChanged,
    );
    _controller.addListener(_hydrateFromProfile);
    _controller.load();
  }

  @override
  void didUpdateWidget(covariant CoachProfileTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coachId != widget.coachId ||
        oldWidget.coachProfileId != widget.coachProfileId) {
      _controller.removeListener(_hydrateFromProfile);
      _controller.dispose();
      _initController();
    }
  }

  void _hydrateFromProfile() {
    final p = _controller.profile;
    if (_hydrated || p == null) return;
    _hydrated = true;
    _nameCtrl.text = p.publicName;
    _bioCtrl.text = p.bio ?? '';
    _cityCtrl.text = p.city ?? '';
    _expCtrl.text = p.experienceYears.toString();
    _zoneCtrl.text = p.zone ?? '';
    _scheduleCtrl.text = p.schedule ?? '';
    _priceCtrl.text = p.startingPrice?.toInt().toString() ?? '';
    _modality = p.modality;
    _languages = List.of(p.languages);
    _specialties = List.of(p.specialties);
    _certifications = List.of(p.certifications);
  }

  @override
  void dispose() {
    _controller.removeListener(_hydrateFromProfile);
    _controller.dispose();
    _photos.dispose();
    _nameCtrl.dispose();
    _bioCtrl.dispose();
    _cityCtrl.dispose();
    _expCtrl.dispose();
    _zoneCtrl.dispose();
    _scheduleCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  Future<MediaPickResult> _pickMediaResult() {
    return runMediaPicker(widget.pickImage, fallback: defaultPickImageResult);
  }

  Future<void> _savePublicData() async {
    final err = await _controller.savePublicData(
      publicName: _nameCtrl.text,
      bio: _bioCtrl.text,
      city: _cityCtrl.text,
      experienceYears: int.tryParse(_expCtrl.text.trim()) ?? 0,
      languages: _languages,
    );
    if (!mounted) return;
    AppSnack.show(
      context,
      err ?? 'Datos públicos guardados',
      isError: err != null,
    );
  }

  Future<void> _saveSpecialtiesAndCerts() async {
    final err = await _controller.saveSpecialtiesAndCertifications(
      specialties: _specialties,
      certifications: _certifications,
    );
    if (!mounted) return;
    AppSnack.show(
      context,
      err ?? 'Especialidades y certificaciones guardadas',
      isError: err != null,
    );
  }

  Future<void> _saveModalityAndSchedule() async {
    final err = await _controller.saveModalityAndSchedule(
      modality: _modality,
      zone: _zoneCtrl.text,
      schedule: _scheduleCtrl.text,
      startingPrice: double.tryParse(_priceCtrl.text.trim()),
    );
    if (!mounted) return;
    AppSnack.show(
      context,
      err ?? 'Modalidad y horarios guardados',
      isError: err != null,
    );
  }

  CoachProfile _buildLivePreviewProfile(CoachProfile saved) {
    if (!_hydrated) return saved;
    final trimmedName = _nameCtrl.text.trim();
    final trimmedCity = _cityCtrl.text.trim();
    final trimmedZone = _zoneCtrl.text.trim();
    final trimmedSchedule = _scheduleCtrl.text.trim();
    final parsedExp = int.tryParse(_expCtrl.text.trim());
    final parsedPrice = double.tryParse(_priceCtrl.text.trim());
    return saved.copyWith(
      publicName: trimmedName.isNotEmpty ? trimmedName : saved.publicName,
      bio: _bioCtrl.text.trim(),
      city: trimmedCity.isNotEmpty ? trimmedCity : saved.city,
      experienceYears: parsedExp ?? saved.experienceYears,
      zone: trimmedZone.isNotEmpty ? trimmedZone : saved.zone,
      schedule: trimmedSchedule.isNotEmpty ? trimmedSchedule : saved.schedule,
      startingPrice: parsedPrice ?? saved.startingPrice,
      modality: _modality,
      languages: List.of(_languages),
      specialties: List.of(_specialties),
      certifications: List.of(_certifications),
    );
  }

  Future<void> _openStudentPreview() async {
    final p = _controller.profile;
    if (p == null) return;
    await Navigator.of(context).push(
      adaptivePageRoute<void>(
        context,
        (_) => CoachStudentPreviewPage(
          profile: _buildLivePreviewProfile(p),
          plans: _controller.plans,
          reviews: _controller.reviews,
          rating: _controller.rating,
          reviewsCount: _controller.reviewsCount,
        ),
      ),
    );
  }

  Future<void> _openPlanForm({Plan? existing}) async {
    final p = _controller.profile;
    if (p == null) return;
    final saved = await Navigator.of(context).push<bool>(
      adaptivePageRoute<bool>(
        context,
        (_) => CoachPlanFormPage(
          coachId: _controller.coachId,
          coachName: p.publicName,
          existingPlan: existing,
          canActivateNewPlan: !_controller.hasReachedActivePlansLimit,
          onSave: (plan, {required isNew}) =>
              _controller.savePlan(plan, isNew: isNew),
          onDelete: existing != null
              ? (id) => _controller.deletePlan(id)
              : null,
        ),
      ),
    );
    if (saved == true && mounted) {
      AppSnack.show(context, 'Planes actualizados');
    }
  }

  Future<void> _openAddCertificationSheet() async {
    final nameCtrl = TextEditingController();
    final instCtrl = TextEditingController();
    final yearCtrl = TextEditingController(
      text: DateTime.now().year.toString(),
    );
    final added = await showAppBottomSheet<CoachCertification>(
      context,
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.sm,
          AppSpacing.page,
          AppSpacing.xl,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Agregar certificación', style: AppTypography.section),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Nombre',
                hint: 'Ej. Entrenador Personal Certificado',
                controller: nameCtrl,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Institución',
                hint: 'Ej. Instituto del Deporte',
                controller: instCtrl,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Año',
                controller: yearCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                label: 'Agregar',
                onPressed: () {
                  if (nameCtrl.text.trim().isEmpty) return;
                  Navigator.of(sheetCtx).pop(
                    CoachCertification(
                      name: nameCtrl.text.trim(),
                      institution: instCtrl.text.trim().isEmpty
                          ? 'Institución'
                          : instCtrl.text.trim(),
                      year:
                          int.tryParse(yearCtrl.text.trim()) ??
                          DateTime.now().year,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
    nameCtrl.dispose();
    instCtrl.dispose();
    yearCtrl.dispose();
    if (added != null && mounted) {
      setState(() => _certifications = [..._certifications, added]);
      await _saveSpecialtiesAndCerts();
    }
  }

  Future<void> _openReplyReviewSheet(Review review) async {
    final replyCtrl = TextEditingController(text: review.coachReply ?? '');
    String? error;
    final submitted = await showAppBottomSheet<String>(
      context,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.sm,
            AppSpacing.page,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Responder a ${review.studentName}',
                style: AppTypography.section,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (review.comment != null)
                Text(review.comment!, style: AppTypography.secondary),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Tu respuesta pública',
                hint: 'Agradece o responde a la reseña',
                controller: replyCtrl,
                maxLines: 3,
                maxLength: 1000,
                errorText: error,
              ),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                label: 'Publicar respuesta',
                onPressed: () {
                  if (replyCtrl.text.trim().isEmpty) {
                    setSheetState(() => error = 'Escribe una respuesta');
                    return;
                  }
                  Navigator.of(sheetCtx).pop(replyCtrl.text.trim());
                },
              ),
            ],
          ),
        ),
      ),
    );
    replyCtrl.dispose();
    if (submitted != null && mounted) {
      final err = await _controller.replyToReview(
        reviewId: review.id,
        reply: submitted,
      );
      if (mounted) {
        AppSnack.show(
          context,
          err ?? 'Respuesta publicada',
          isError: err != null,
        );
      }
    }
  }

  Future<void> _openVerificationSheet() async {
    PickedMediaFile? idDoc;
    PickedMediaFile? certDoc;
    String? sheetError;
    bool submitting = false;
    bool pickingFile = false;

    final sent = await showAppBottomSheet<bool>(
      context,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          Future<void> pickDocument({required bool isIdentity}) async {
            if (pickingFile || submitting) return;
            setSheetState(() {
              pickingFile = true;
              sheetError = null;
            });
            try {
              final result = await _pickMediaResult();
              if (!sheetCtx.mounted) return;
              if (result.isError) {
                setSheetState(() {
                  pickingFile = false;
                  sheetError = result.errorMessage;
                });
                return;
              }
              setSheetState(() {
                pickingFile = false;
                if (result.isPicked) {
                  if (isIdentity) {
                    idDoc = result.file;
                  } else {
                    certDoc = result.file;
                  }
                }
              });
            } catch (_) {
              if (!sheetCtx.mounted) return;
              setSheetState(() {
                pickingFile = false;
                sheetError =
                    'No pudimos seleccionar el archivo. Intenta nuevamente.';
              });
            }
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.sm,
              AppSpacing.page,
              AppSpacing.xl,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Verificación de coach',
                    style: AppTypography.section,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    'Sube tu documento de identidad y una certificación vigente para obtener el badge Verificado.',
                    style: AppTypography.secondary,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  SecondaryButton(
                    label: idDoc == null
                        ? 'Subir documento de identidad'
                        : 'Identidad: ${idDoc!.fileName}',
                    icon: LucideIcons.fileText,
                    enabled: !submitting && !pickingFile,
                    onPressed: () => pickDocument(isIdentity: true),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SecondaryButton(
                    label: certDoc == null
                        ? 'Subir certificación profesional'
                        : 'Certificación: ${certDoc!.fileName}',
                    icon: LucideIcons.award,
                    enabled: !submitting && !pickingFile,
                    onPressed: () => pickDocument(isIdentity: false),
                  ),
                  if (sheetError != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      sheetError!,
                      style: AppTypography.secondary.copyWith(
                        color: AppColors.errorText,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  PrimaryButton(
                    label: 'Enviar a revisión',
                    isLoading: submitting,
                    enabled: !pickingFile,
                    onPressed: () async {
                      if (idDoc == null || certDoc == null) {
                        setSheetState(() {
                          sheetError = 'Debes adjuntar ambos documentos.';
                        });
                        return;
                      }
                      setSheetState(() => submitting = true);
                      final err = await _controller.submitVerification(
                        idDocument: idDoc!,
                        certificationDocument: certDoc!,
                      );
                      if (!sheetCtx.mounted) return;
                      if (err != null) {
                        setSheetState(() {
                          submitting = false;
                          sheetError = err;
                        });
                        return;
                      }
                      Navigator.of(sheetCtx).pop(true);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (sent == true && mounted) {
      AppSnack.show(context, 'Documentos enviados a revisión');
    }
  }

  Future<void> _showAccountSheet() async {
    final user = _controller.authUser;
    await showAppBottomSheet<void>(
      context,
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.sm,
          AppSpacing.page,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Cuenta', style: AppTypography.section),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user?.name ?? _controller.profile?.publicName ?? 'Coach',
                    style: AppTypography.body.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    user?.email ?? 'Sesión local de coach',
                    style: AppTypography.secondary,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const AppBadge(
                    label: 'Rol: Coach',
                    background: AppColors.lightGray,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            SecondaryButton(
              label: 'Cerrar',
              onPressed: () => Navigator.of(sheetCtx).pop(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmSignOut() async {
    final err = await _controller.signOut();
    if (!mounted) return;
    if (err != null) {
      AppSnack.show(context, err, isError: true);
      return;
    }
    widget.onSignedOut?.call();
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar cuenta'),
        content: const Text(
          'Esta acción eliminará tu cuenta, tu perfil público y tus planes de forma permanente. No se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.errorText),
            child: const Text('Eliminar cuenta'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final err = await _controller.deleteAccount();
    if (!mounted) return;
    if (err != null) {
      AppSnack.show(context, err, isError: true);
      return;
    }
    widget.onAccountDeleted?.call();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<CoachProfileController>.value(
      value: _controller,
      child: Scaffold(
        body: SafeArea(
          child: Consumer<CoachProfileController>(
            builder: (context, controller, _) {
              if (controller.isLoading && controller.profile == null) {
                return const _ProfileLoadingSkeleton();
              }
              if (controller.errorMessage != null &&
                  controller.profile == null) {
                return Center(
                  child: ErrorState(
                    message: controller.errorMessage!,
                    onRetry: controller.load,
                  ),
                );
              }

              final profile = controller.profile!;
              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.lg,
                  AppSpacing.page,
                  AppSpacing.xl,
                ),
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.sm,
                    children: [
                      const Text('Mi perfil', style: AppTypography.title),
                      SecondaryButton(
                        label: 'Ver como estudiante',
                        icon: LucideIcons.eye,
                        expand: false,
                        onPressed: _openStudentPreview,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (!profile.isLiveInFeed) ...[
                    AppCard(
                      onTap: () => Navigator.of(context).push(
                        adaptivePageRoute<void>(
                          context,
                          (_) => CoachProfileReviewPage(
                            profile: profile,
                            onResumeOrShow: () async =>
                                (await controller.setPaused(false)) == null,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            LucideIcons.eyeOff,
                            size: 20,
                            color: AppColors.errorText,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              profile.isPaused
                                  ? 'Perfil pausado. Toca para revisar el estado.'
                                  : 'Perfil oculto en el feed. Toca para ver requisitos.',
                              style: AppTypography.secondary.copyWith(
                                color: AppColors.navy,
                              ),
                            ),
                          ),
                          const Icon(LucideIcons.chevronRight, size: 18),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  _MiniSwipeCardPreview(
                    profile: _buildLivePreviewProfile(profile),
                    onTap: _openStudentPreview,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _buildPublicDataSection(profile, controller),
                  const SizedBox(height: AppSpacing.lg),
                  _buildGallerySection(profile, controller),
                  const SizedBox(height: AppSpacing.lg),
                  _buildSpecialtiesAndCertsSection(controller),
                  const SizedBox(height: AppSpacing.lg),
                  _buildModalitySection(controller),
                  const SizedBox(height: AppSpacing.lg),
                  _buildPlansSection(controller),
                  const SizedBox(height: AppSpacing.lg),
                  _buildReviewsSection(controller),
                  const SizedBox(height: AppSpacing.lg),
                  _buildVerificationSection(profile),
                  const SizedBox(height: AppSpacing.lg),
                  _buildSettingsSection(profile, controller),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildPublicDataSection(
    CoachProfile profile,
    CoachProfileController controller,
  ) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(title: 'Datos públicos'),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              CoachAvatar(
                name: profile.publicName,
                url: profile.avatarUrl,
                size: 64,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: SecondaryButton(
                  label: 'Cambiar foto',
                  icon: LucideIcons.camera,
                  enabled: !controller.isSaving && !_photos.busy,
                  onPressed: () => _photos.select(
                    kind: CoachPhotoKind.avatar,
                    picker: widget.pickImage,
                    upload: controller.uploadAvatar,
                    onSuccess: () => AppSnack.show(context, 'Foto actualizada'),
                  ),
                ),
              ),
            ],
          ),
          CoachPhotoUploadStatus(
            selection: _photos,
            kind: CoachPhotoKind.avatar,
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Nombre público',
            controller: _nameCtrl,
            enabled: !controller.isSaving,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Bio',
            controller: _bioCtrl,
            maxLines: 3,
            maxLength: CoachProfile.maxBioLength,
            enabled: !controller.isSaving,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: AppTextField(
                  label: 'Ciudad',
                  controller: _cityCtrl,
                  enabled: !controller.isSaving,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              SizedBox(
                width: 112,
                child: AppTextField(
                  label: 'Experiencia',
                  controller: _expCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  enabled: !controller.isSaving,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Text('Idiomas', style: AppTypography.label),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final lang in CoachCatalog.languages)
                AppChip(
                  label: lang,
                  selected: _languages.contains(lang),
                  enabled: !controller.isSaving,
                  onSelected: (on) => setState(() {
                    if (on && !_languages.contains(lang)) {
                      _languages = [..._languages, lang];
                    } else if (!on) {
                      _languages = _languages.where((l) => l != lang).toList();
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(
            label: 'Guardar datos públicos',
            isLoading: controller.isSaving,
            onPressed: _savePublicData,
          ),
        ],
      ),
    );
  }

  Widget _buildGallerySection(
    CoachProfile profile,
    CoachProfileController controller,
  ) {
    final photos = profile.gallery;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Galería',
            subtitle:
                'Arrastra para ordenar (${photos.length}/${CoachProfile.maxGalleryPhotos}). La primera foto es la portada.',
          ),
          const SizedBox(height: AppSpacing.md),
          if (photos.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: AppSpacing.md),
              child: Text(
                'Sube al menos 3 fotos para aparecer en el feed.',
                style: AppTypography.secondary,
              ),
            )
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: photos.length,
              onReorder: (oldIndex, newIndex) async {
                final err = await controller.reorderGallery(oldIndex, newIndex);
                if (err != null && mounted) {
                  AppSnack.show(context, err, isError: true);
                }
              },
              itemBuilder: (context, index) {
                final url = photos[index];
                return Padding(
                  key: ValueKey('gallery_${url}_$index'),
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadii.control),
                      border: Border.all(color: AppColors.lightGray),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            ReorderableDragStartListener(
                              index: index,
                              enabled: !controller.isSaving,
                              child: Semantics(
                                container: true,
                                label:
                                    'Arrastrar foto ${index + 1} de ${photos.length} para reordenar',
                                child: const SizedBox(
                                  width: AppSpacing.minTouch,
                                  height: AppSpacing.minTouch,
                                  child: Center(
                                    child: Icon(
                                      LucideIcons.gripVertical,
                                      size: 18,
                                      color: AppColors.blueGray,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 48,
                              height: 60,
                              child: CoachPhotoBox(
                                url: url,
                                fallbackLabel: '${index + 1}',
                                borderRadius: 8,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    index == 0
                                        ? 'Portada'
                                        : 'Foto ${index + 1}',
                                    style: AppTypography.body.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    index == 0
                                        ? 'Posición 1 de ${photos.length} · Se muestra primero'
                                        : 'Posición ${index + 1} de ${photos.length}',
                                    style: AppTypography.secondary,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            _AccessibleIconAction(
                              tooltip:
                                  'Subir foto ${index + 1} a posición $index',
                              icon: LucideIcons.arrowUp,
                              onPressed: index > 0 && !controller.isSaving
                                  ? () async {
                                      final err = await controller
                                          .reorderGallery(index, index - 1);
                                      if (err != null && context.mounted) {
                                        AppSnack.show(
                                          context,
                                          err,
                                          isError: true,
                                        );
                                      }
                                    }
                                  : null,
                            ),
                            _AccessibleIconAction(
                              tooltip:
                                  'Bajar foto ${index + 1} a posición ${index + 2}',
                              icon: LucideIcons.arrowDown,
                              onPressed:
                                  index < photos.length - 1 &&
                                      !controller.isSaving
                                  ? () async {
                                      final err = await controller
                                          .reorderGallery(index, index + 2);
                                      if (err != null && context.mounted) {
                                        AppSnack.show(
                                          context,
                                          err,
                                          isError: true,
                                        );
                                      }
                                    }
                                  : null,
                            ),
                            _AccessibleIconAction(
                              tooltip: 'Eliminar foto ${index + 1}',
                              icon: LucideIcons.trash2,
                              color: AppColors.errorText,
                              onPressed: controller.isSaving
                                  ? null
                                  : () async {
                                      final err = await controller
                                          .removeGalleryPhoto(index);
                                      if (!context.mounted) return;
                                      AppSnack.show(
                                        context,
                                        err ?? 'Foto eliminada',
                                        isError: err != null,
                                      );
                                    },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          CoachPhotoUploadStatus(
            selection: _photos,
            kind: CoachPhotoKind.gallery,
          ),
          SecondaryButton(
            label: 'Subir foto',
            icon: LucideIcons.plus,
            enabled:
                photos.length < CoachProfile.maxGalleryPhotos &&
                !controller.isSaving &&
                !_photos.busy,
            onPressed: () => _photos.select(
              kind: CoachPhotoKind.gallery,
              picker: widget.pickImage,
              upload: controller.addGalleryPhoto,
              onSuccess: () =>
                  AppSnack.show(context, 'Foto agregada a la galería'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpecialtiesAndCertsSection(CoachProfileController controller) {
    final atMax = _specialties.length >= CoachProfile.maxSpecialties;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Especialidades y certificaciones',
            subtitle: '${_specialties.length}/5 especialidades',
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final s in CoachCatalog.specialties)
                AppChip(
                  label: s,
                  selected: _specialties.contains(s),
                  enabled:
                      !controller.isSaving &&
                      (_specialties.contains(s) || !atMax),
                  onSelected: (on) => setState(() {
                    if (on && !_specialties.contains(s) && !atMax) {
                      _specialties = [..._specialties, s];
                    } else if (!on) {
                      _specialties = _specialties.where((x) => x != s).toList();
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Text('Certificaciones', style: AppTypography.label),
          const SizedBox(height: AppSpacing.sm),
          if (_certifications.isEmpty)
            const Text(
              'Aún no agregaste certificaciones.',
              style: AppTypography.secondary,
            )
          else
            for (var i = 0; i < _certifications.length; i++) ...[
              Row(
                children: [
                  const Icon(
                    LucideIcons.award,
                    size: 18,
                    color: AppColors.navy,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      '${_certifications[i].name} · ${_certifications[i].institution} · ${_certifications[i].year}',
                      style: AppTypography.body,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Eliminar certificación',
                    onPressed: controller.isSaving
                        ? null
                        : () {
                            setState(() {
                              _certifications = List.of(_certifications)
                                ..removeAt(i);
                            });
                          },
                    icon: const Icon(
                      LucideIcons.trash2,
                      size: 16,
                      color: AppColors.errorText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: 'Agregar certificación',
                  icon: LucideIcons.plus,
                  enabled: !controller.isSaving,
                  onPressed: _openAddCertificationSheet,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: PrimaryButton(
                  label: 'Guardar',
                  isLoading: controller.isSaving,
                  onPressed: _saveSpecialtiesAndCerts,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModalitySection(CoachProfileController controller) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(title: 'Modalidad, zona y horarios'),
          const SizedBox(height: AppSpacing.md),
          CoachSegmentedSelector<CoachModality>(
            options: const [
              (value: CoachModality.inPerson, label: 'Presencial'),
              (value: CoachModality.online, label: 'Online'),
              (value: CoachModality.hybrid, label: 'Ambas'),
            ],
            selected: _modality,
            enabled: !controller.isSaving,
            onSelected: (m) => setState(() => _modality = m),
          ),
          if (_modality != CoachModality.online) ...[
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Zona aproximada',
              hint: 'Nunca se muestra tu dirección exacta',
              controller: _zoneCtrl,
              enabled: !controller.isSaving,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Horarios generales',
            hint: 'Ej. Lun a vie 6:00–21:00',
            controller: _scheduleCtrl,
            enabled: !controller.isSaving,
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Tarifa desde (Bs/mes)',
            controller: _priceCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            enabled: !controller.isSaving,
          ),
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(
            label: 'Guardar modalidad y horarios',
            isLoading: controller.isSaving,
            onPressed: _saveModalityAndSchedule,
          ),
        ],
      ),
    );
  }

  Widget _buildPlansSection(CoachProfileController controller) {
    final plans = controller.plans;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              const Text('Planes', style: AppTypography.section),
              Text(
                '${controller.activePlansCount}/5 activos',
                style: AppTypography.secondary,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (plans.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Text(
                'Crea tu primer plan para que los estudiantes comparen tus opciones.',
                style: AppTypography.secondary,
              ),
            )
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: plans.length,
              onReorder: (oldIndex, newIndex) async {
                final err = await controller.reorderPlans(oldIndex, newIndex);
                if (err != null && mounted) {
                  AppSnack.show(context, err, isError: true);
                }
              },
              itemBuilder: (context, index) {
                final plan = plans[index];
                final period = plan.billingPeriod == PlanBillingPeriod.monthly
                    ? '/ mes'
                    : 'total';
                return Container(
                  key: ValueKey('plan_${plan.id}'),
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: AppColors.lightGray)),
                  ),
                  child: Row(
                    children: [
                      ReorderableDragStartListener(
                        index: index,
                        enabled: !controller.isSaving,
                        child: Semantics(
                          label: 'Arrastrar plan ${plan.title} para reordenar',
                          child: const SizedBox(
                            width: AppSpacing.minTouch,
                            height: AppSpacing.minTouch,
                            child: Center(
                              child: Icon(
                                LucideIcons.gripVertical,
                                size: 18,
                                color: AppColors.blueGray,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  plan.title,
                                  style: AppTypography.body.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (plan.isPopular)
                                  const AppBadge(
                                    label: 'Más popular',
                                    compact: true,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${CoachCatalog.formatPrice(plan.price, plan.currencyCode)} $period'
                              '${plan.durationWeeks != null ? ' · ${plan.durationWeeks} sem' : ''}',
                              style: AppTypography.secondary,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Marcar ${plan.title} como Más popular',
                        onPressed: controller.isSaving
                            ? null
                            : () async {
                                final err = await controller.setPopularPlan(
                                  plan.id,
                                );
                                if (!context.mounted) return;
                                AppSnack.show(
                                  context,
                                  err ?? 'Plan marcado como Más popular',
                                  isError: err != null,
                                );
                              },
                        icon: Icon(
                          LucideIcons.star,
                          size: 18,
                          color: plan.isPopular
                              ? AppColors.navy
                              : AppColors.blueGray,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Editar plan ${plan.title}',
                        onPressed: controller.isSaving
                            ? null
                            : () => _openPlanForm(existing: plan),
                        icon: const Icon(LucideIcons.pencil, size: 18),
                      ),
                      Semantics(
                        toggled: plan.isActive,
                        label: 'Activar plan ${plan.title}',
                        child: Switch(
                          value: plan.isActive,
                          onChanged: controller.isSaving
                              ? null
                              : (on) async {
                                  final err = await controller.setPlanActive(
                                    plan.id,
                                    on,
                                  );
                                  if (err != null && context.mounted) {
                                    AppSnack.show(context, err, isError: true);
                                  }
                                },
                          activeThumbColor: AppColors.navy,
                          activeTrackColor: AppColors.lime,
                          inactiveThumbColor: AppColors.white,
                          inactiveTrackColor: AppColors.lightGray,
                          trackOutlineColor: const WidgetStatePropertyAll(
                            Colors.transparent,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          const SizedBox(height: AppSpacing.md),
          SecondaryButton(
            label: 'Nuevo plan',
            icon: LucideIcons.plus,
            enabled: !controller.isSaving,
            onPressed: () => _openPlanForm(),
          ),
          if (controller.hasReachedActivePlansLimit) ...[
            const SizedBox(height: AppSpacing.xs),
            const Text(
              'Llegaste al máximo de 5 planes activos. Desactiva alguno para activar uno nuevo.',
              style: AppTypography.secondary,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReviewsSection(CoachProfileController controller) {
    final reviews = controller.reviews;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Reseñas',
            subtitle: reviews.isEmpty
                ? 'Aún sin reseñas'
                : '${controller.rating.toStringAsFixed(1)} · ${reviews.length} reseñas',
          ),
          const SizedBox(height: AppSpacing.sm),
          if (reviews.isEmpty)
            const Text(
              'Cuando tus estudiantes dejen una reseña podrás responderla aquí.',
              style: AppTypography.secondary,
            )
          else
            for (final r in reviews) ...[
              Container(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: AppColors.lightGray)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.studentName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.body.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        RatingStars(rating: r.rating.toDouble(), compact: true),
                      ],
                    ),
                    if (r.comment != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(r.comment!, style: AppTypography.body),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    if (r.coachReply != null)
                      Text(
                        'Tu respuesta: ${r.coachReply}',
                        style: AppTypography.secondary,
                      )
                    else
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: controller.isSaving
                              ? null
                              : () => _openReplyReviewSheet(r),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            padding: EdgeInsets.zero,
                            foregroundColor: AppColors.navy,
                          ),
                          child: const Text('Responder'),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          const SizedBox(height: AppSpacing.xs),
          const Text(
            'Las reseñas no se pueden borrar.',
            style: AppTypography.secondary,
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationSection(CoachProfile profile) {
    final status = profile.verificationStatus;
    final badgeBg = switch (status) {
      VerificationStatus.verified => AppColors.cyan,
      VerificationStatus.rejected => AppColors.error.withValues(alpha: 0.14),
      _ => AppColors.lightGray,
    };
    final badgeFg = status == VerificationStatus.rejected
        ? AppColors.errorText
        : AppColors.navy;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(title: 'Verificación'),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Documento de identidad y certificación',
                  style: AppTypography.body,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppBadge(
                label: CoachCatalog.verificationLabel(status),
                background: badgeBg,
                foreground: badgeFg,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (status == VerificationStatus.notSubmitted ||
              status == VerificationStatus.rejected)
            SecondaryButton(
              label: status == VerificationStatus.rejected
                  ? 'Volver a enviar documentos'
                  : 'Subir documentos',
              icon: LucideIcons.shieldCheck,
              onPressed: _openVerificationSheet,
            )
          else
            Text(
              status == VerificationStatus.verified
                  ? 'Tu perfil muestra el badge Verificado ante los estudiantes.'
                  : 'Estamos revisando tus documentos. Te avisaremos pronto.',
              style: AppTypography.secondary,
            ),
        ],
      ),
    );
  }

  Widget _buildSettingsSection(
    CoachProfile profile,
    CoachProfileController controller,
  ) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(title: 'Ajustes'),
          const SizedBox(height: AppSpacing.sm),
          CoachToggleRow(
            title: 'Notificaciones',
            value: controller.notificationsEnabled,
            onChanged: (enabled) async {
              final error = await controller.setNotificationsEnabled(enabled);
              if (error != null && mounted) {
                AppSnack.show(context, error, isError: true);
              }
            },
          ),
          const Divider(height: 16, color: AppColors.lightGray),
          CoachToggleRow(
            title: 'Mensajes abiertos (sin match)',
            subtitle: 'Permite que estudiantes te escriban directamente',
            value: profile.openMessages,
            enabled: !controller.isSaving,
            onChanged: (v) async {
              final err = await controller.setOpenMessages(v);
              if (err != null && mounted) {
                AppSnack.show(context, err, isError: true);
              }
            },
          ),
          const Divider(height: 16, color: AppColors.lightGray),
          CoachToggleRow(
            title: 'Pausar perfil',
            subtitle: 'Oculta temporalmente tu ficha en el feed',
            value: profile.isPaused,
            enabled: !controller.isSaving,
            onChanged: (v) async {
              final err = await controller.setPaused(v);
              if (mounted) {
                AppSnack.show(
                  context,
                  err ?? (v ? 'Perfil pausado' : 'Perfil reanudado'),
                  isError: err != null,
                );
              }
            },
          ),
          const Divider(height: 16, color: AppColors.lightGray),
          const RoleSwitchButton(target: UserRole.student),
          if (GoRouter.maybeOf(context) != null) ...[
            for (final (route, label) in [
              (AppRoutes.terms, 'Términos y condiciones'),
              (AppRoutes.privacy, 'Política de privacidad'),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(label),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: () => context.pushNamed(route),
              ),
          ],
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.userCog, color: AppColors.navy),
            title: const Text('Cuenta'),
            trailing: const Icon(LucideIcons.chevronRight, size: 18),
            onTap: _showAccountSheet,
          ),
          const Divider(height: 1, color: AppColors.lightGray),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.logOut, color: AppColors.navy),
            title: const Text('Cerrar sesión'),
            onTap: controller.isSaving ? null : _confirmSignOut,
          ),
          const Divider(height: 1, color: AppColors.lightGray),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.trash2, color: AppColors.errorText),
            title: const Text(
              'Eliminar cuenta',
              style: TextStyle(color: AppColors.errorText),
            ),
            onTap: controller.isSaving ? null : _confirmDeleteAccount,
          ),
        ],
      ),
    );
  }
}

class _AccessibleIconAction extends StatelessWidget {
  const _AccessibleIconAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.color,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      constraints: const BoxConstraints(
        minWidth: AppSpacing.minTouch,
        minHeight: AppSpacing.minTouch,
      ),
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(
          Size(AppSpacing.minTouch, AppSpacing.minTouch),
        ),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return AppColors.blueGray.withValues(alpha: 0.4);
          }
          return color ?? AppColors.navy;
        }),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? const BorderSide(color: AppColors.cyan, width: 2)
              : BorderSide.none,
        ),
      ),
      icon: Icon(icon, size: 18),
    );
  }
}

class _MiniSwipeCardPreview extends StatelessWidget {
  const _MiniSwipeCardPreview({required this.profile, required this.onTap});

  final CoachProfile profile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final price = profile.startingPrice != null
        ? 'desde ${CoachCatalog.formatPrice(profile.startingPrice!, profile.currencyCode)}/mes'
        : 'Sin tarifa';
    return Semantics(
      button: true,
      label: 'Vista previa de tarjeta de swipe. Toca para ver como estudiante.',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.swipe),
        child: SizedBox(
          height: 196,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.swipe),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CoachPhotoBox(
                  url: profile.coverPhotoUrl,
                  fallbackLabel: profile.publicName,
                  borderRadius: AppRadii.swipe,
                ),
                Positioned(
                  top: 12,
                  right: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.navy.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Text(
                      'VISTA PREVIA DE TARJETA',
                      style: AppTypography.label.copyWith(
                        fontSize: 10,
                        color: AppColors.white,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          AppColors.navy.withValues(alpha: 0.94),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (profile.specialties.isNotEmpty)
                          AppBadge(label: profile.specialties.first),
                        const SizedBox(height: 6),
                        Text(
                          profile.publicName,
                          style: AppTypography.section.copyWith(
                            color: AppColors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${profile.experienceYears} años · ${profile.city ?? 'Sin ciudad'} · $price',
                          style: AppTypography.secondary.copyWith(
                            color: AppColors.white.withValues(alpha: 0.86),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileLoadingSkeleton extends StatelessWidget {
  const _ProfileLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.page),
      children: const [
        SkeletonBox(width: 150, height: 28, radius: 8),
        SizedBox(height: AppSpacing.lg),
        SkeletonBox(height: 196, radius: 28),
        SizedBox(height: AppSpacing.lg),
        SkeletonBox(height: 220),
        SizedBox(height: AppSpacing.lg),
        SkeletonBox(height: 180),
      ],
    );
  }
}
