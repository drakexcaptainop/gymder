import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../application/coach_profile/coach_profile_use_cases.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../domain/auth/auth_repository.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/coach_profile.dart';
import '../../../domain/services/analytics_service.dart';
import '../../../domain/services/media_storage.dart';
import '../../messages/utils/media_picker_helper.dart';

/// Certificación en edición dentro del borrador del onboarding del coach.
class DraftCertification {
  static int _sequence = 0;

  final String id;
  String name;
  String institution;
  String year;

  DraftCertification({
    String? id,
    this.name = '',
    this.institution = '',
    this.year = '',
  }) : id = (id != null && id.isNotEmpty)
           ? id
           : 'cert_${DateTime.now().microsecondsSinceEpoch}_${++_sequence}';

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'institution': institution,
    'year': year,
  };

  factory DraftCertification.fromJson(Map<String, dynamic> json) =>
      DraftCertification(
        id: json['id'] as String?,
        name: (json['name'] as String?) ?? '',
        institution: (json['institution'] as String?) ?? '',
        year: (json['year'] as String?) ?? '',
      );
}

/// Estado serializable del borrador del onboarding del coach (§6.2).
class CoachOnboardingDraft {
  final int step; // 1..5
  final String? avatarUrl;
  final String publicName;
  final String city;
  final String experienceYears;
  final List<String> specialties;
  final String bio;
  final List<DraftCertification> certifications;
  final List<String> languages;
  final CoachModality modality;
  final String zone;
  final String priceMin;
  final String priceMax;
  final List<String> gallery;
  final String? shortVideoUrl;

  const CoachOnboardingDraft({
    this.step = 1,
    this.avatarUrl,
    this.publicName = '',
    this.city = '',
    this.experienceYears = '',
    this.specialties = const [],
    this.bio = '',
    this.certifications = const [],
    this.languages = const ['Español'],
    this.modality = CoachModality.hybrid,
    this.zone = '',
    this.priceMin = '',
    this.priceMax = '',
    this.gallery = const [],
    this.shortVideoUrl,
  });

  CoachOnboardingDraft copyWith({
    int? step,
    String? avatarUrl,
    bool clearAvatar = false,
    String? publicName,
    String? city,
    String? experienceYears,
    List<String>? specialties,
    String? bio,
    List<DraftCertification>? certifications,
    List<String>? languages,
    CoachModality? modality,
    String? zone,
    String? priceMin,
    String? priceMax,
    List<String>? gallery,
    String? shortVideoUrl,
    bool clearShortVideo = false,
  }) {
    return CoachOnboardingDraft(
      step: step ?? this.step,
      avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
      publicName: publicName ?? this.publicName,
      city: city ?? this.city,
      experienceYears: experienceYears ?? this.experienceYears,
      specialties: specialties ?? this.specialties,
      bio: bio ?? this.bio,
      certifications: certifications ?? this.certifications,
      languages: languages ?? this.languages,
      modality: modality ?? this.modality,
      zone: zone ?? this.zone,
      priceMin: priceMin ?? this.priceMin,
      priceMax: priceMax ?? this.priceMax,
      gallery: gallery ?? this.gallery,
      shortVideoUrl: clearShortVideo
          ? null
          : (shortVideoUrl ?? this.shortVideoUrl),
    );
  }

  Map<String, dynamic> toJson() => {
    'step': step,
    'avatarUrl': avatarUrl,
    'publicName': publicName,
    'city': city,
    'experienceYears': experienceYears,
    'specialties': specialties,
    'bio': bio,
    'certifications': certifications.map((c) => c.toJson()).toList(),
    'languages': languages,
    'modality': modality.name,
    'zone': zone,
    'priceMin': priceMin,
    'priceMax': priceMax,
    'gallery': gallery,
    'shortVideoUrl': shortVideoUrl,
  };

  factory CoachOnboardingDraft.fromJson(Map<String, dynamic> json) {
    final modalityName = json['modality'] as String?;
    final modality = CoachModality.values.firstWhere(
      (m) => m.name == modalityName,
      orElse: () => CoachModality.hybrid,
    );
    final rawCerts = (json['certifications'] as List<dynamic>?) ?? const [];
    return CoachOnboardingDraft(
      step: ((json['step'] as num?)?.toInt() ?? 1).clamp(1, 5),
      avatarUrl: json['avatarUrl'] as String?,
      publicName: (json['publicName'] as String?) ?? '',
      city: (json['city'] as String?) ?? '',
      experienceYears: (json['experienceYears'] as String?) ?? '',
      specialties: ((json['specialties'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .toList(),
      bio: (json['bio'] as String?) ?? '',
      certifications: rawCerts
          .whereType<Map<String, dynamic>>()
          .map(DraftCertification.fromJson)
          .toList(),
      languages: ((json['languages'] as List<dynamic>?) ?? const ['Español'])
          .whereType<String>()
          .toList(),
      modality: modality,
      zone: (json['zone'] as String?) ?? '',
      priceMin: (json['priceMin'] as String?) ?? '',
      priceMax: (json['priceMax'] as String?) ?? '',
      gallery: ((json['gallery'] as List<dynamic>?) ?? const [])
          .whereType<String>()
          .toList(),
      shortVideoUrl: json['shortVideoUrl'] as String?,
    );
  }
}

/// Estado real de persistencia local del borrador de onboarding.
enum DraftSaveStatus { idle, saving, saved, error }

/// Controlador del onboarding de 5 pasos del coach con guardado de borrador (§6.2).
class CoachOnboardingController extends ChangeNotifier {
  static const int totalSteps = 5;

  String _coachId;
  final String profileId;
  final String? _initialDisplayName;
  final EnsureCoachProfile? _ensureCoachProfile;
  final GetCoachProfile _getCoachProfile;
  final UpdateCoachProfile _updateCoachProfile;
  final MediaStorage _mediaStorage;
  final AnalyticsService _analyticsService;
  final AuthRepository _authRepository;
  final AppPreferences _preferences;

  CoachOnboardingController({
    String? coachId,
    required this.profileId,
    String? displayName,
    EnsureCoachProfile? ensureCoachProfile,
    required GetCoachProfile getCoachProfile,
    required UpdateCoachProfile updateCoachProfile,
    required MediaStorage mediaStorage,
    required AnalyticsService analyticsService,
    required AuthRepository authRepository,
    required AppPreferences preferences,
  }) : _coachId = coachId ?? '',
       _initialDisplayName = displayName,
       _ensureCoachProfile = ensureCoachProfile,
       _getCoachProfile = getCoachProfile,
       _updateCoachProfile = updateCoachProfile,
       _mediaStorage = mediaStorage,
       _analyticsService = analyticsService,
       _authRepository = authRepository,
       _preferences = preferences;

  String get coachId => _coachId;

  CoachOnboardingDraft _draft = CoachOnboardingDraft(
    certifications: [DraftCertification()],
  );
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isUploadingMedia = false;
  bool _draftRestored = false;
  DraftSaveStatus _draftSaveStatus = DraftSaveStatus.idle;
  Future<void>? _inFlightPersist;
  String? _queuedPayload;
  Future<void>? _activeUpload;
  int _persistSeq = 0;
  String? _errorMessage;
  String? _stepValidationError;
  bool _disposed = false;

  CoachOnboardingDraft get draft => _draft;
  int get step => _draft.step;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  bool get isUploadingMedia => _isUploadingMedia;
  bool get draftRestored => _draftRestored;
  DraftSaveStatus get draftSaveStatus => _draftSaveStatus;
  String? get errorMessage => _errorMessage;
  String? get stepValidationError => _stepValidationError;

  String get _draftKey => PrefKeys.coachOnboardingDraftFor(profileId);

  CoachProfile buildProfileSnapshot({required bool visible}) {
    final parsedExp = int.tryParse(_draft.experienceYears.trim()) ?? 0;
    final parsedPrice = double.tryParse(_draft.priceMin.trim());
    final certs = <CoachCertification>[];
    for (final c in _draft.certifications) {
      final n = c.name.trim();
      final inst = c.institution.trim();
      final yr = int.tryParse(c.year.trim()) ?? DateTime.now().year;
      if (n.isNotEmpty) {
        certs.add(
          CoachCertification(
            name: n,
            institution: inst.isEmpty ? 'Institución' : inst,
            year: yr,
          ),
        );
      }
    }
    return CoachProfile(
      coachId: coachId,
      profileId: profileId,
      publicName: _draft.publicName.trim().isEmpty
          ? 'Coach'
          : _draft.publicName.trim(),
      avatarUrl: _draft.avatarUrl,
      bio: _draft.bio.trim().isEmpty ? null : _draft.bio.trim(),
      experienceYears: parsedExp < 0 ? 0 : parsedExp,
      specialties: List.unmodifiable(_draft.specialties),
      certifications: List.unmodifiable(certs),
      languages: List.unmodifiable(_draft.languages),
      modality: _draft.modality,
      city: _draft.city.trim().isEmpty ? null : _draft.city.trim(),
      zone: _draft.zone.trim().isEmpty ? null : _draft.zone.trim(),
      startingPrice: parsedPrice != null && parsedPrice > 0
          ? parsedPrice
          : null,
      gallery: List.unmodifiable(_draft.gallery),
      shortVideoUrl: _draft.shortVideoUrl,
      visible: visible,
    );
  }

  /// Verifica la regla §6.2: pasos 1–3 completos y al menos 3 fotos.
  CoachProfileCompletion get currentCompletion =>
      buildProfileSnapshot(visible: true).computeCompletion();

  bool get isEligibleForFeed => currentCompletion.isEligibleForFeed;

  int get missingPhotosCount =>
      (CoachProfile.minGalleryPhotosForFeed - _draft.gallery.length).clamp(
        0,
        CoachProfile.minGalleryPhotosForFeed,
      );

  Future<void> init() async {
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    try {
      final currentUser = await _authRepository.currentUser;
      if (_coachId.isEmpty && _ensureCoachProfile != null) {
        final name =
            (_initialDisplayName != null &&
                _initialDisplayName.trim().isNotEmpty)
            ? _initialDisplayName.trim()
            : (currentUser?.name.trim().isNotEmpty == true
                  ? currentUser!.name.trim()
                  : 'Coach');
        _coachId = await _ensureCoachProfile(
          profileId: profileId,
          displayName: name,
          city: currentUser?.city,
        );
      }
      final raw = await _preferences.getString(_draftKey);
      if (raw != null && raw.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(raw) as Map<String, dynamic>;
          final restored = CoachOnboardingDraft.fromJson(decoded);
          _draft = restored.certifications.isEmpty
              ? restored.copyWith(certifications: [DraftCertification()])
              : restored;
          _draftRestored = true;
          _draftSaveStatus = DraftSaveStatus.saved;
        } catch (_) {
          // Si el borrador local estuviera corrupto, iniciamos limpio.
        }
      }
      if (!_draftRestored) {
        final existing = _coachId.isNotEmpty
            ? await _getCoachProfile(_coachId)
            : null;
        final resolvedName =
            (_initialDisplayName != null &&
                _initialDisplayName.trim().isNotEmpty)
            ? _initialDisplayName.trim()
            : (currentUser?.name.trim().isNotEmpty == true
                  ? currentUser!.name.trim()
                  : existing?.publicName ?? '');
        if (resolvedName.isNotEmpty) {
          _draft = _draft.copyWith(
            publicName: resolvedName,
            city: currentUser?.city ?? existing?.city ?? '',
          );
        }
      }
    } catch (_) {
      _errorMessage = 'No pudimos cargar tu borrador. Intenta de nuevo.';
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  /// Serializa escrituras de borrador por `profileId` y refleja el estado real.
  Future<bool> _persistDraft() {
    _persistSeq++;
    _queuedPayload = jsonEncode(_draft.toJson());
    _draftSaveStatus = DraftSaveStatus.saving;
    if (_inFlightPersist != null) {
      return _inFlightPersist!.then(
        (_) => _draftSaveStatus == DraftSaveStatus.saved,
      );
    }
    final completer = Completer<bool>();
    _inFlightPersist = _drainPersistQueue(completer);
    return completer.future;
  }

  Future<void> _drainPersistQueue(Completer<bool> firstCompleter) async {
    var lastSucceeded = true;
    try {
      while (_queuedPayload != null) {
        final payload = _queuedPayload!;
        _queuedPayload = null;
        final seq = _persistSeq;
        try {
          await _preferences.setString(_draftKey, payload);
          lastSucceeded = true;
          if (!_disposed && seq == _persistSeq && _queuedPayload == null) {
            _draftSaveStatus = DraftSaveStatus.saved;
            _safeNotify();
          }
        } catch (_) {
          lastSucceeded = false;
          if (!_disposed && seq == _persistSeq && _queuedPayload == null) {
            _draftSaveStatus = DraftSaveStatus.error;
            _safeNotify();
          }
        }
      }
    } finally {
      _inFlightPersist = null;
      if (!firstCompleter.isCompleted) {
        firstCompleter.complete(lastSucceeded);
      }
    }
  }

  /// Espera a que terminen las escrituras serializadas pendientes (útil en tests).
  Future<void> flushPendingDraft() => _inFlightPersist ?? Future<void>.value();

  void updateIdentity({
    String? publicName,
    String? city,
    String? experienceYears,
  }) {
    _draft = _draft.copyWith(
      publicName: publicName,
      city: city,
      experienceYears: experienceYears,
    );
    _stepValidationError = null;
    _persistDraft();
    _safeNotify();
  }

  void toggleSpecialty(String specialty) {
    final next = List<String>.of(_draft.specialties);
    if (next.contains(specialty)) {
      next.remove(specialty);
    } else if (next.length < CoachProfile.maxSpecialties) {
      next.add(specialty);
    }
    _draft = _draft.copyWith(specialties: next);
    _stepValidationError = null;
    _persistDraft();
    _safeNotify();
  }

  void updateBio(String bio) {
    final clipped = bio.length > CoachProfile.maxBioLength
        ? bio.substring(0, CoachProfile.maxBioLength)
        : bio;
    _draft = _draft.copyWith(bio: clipped);
    _stepValidationError = null;
    _persistDraft();
    _safeNotify();
  }

  void addCertification() {
    final next = [..._draft.certifications, DraftCertification()];
    _draft = _draft.copyWith(certifications: next);
    _persistDraft();
    _safeNotify();
  }

  void removeCertification(int index) {
    if (index < 0 || index >= _draft.certifications.length) return;
    final next = List<DraftCertification>.of(_draft.certifications)
      ..removeAt(index);
    _draft = _draft.copyWith(
      certifications: next.isEmpty ? [DraftCertification()] : next,
    );
    _persistDraft();
    _safeNotify();
  }

  void updateCertification(
    int index, {
    String? name,
    String? institution,
    String? year,
  }) {
    if (index < 0 || index >= _draft.certifications.length) return;
    final item = _draft.certifications[index];
    if (name != null) item.name = name;
    if (institution != null) item.institution = institution;
    if (year != null) item.year = year;
    _persistDraft();
    _safeNotify();
  }

  void toggleLanguage(String language) {
    final next = List<String>.of(_draft.languages);
    if (next.contains(language)) {
      next.remove(language);
    } else {
      next.add(language);
    }
    _draft = _draft.copyWith(languages: next);
    _stepValidationError = null;
    _persistDraft();
    _safeNotify();
  }

  void updateModalityAndRates({
    CoachModality? modality,
    String? zone,
    String? priceMin,
    String? priceMax,
  }) {
    _draft = _draft.copyWith(
      modality: modality,
      zone: zone,
      priceMin: priceMin,
      priceMax: priceMax,
    );
    _stepValidationError = null;
    _persistDraft();
    _safeNotify();
  }

  Future<bool> _runTrackedUpload(Future<bool> Function() task) {
    if (_isUploadingMedia || _isSaving) return Future.value(false);
    final future = task();
    final tracked = future.then<void>((_) {}, onError: (Object _) {});
    _activeUpload = tracked;
    return future.whenComplete(() {
      if (identical(_activeUpload, tracked)) {
        _activeUpload = null;
      }
    });
  }

  Future<bool> uploadAvatar(PickedMediaFile file) {
    return _runTrackedUpload(() async {
      _isUploadingMedia = true;
      _stepValidationError = null;
      _safeNotify();
      try {
        final res = await _mediaStorage.uploadMedia(
          ownerId: profileId,
          fileName: file.fileName,
          mediaType: MediaType.image,
          bytes: file.bytes,
          folder: 'avatars',
        );
        _draft = _draft.copyWith(avatarUrl: res.url);
        await _persistDraft();
        return true;
      } catch (_) {
        _stepValidationError = 'No pudimos subir tu foto de perfil.';
        return false;
      } finally {
        _isUploadingMedia = false;
        _safeNotify();
      }
    });
  }

  Future<bool> addGalleryPhoto(PickedMediaFile file) {
    if (_draft.gallery.length >= CoachProfile.maxGalleryPhotos) {
      _stepValidationError =
          'Puedes subir hasta ${CoachProfile.maxGalleryPhotos} fotos.';
      _safeNotify();
      return Future.value(false);
    }
    return _runTrackedUpload(() async {
      _isUploadingMedia = true;
      _stepValidationError = null;
      _safeNotify();
      try {
        final res = await _mediaStorage.uploadMedia(
          ownerId: profileId,
          fileName: file.fileName,
          mediaType: MediaType.image,
          bytes: file.bytes,
          folder: 'coach-gallery',
        );
        _draft = _draft.copyWith(gallery: [..._draft.gallery, res.url]);
        await _persistDraft();
        return true;
      } catch (_) {
        _stepValidationError = 'No pudimos subir la foto. Intenta nuevamente.';
        return false;
      } finally {
        _isUploadingMedia = false;
        _safeNotify();
      }
    });
  }

  void removeGalleryPhoto(int index) {
    if (index < 0 || index >= _draft.gallery.length) return;
    final next = List<String>.of(_draft.gallery)..removeAt(index);
    _draft = _draft.copyWith(gallery: next);
    _persistDraft();
    _safeNotify();
  }

  Future<bool> uploadShortVideo(PickedMediaFile file) {
    return _runTrackedUpload(() async {
      _isUploadingMedia = true;
      _stepValidationError = null;
      _safeNotify();
      try {
        final res = await _mediaStorage.uploadMedia(
          ownerId: profileId,
          fileName: file.fileName,
          mediaType: MediaType.video,
          bytes: file.bytes,
          folder: 'coach-gallery',
        );
        _draft = _draft.copyWith(shortVideoUrl: res.url);
        await _persistDraft();
        return true;
      } catch (_) {
        _stepValidationError = 'No pudimos subir el video corto.';
        return false;
      } finally {
        _isUploadingMedia = false;
        _safeNotify();
      }
    });
  }

  void removeShortVideo() {
    _draft = _draft.copyWith(clearShortVideo: true);
    _persistDraft();
    _safeNotify();
  }

  String? validateCurrentStep() {
    switch (_draft.step) {
      case 1:
        if (_draft.publicName.trim().isEmpty) {
          return 'Escribe tu nombre público para continuar.';
        }
        if (_draft.city.trim().isEmpty) {
          return 'Indica tu ciudad.';
        }
        final exp = int.tryParse(_draft.experienceYears.trim());
        if (exp == null || exp <= 0) {
          return 'Indica tus años de experiencia (mayor a 0).';
        }
        return null;
      case 2:
        if (_draft.specialties.isEmpty) {
          return 'Elige al menos una especialidad (máximo 5).';
        }
        return null;
      case 3:
        if (_draft.bio.trim().isEmpty) {
          return 'Escribe una breve bio de hasta 300 caracteres.';
        }
        if (_draft.languages.isEmpty) {
          return 'Selecciona al menos un idioma.';
        }
        return null;
      case 4:
        final pMin = double.tryParse(_draft.priceMin.trim());
        final pMax = double.tryParse(_draft.priceMax.trim());
        if (pMin != null && pMin < 0) {
          return 'El precio mínimo no puede ser negativo.';
        }
        if (pMin != null && pMax != null && pMax < pMin) {
          return 'El precio máximo debe ser mayor o igual al mínimo.';
        }
        return null;
      case 5:
        if (!isEligibleForFeed) {
          return 'Tu perfil necesita pasos 1–3 completos y al menos 3 fotos para publicarse en el feed.';
        }
        return null;
      default:
        return null;
    }
  }

  bool nextStep() {
    final err = validateCurrentStep();
    if (err != null) {
      _stepValidationError = err;
      _safeNotify();
      return false;
    }
    if (_draft.step < totalSteps) {
      _draft = _draft.copyWith(step: _draft.step + 1);
      _stepValidationError = null;
      _persistDraft();
      _safeNotify();
      return true;
    }
    return false;
  }

  bool previousStep() {
    if (_draft.step > 1) {
      _draft = _draft.copyWith(step: _draft.step - 1);
      _stepValidationError = null;
      _persistDraft();
      _safeNotify();
      return true;
    }
    return false;
  }

  /// Guarda el perfil y finaliza el onboarding.
  /// Si [publishNow] es `true`, exige pasos 1–3 completos y >=3 fotos, confirma
  /// perfil + sesión y solo entonces limpia el borrador.
  /// Si [publishNow] es `false` ("Terminar después"), espera cualquier subida
  /// activa, guarda la ficha oculta y conserva el borrador completo para poder
  /// reanudarlo desde el Panel.
  Future<bool> finish({required bool publishNow}) async {
    await _activeUpload;
    if (_isSaving) return false;
    if (publishNow) {
      final err = validateCurrentStep();
      if (err != null) {
        _stepValidationError = err;
        _safeNotify();
        return false;
      }
    }

    _isSaving = true;
    _stepValidationError = null;
    _safeNotify();

    try {
      await flushPendingDraft();
      final snapshot = buildProfileSnapshot(
        visible: publishNow && isEligibleForFeed,
      );
      await _updateCoachProfile(snapshot);
      if (!publishNow) {
        await _persistDraft();
      }
      await _authRepository.markOnboardingCompleted();
      if (publishNow) {
        try {
          await _preferences.remove(_draftKey);
          await _preferences.remove(PrefKeys.coachOnboardingDraft);
        } catch (_) {
          // La ficha y la sesión ya se confirmaron; limpieza local best-effort.
        }
      }
      try {
        await _analyticsService.track(
          name: AnalyticsEventName.onboardingCompleted,
          userId: profileId,
          properties: {
            'role': 'coach',
            'published': publishNow && isEligibleForFeed,
            'photosCount': _draft.gallery.length,
          },
        );
      } catch (_) {}
      return true;
    } catch (_) {
      _stepValidationError =
          'No pudimos guardar tu perfil. Verifica los datos e intenta de nuevo.';
      return false;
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
    super.dispose();
  }
}
