import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../application/coach/coach_use_cases.dart';
import '../../../application/coach_profile/coach_profile_use_cases.dart';
import '../../../application/plans/plan_use_cases.dart';
import '../../../application/reviews/review_use_cases.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../domain/auth/auth_repository.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/coach_profile.dart';
import '../../../domain/models/plan.dart';
import '../../../domain/models/review.dart';
import '../../../domain/repositories/plan_repository.dart';
import '../../../domain/services/analytics_service.dart';
import '../../../domain/services/media_storage.dart';
import '../../../domain/services/push_notification_service.dart';
import '../../messages/utils/media_picker_helper.dart';

/// Controlador del editor "Mi perfil" del coach (§8.4).
class CoachProfileController extends ChangeNotifier {
  String _coachId;
  final String coachProfileId;
  final String? _displayName;
  final EnsureCoachProfile? _ensureCoachProfile;
  final GetCoachProfile _getCoachProfile;
  final UpdateCoachProfile _updateCoachProfile;
  final ReorderCoachGallery _reorderCoachGallery;
  final SetCoachPaused _setCoachPaused;
  final SetCoachVisibility _setCoachVisibility;
  final SubmitCoachVerification _submitCoachVerification;
  final DeleteCoachAccountData? _deleteCoachAccountData;
  final GetCoachDetail _getCoachDetail;
  final GetAllCoachPlans _getAllCoachPlans;
  final CreateCoachPlan _createCoachPlan;
  final UpdateCoachPlan _updateCoachPlan;
  final SetPlanActive _setPlanActive;
  final SetPopularPlan _setPopularPlan;
  final ReorderCoachPlans _reorderCoachPlans;
  final DeleteCoachPlan _deleteCoachPlan;
  final GetCoachReviews _getCoachReviews;
  final ReplyToReview _replyToReview;
  final MediaStorage _mediaStorage;
  final PushNotificationService _pushService;
  final AnalyticsService _analyticsService;
  final AuthRepository _authRepository;
  final AppPreferences _preferences;
  StreamSubscription<String>? _profileChangeSub;

  CoachProfileController({
    String? coachId,
    required this.coachProfileId,
    String? displayName,
    EnsureCoachProfile? ensureCoachProfile,
    required GetCoachProfile getCoachProfile,
    required UpdateCoachProfile updateCoachProfile,
    required ReorderCoachGallery reorderCoachGallery,
    required SetCoachPaused setCoachPaused,
    required SetCoachVisibility setCoachVisibility,
    required SubmitCoachVerification submitCoachVerification,
    DeleteCoachAccountData? deleteCoachAccountData,
    required GetCoachDetail getCoachDetail,
    required GetAllCoachPlans getAllCoachPlans,
    required CreateCoachPlan createCoachPlan,
    required UpdateCoachPlan updateCoachPlan,
    required SetPlanActive setPlanActive,
    required SetPopularPlan setPopularPlan,
    required ReorderCoachPlans reorderCoachPlans,
    required DeleteCoachPlan deleteCoachPlan,
    required GetCoachReviews getCoachReviews,
    required ReplyToReview replyToReview,
    required MediaStorage mediaStorage,
    required PushNotificationService pushService,
    required AnalyticsService analyticsService,
    required AuthRepository authRepository,
    required AppPreferences preferences,
    Stream<String>? onProfileChanged,
  }) : _coachId = coachId ?? '',
       _displayName = displayName,
       _ensureCoachProfile = ensureCoachProfile,
       _getCoachProfile = getCoachProfile,
       _updateCoachProfile = updateCoachProfile,
       _reorderCoachGallery = reorderCoachGallery,
       _setCoachPaused = setCoachPaused,
       _setCoachVisibility = setCoachVisibility,
       _submitCoachVerification = submitCoachVerification,
       _deleteCoachAccountData = deleteCoachAccountData,
       _getCoachDetail = getCoachDetail,
       _getAllCoachPlans = getAllCoachPlans,
       _createCoachPlan = createCoachPlan,
       _updateCoachPlan = updateCoachPlan,
       _setPlanActive = setPlanActive,
       _setPopularPlan = setPopularPlan,
       _reorderCoachPlans = reorderCoachPlans,
       _deleteCoachPlan = deleteCoachPlan,
       _getCoachReviews = getCoachReviews,
       _replyToReview = replyToReview,
       _mediaStorage = mediaStorage,
       _pushService = pushService,
       _analyticsService = analyticsService,
       _authRepository = authRepository,
       _preferences = preferences {
    if (onProfileChanged != null) {
      _profileChangeSub = onProfileChanged.listen(
        (changedCoachId) {
          if (!_disposed &&
              !_isSaving &&
              _coachId.isNotEmpty &&
              changedCoachId == _coachId) {
            unawaited(_refreshProfileSilently());
          }
        },
        onError: (Object error, StackTrace stack) {
          if (_disposed) return;
          _errorMessage =
              'No pudimos actualizar el perfil. Intenta nuevamente.';
          _safeNotify();
        },
      );
    }
  }

  String get coachId => _coachId;

  CoachProfile? _profile;
  Coach? _coachDetail;
  List<Plan> _plans = const [];
  List<Review> _reviews = const [];
  AppUser? _authUser;
  bool _notificationsEnabled = true;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;
  bool _disposed = false;

  CoachProfile? get profile => _profile;
  Coach? get coachDetail => _coachDetail;
  List<Plan> get plans => _plans;
  List<Review> get reviews => _reviews;
  AppUser? get authUser => _authUser;
  bool get notificationsEnabled => _notificationsEnabled;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;

  int get activePlansCount => _plans.where((p) => p.isActive).length;
  bool get hasReachedActivePlansLimit =>
      activePlansCount >= PlanRepository.maxActivePlansPerCoach;
  double get rating => _coachDetail?.rating ?? 0;
  int get reviewsCount => _coachDetail?.reviewsCount ?? _reviews.length;

  Future<String> _resolveCoachId(AppUser? currentUser) async {
    if (_coachId.isNotEmpty) return _coachId;
    if (_ensureCoachProfile != null) {
      final name = (_displayName != null && _displayName.trim().isNotEmpty)
          ? _displayName.trim()
          : (currentUser?.name.trim().isNotEmpty == true
                ? currentUser!.name.trim()
                : 'Coach');
      _coachId = await _ensureCoachProfile(
        profileId: coachProfileId,
        displayName: name,
        city: currentUser?.city,
      );
    }
    return _coachId;
  }

  Future<void> load() async {
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    try {
      final currentUser = await _authRepository.currentUser;
      final resolvedCoachId = await _resolveCoachId(currentUser);
      final results = await Future.wait([
        _getCoachProfile(resolvedCoachId),
        _getCoachDetail(resolvedCoachId),
        _getAllCoachPlans(resolvedCoachId),
        _getCoachReviews(resolvedCoachId),
        _preferences.getBool(PrefKeys.notificationsEnabled, defaultValue: true),
      ]);
      _profile = results[0] as CoachProfile?;
      _coachDetail = results[1] as Coach?;
      _plans = results[2] as List<Plan>;
      _reviews = results[3] as List<Review>;
      _notificationsEnabled = results[4] as bool;
      _authUser = currentUser;
      if (_profile == null) {
        _errorMessage = 'No encontramos la ficha de tu perfil.';
      }
    } catch (_) {
      _errorMessage = 'No pudimos cargar tu perfil. Intenta nuevamente.';
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  Future<void> _refreshProfileSilently() async {
    try {
      final latest = await _getCoachProfile(_coachId);
      if (_disposed || latest == null) return;
      _profile = latest;
      _coachDetail = await _getCoachDetail(_coachId);
      _safeNotify();
    } catch (_) {}
  }

  /// Obtiene la versión más reciente del perfil antes de mutar una sección
  /// específica para no sobrescribir cambios hechos desde otra pestaña (I9).
  Future<CoachProfile?> _latestProfileForPatch() async {
    final current = _profile;
    if (current == null) return null;
    try {
      return await _getCoachProfile(coachId) ?? current;
    } catch (_) {
      return current;
    }
  }

  Future<String?> savePublicData({
    required String publicName,
    required String bio,
    required String city,
    required int experienceYears,
    required List<String> languages,
  }) async {
    if (_profile == null) return 'Perfil no disponible.';
    _isSaving = true;
    _safeNotify();
    try {
      final base = await _latestProfileForPatch();
      if (base == null) return 'Perfil no disponible.';
      _profile = await _updateCoachProfile(
        base.copyWith(
          publicName: publicName,
          bio: bio,
          city: city,
          experienceYears: experienceYears,
          languages: languages,
        ),
      );
      await _refreshCoachDetailBestEffort();
      return null;
    } on ArgumentError catch (e) {
      return e.message?.toString() ?? 'Verifica los datos ingresados.';
    } catch (_) {
      return 'No pudimos guardar los cambios.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  ({PickedMediaFile file, String folder, MediaUploadResult result})?
  _pendingPhoto;

  Future<String?> uploadAvatar(PickedMediaFile file) => _savePhoto(
    file,
    folder: 'avatars',
    uploadError: 'No pudimos subir la foto de perfil.',
    apply: (profile, url) => profile.copyWith(avatarUrl: url),
  );

  Future<String?> addGalleryPhoto(PickedMediaFile file) => _savePhoto(
    file,
    folder: 'coach-gallery',
    uploadError: 'No pudimos subir la foto.',
    apply: (profile, url) =>
        profile.copyWith(gallery: [...profile.gallery, url]),
  );

  Future<String?> _savePhoto(
    PickedMediaFile file, {
    required String folder,
    required String uploadError,
    required CoachProfile Function(CoachProfile, String) apply,
  }) async {
    if (_profile == null) return 'Perfil no disponible.';
    if (_isSaving) {
      return 'Espera a que termine el guardado e intenta de nuevo.';
    }
    _isSaving = true;
    _safeNotify();
    var uploading = false;
    try {
      final base = await _latestProfileForPatch();
      if (base == null) return 'Perfil no disponible.';
      final gallery = folder == 'coach-gallery';
      final cached = _pendingPhoto;
      final alreadyUploaded =
          cached != null &&
          identical(cached.file, file) &&
          cached.folder == folder;
      if (gallery &&
          alreadyUploaded &&
          base.gallery.contains(cached.result.url)) {
        _pendingPhoto = null;
        _profile = base;
        await _refreshCoachDetailBestEffort();
        return null;
      }
      if (gallery && base.gallery.length >= CoachProfile.maxGalleryPhotos) {
        return 'Puedes tener hasta ${CoachProfile.maxGalleryPhotos} fotos en la galería.';
      }
      uploading = !alreadyUploaded;
      final upload = alreadyUploaded
          ? cached.result
          : await _mediaStorage.uploadMedia(
              ownerId: coachProfileId,
              fileName: file.fileName,
              mediaType: MediaType.image,
              bytes: file.bytes,
              folder: folder,
            );
      uploading = false;
      _pendingPhoto = (file: file, folder: folder, result: upload);
      _profile = await _updateCoachProfile(apply(base, upload.url));
      _pendingPhoto = null;
      if (gallery) await _refreshCoachDetailBestEffort();
      return null;
    } catch (_) {
      return uploading
          ? uploadError
          : 'No pudimos guardar la foto en tu perfil.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  Future<String?> removeGalleryPhoto(int index) async {
    final current = _profile;
    if (current == null || index < 0 || index >= current.gallery.length) {
      return null;
    }
    _isSaving = true;
    _safeNotify();
    try {
      final base = await _latestProfileForPatch();
      if (base == null || index >= base.gallery.length) return null;
      final next = List<String>.of(base.gallery)..removeAt(index);
      _profile = await _updateCoachProfile(base.copyWith(gallery: next));
      await _refreshCoachDetailBestEffort();
      return null;
    } catch (_) {
      return 'No pudimos eliminar la foto.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  Future<String?> reorderGallery(int oldIndex, int newIndex) async {
    final current = _profile;
    if (current == null) return null;
    if (oldIndex < 0 || oldIndex >= current.gallery.length) return null;
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    if (target < 0 || target >= current.gallery.length || target == oldIndex) {
      return null;
    }
    final next = List<String>.of(current.gallery);
    final moved = next.removeAt(oldIndex);
    next.insert(target, moved);

    _isSaving = true;
    _safeNotify();
    try {
      _profile = await _reorderCoachGallery(
        coachId: coachId,
        orderedUrls: next,
      );
      await _refreshCoachDetailBestEffort();
      return null;
    } catch (_) {
      return 'No pudimos reordenar la galería.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  Future<String?> saveSpecialtiesAndCertifications({
    required List<String> specialties,
    required List<CoachCertification> certifications,
  }) async {
    if (_profile == null) return 'Perfil no disponible.';
    _isSaving = true;
    _safeNotify();
    try {
      final base = await _latestProfileForPatch();
      if (base == null) return 'Perfil no disponible.';
      _profile = await _updateCoachProfile(
        base.copyWith(specialties: specialties, certifications: certifications),
      );
      await _refreshCoachDetailBestEffort();
      return null;
    } on ArgumentError catch (e) {
      return e.message?.toString() ?? 'Verifica tus especialidades.';
    } catch (_) {
      return 'No pudimos guardar especialidades y certificaciones.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  Future<String?> saveModalityAndSchedule({
    required CoachModality modality,
    required String zone,
    required String schedule,
    double? startingPrice,
  }) async {
    if (_profile == null) return 'Perfil no disponible.';
    _isSaving = true;
    _safeNotify();
    try {
      final base = await _latestProfileForPatch();
      if (base == null) return 'Perfil no disponible.';
      _profile = await _updateCoachProfile(
        base.copyWith(
          modality: modality,
          zone: zone,
          schedule: schedule,
          startingPrice: startingPrice,
        ),
      );
      await _refreshCoachDetailBestEffort();
      return null;
    } catch (_) {
      return 'No pudimos guardar modalidad y horarios.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  void _applySavedPlanLocally(Plan saved) {
    final next = <Plan>[];
    var replaced = false;
    for (final p in _plans) {
      if (p.id == saved.id) {
        next.add(saved);
        replaced = true;
      } else {
        next.add(
          saved.isPopular && p.isPopular ? p.copyWith(isPopular: false) : p,
        );
      }
    }
    if (!replaced) next.add(saved);
    next.sort((a, b) {
      final orderDiff = a.sortOrder.compareTo(b.sortOrder);
      return orderDiff != 0 ? orderDiff : a.tier.index.compareTo(b.tier.index);
    });
    _plans = next;
  }

  Future<void> _refreshPlansBestEffort() async {
    try {
      _plans = await _getAllCoachPlans(coachId);
    } catch (_) {
      // El cambio ya fue confirmado y aplicado localmente; no re-reportar como fallo de guardado.
    }
  }

  Future<void> _refreshCoachDetailBestEffort() async {
    try {
      _coachDetail = await _getCoachDetail(coachId);
    } catch (_) {}
  }

  // ==================== PLANES CRUD ====================

  Future<String?> savePlan(Plan plan, {required bool isNew}) async {
    _isSaving = true;
    _safeNotify();
    try {
      final saved = isNew
          ? await _createCoachPlan(plan)
          : await _updateCoachPlan(plan);
      _applySavedPlanLocally(saved);
      await _refreshPlansBestEffort();
      return null;
    } on StateError catch (e) {
      return e.message;
    } on ArgumentError catch (e) {
      return e.message?.toString() ?? 'Revisa los datos del plan.';
    } catch (_) {
      return 'No pudimos guardar el plan.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  Future<String?> setPlanActive(String planId, bool isActive) async {
    _isSaving = true;
    _safeNotify();
    try {
      final updated = await _setPlanActive(
        coachId: coachId,
        planId: planId,
        isActive: isActive,
      );
      _applySavedPlanLocally(updated);
      await _refreshPlansBestEffort();
      return null;
    } on StateError catch (e) {
      return e.message;
    } catch (_) {
      return 'No pudimos actualizar el estado del plan.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  Future<String?> setPopularPlan(String planId) async {
    _isSaving = true;
    _safeNotify();
    try {
      final updated = await _setPopularPlan(coachId: coachId, planId: planId);
      _applySavedPlanLocally(updated);
      await _refreshPlansBestEffort();
      return null;
    } catch (_) {
      return 'No pudimos marcar el plan como Más popular.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  Future<String?> reorderPlans(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= _plans.length) return null;
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    if (target < 0 || target >= _plans.length || target == oldIndex) {
      return null;
    }
    final next = List<Plan>.of(_plans);
    final moved = next.removeAt(oldIndex);
    next.insert(target, moved);

    _isSaving = true;
    _safeNotify();
    try {
      await _reorderCoachPlans(
        coachId: coachId,
        orderedPlanIds: [for (final p in next) p.id],
      );
      _plans = [
        for (var i = 0; i < next.length; i++) next[i].copyWith(sortOrder: i),
      ];
      await _refreshPlansBestEffort();
      return null;
    } catch (_) {
      return 'No pudimos reordenar los planes.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  Future<String?> deletePlan(String planId) async {
    _isSaving = true;
    _safeNotify();
    try {
      await _deleteCoachPlan(coachId: coachId, planId: planId);
      _plans = _plans.where((p) => p.id != planId).toList(growable: false);
      await _refreshPlansBestEffort();
      return null;
    } catch (_) {
      return 'No pudimos eliminar el plan.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  // ==================== RESEÑAS ====================

  Future<String?> replyToReview({
    required String reviewId,
    required String reply,
  }) async {
    _isSaving = true;
    _safeNotify();
    try {
      final updated = await _replyToReview(
        reviewId: reviewId,
        coachId: coachId,
        reply: reply,
      );
      _reviews = [for (final r in _reviews) r.id == updated.id ? updated : r];
      try {
        _reviews = await _getCoachReviews(coachId);
      } catch (_) {}
      return null;
    } on ArgumentError catch (e) {
      return e.message?.toString() ?? 'Escribe una respuesta válida.';
    } catch (_) {
      return 'No pudimos publicar tu respuesta.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  // ==================== VERIFICACIÓN ====================

  Future<String?> submitVerification({
    required PickedMediaFile idDocument,
    required PickedMediaFile certificationDocument,
  }) async {
    _isSaving = true;
    _safeNotify();
    try {
      final idUpload = await _mediaStorage.uploadMedia(
        ownerId: coachProfileId,
        fileName: idDocument.fileName,
        mediaType: MediaType.document,
        bytes: idDocument.bytes,
        folder: 'verification-docs',
      );
      final certUpload = await _mediaStorage.uploadMedia(
        ownerId: coachProfileId,
        fileName: certificationDocument.fileName,
        mediaType: MediaType.document,
        bytes: certificationDocument.bytes,
        folder: 'verification-docs',
      );
      _profile = await _submitCoachVerification(
        coachId: coachId,
        idDocumentUrl: idUpload.url,
        certificationDocumentUrl: certUpload.url,
      );
      await _refreshCoachDetailBestEffort();
      return null;
    } catch (_) {
      return 'No pudimos enviar tus documentos de verificación.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  // ==================== AJUSTES Y CUENTA ====================

  /// Devuelve un mensaje de error, o `null` si el cambio quedó aplicado.
  Future<String?> setNotificationsEnabled(bool enabled) async {
    final previous = _notificationsEnabled;
    _notificationsEnabled = enabled;
    _safeNotify();
    try {
      if (!enabled) {
        final token = await _pushService.getRegisteredToken(coachProfileId);
        if (token != null) {
          await _pushService.unregisterToken(
            userId: coachProfileId,
            token: token,
          );
        }
      }
      await _preferences.setBool(PrefKeys.notificationsEnabled, enabled);
      return null;
    } catch (_) {
      _notificationsEnabled = previous;
      _safeNotify();
      return 'No pudimos actualizar las notificaciones. Intenta de nuevo.';
    }
  }

  Future<String?> setOpenMessages(bool openMessages) async {
    if (_profile == null) return 'Perfil no disponible.';
    _isSaving = true;
    _safeNotify();
    try {
      final base = await _latestProfileForPatch();
      if (base == null) return 'Perfil no disponible.';
      _profile = await _updateCoachProfile(
        base.copyWith(openMessages: openMessages),
      );
      return null;
    } catch (_) {
      return 'No pudimos actualizar la preferencia de mensajes.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  Future<String?> setPaused(bool paused) async {
    _isSaving = true;
    _safeNotify();
    try {
      _profile = await _setCoachPaused(coachId: coachId, isPaused: paused);
      if (!paused && _profile != null && !_profile!.visible) {
        _profile = await _setCoachVisibility(coachId: coachId, visible: true);
      }
      return null;
    } catch (_) {
      return 'No pudimos actualizar el estado del perfil.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  Future<String?> signOut() async {
    _isSaving = true;
    _safeNotify();
    try {
      await _authRepository.signOut();
      return null;
    } catch (_) {
      return 'No pudimos cerrar tu sesión. Intenta nuevamente.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  Future<String?> deleteAccount() async {
    _isSaving = true;
    _safeNotify();
    try {
      final resolvedCoachId = _coachId.isNotEmpty
          ? _coachId
          : await _resolveCoachId(_authUser);
      if (resolvedCoachId.isNotEmpty) {
        await _deleteCoachAccountData?.call(
          coachId: resolvedCoachId,
          profileId: coachProfileId,
        );
      }
      await _authRepository.deleteAccount();
      // Limpia el estado local tras confirmar el borrado.
      _profile = null;
      _coachDetail = null;
      _plans = const [];
      _reviews = const [];
      _authUser = null;
      try {
        await _preferences.remove(
          PrefKeys.coachOnboardingDraftFor(coachProfileId),
        );
        await _preferences.remove(PrefKeys.coachOnboardingDraft);
      } catch (_) {
        // Ignora fallo de limpieza local de preferencias.
      }
      // Telemetría desacoplada: un fallo en analítica nunca impide eliminar la cuenta.
      try {
        await _analyticsService.track(
          name: AnalyticsEventName.accountDeleted,
          userId: coachProfileId,
          properties: {'role': 'coach', 'coachId': resolvedCoachId},
        );
      } catch (_) {}
      return null;
    } catch (_) {
      return 'No pudimos eliminar tu cuenta. Intenta nuevamente.';
    } finally {
      _isSaving = false;
      _safeNotify();
    }
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_profileChangeSub?.cancel());
    super.dispose();
  }
}
