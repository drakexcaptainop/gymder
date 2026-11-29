import 'dart:async';

import '../../domain/models/coach.dart';
import '../../domain/models/coach_profile.dart';
import '../../domain/repositories/coach_profile_repository.dart';
import '../datasources/mock/mock_profiles_data.dart';
import 'mock_coach_repository.dart';

class MockCoachProfileRepository implements CoachProfileRepository {
  final MockCoachRepository _coachRepository;
  final Map<String, CoachProfile> _profiles;
  final StreamController<String> _changes = StreamController<String>.broadcast();

  MockCoachProfileRepository(this._coachRepository)
    : _profiles = {
        for (final profile in buildInitialMockCoachProfiles())
          profile.coachId: profile,
      };

  @override
  Stream<String> get onProfileChanged => _changes.stream;

  void _validate(CoachProfile profile) {
    if (profile.publicName.trim().isEmpty) {
      throw ArgumentError('El nombre público es obligatorio');
    }
    final bio = profile.bio?.trim();
    if (bio != null && bio.length > CoachProfile.maxBioLength) {
      throw ArgumentError(
        'La bio no puede superar ${CoachProfile.maxBioLength} caracteres',
      );
    }
    if (profile.experienceYears < 0) {
      throw ArgumentError('Los años de experiencia no pueden ser negativos');
    }
    if (profile.specialties.length > CoachProfile.maxSpecialties) {
      throw ArgumentError(
        'Máximo ${CoachProfile.maxSpecialties} especialidades',
      );
    }
    if (profile.gallery.length > CoachProfile.maxGalleryPhotos) {
      throw ArgumentError(
        'Máximo ${CoachProfile.maxGalleryPhotos} fotos en la galería',
      );
    }
  }

  void _syncToCoachRepository(CoachProfile profile) {
    final existing = _coachRepository.findRawById(profile.coachId);
    final updatedCoach =
        (existing ??
                Coach(
                  id: profile.coachId,
                  profileId: profile.profileId,
                  name: profile.publicName,
                ))
            .copyWith(
              name: profile.publicName,
              specialty: profile.specialties.isEmpty
                  ? null
                  : profile.specialties.join(', '),
              specialties: List.unmodifiable(profile.specialties),
              bio: profile.bio,
              experienceYears: profile.experienceYears,
              certifications: List.unmodifiable(profile.certifications),
              languages: List.unmodifiable(profile.languages),
              city: profile.city,
              zone: profile.zone,
              schedule: profile.schedule,
              modality: profile.modality,
              startingPrice: profile.startingPrice,
              currencyCode: profile.currencyCode,
              photos: List.unmodifiable(profile.gallery),
              shortVideoUrl: profile.shortVideoUrl,
              // Regla §6.2: no entra al feed hasta completar pasos 1–3 y tener >=3 fotos.
              isAvailable: profile.isLiveInFeed,
              isPaused: profile.isPaused,
              openMessages: profile.openMessages,
              isVerified:
                  profile.verificationStatus == VerificationStatus.verified,
              verificationStatus: profile.verificationStatus,
            );
    _coachRepository.upsertCoach(updatedCoach);
    _changes.add(profile.coachId);
  }

  @override
  Future<String?> getCoachIdForProfile(String profileId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final trimmed = profileId.trim();
    if (trimmed.isEmpty) return null;
    for (final profile in _profiles.values) {
      if (profile.profileId == trimmed) return profile.coachId;
    }
    return null;
  }

  @override
  Future<String> ensureCoachProfile({
    required String profileId,
    required String displayName,
    String? city,
  }) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final trimmedProfileId = profileId.trim();
    if (trimmedProfileId.isEmpty) {
      throw ArgumentError('profileId es obligatorio');
    }
    for (final profile in _profiles.values) {
      if (profile.profileId == trimmedProfileId) return profile.coachId;
    }

    final coachId = 'coach_$trimmedProfileId';
    final cleanName = displayName.trim().isEmpty ? 'Coach' : displayName.trim();
    final cleanCity = city?.trim();
    final created = CoachProfile(
      coachId: coachId,
      profileId: trimmedProfileId,
      publicName: cleanName,
      city: (cleanCity == null || cleanCity.isEmpty) ? null : cleanCity,
      visible: false,
    );
    _profiles[coachId] = created;
    _syncToCoachRepository(created);
    return coachId;
  }

  @override
  Future<CoachProfile?> getCoachProfile(String coachId) async {
    await Future.delayed(const Duration(milliseconds: 40));
    return _profiles[coachId];
  }

  @override
  Future<CoachProfile> updateCoachProfile(CoachProfile profile) async {
    await Future.delayed(const Duration(milliseconds: 50));
    _validate(profile);

    final normalized = profile.copyWith(
      publicName: profile.publicName.trim(),
      bio: profile.bio?.trim(),
      city: profile.city?.trim(),
      zone: profile.zone?.trim(),
      schedule: profile.schedule?.trim(),
      specialties: List.unmodifiable(
        profile.specialties.map((s) => s.trim()).where((s) => s.isNotEmpty),
      ),
      languages: List.unmodifiable(
        profile.languages.map((l) => l.trim()).where((l) => l.isNotEmpty),
      ),
      gallery: List.unmodifiable(profile.gallery),
    );
    _profiles[normalized.coachId] = normalized;
    _syncToCoachRepository(normalized);
    return normalized;
  }

  @override
  Future<CoachProfile> reorderGallery({
    required String coachId,
    required List<String> orderedUrls,
  }) async {
    final current = _profiles[coachId];
    if (current == null) throw StateError('Perfil de coach no encontrado');
    if (orderedUrls.length > CoachProfile.maxGalleryPhotos) {
      throw ArgumentError(
        'Máximo ${CoachProfile.maxGalleryPhotos} fotos en la galería',
      );
    }
    final updated = current.copyWith(
      gallery: List.unmodifiable(orderedUrls),
      avatarUrl: orderedUrls.isNotEmpty ? orderedUrls.first : current.avatarUrl,
    );
    _profiles[coachId] = updated;
    _syncToCoachRepository(updated);
    return updated;
  }

  @override
  Future<CoachProfile> setVisibility({
    required String coachId,
    required bool visible,
  }) async {
    final current = _profiles[coachId];
    if (current == null) throw StateError('Perfil de coach no encontrado');
    final updated = current.copyWith(visible: visible);
    _profiles[coachId] = updated;
    _syncToCoachRepository(updated);
    return updated;
  }

  @override
  Future<CoachProfile> setPaused({
    required String coachId,
    required bool isPaused,
  }) async {
    final current = _profiles[coachId];
    if (current == null) throw StateError('Perfil de coach no encontrado');
    final updated = current.copyWith(isPaused: isPaused);
    _profiles[coachId] = updated;
    _syncToCoachRepository(updated);
    return updated;
  }

  @override
  Future<CoachProfileCompletion> getProfileCompletion(String coachId) async {
    final current = _profiles[coachId];
    if (current == null) throw StateError('Perfil de coach no encontrado');
    return current.computeCompletion();
  }

  @override
  Future<CoachProfile> submitVerification({
    required String coachId,
    required String idDocumentUrl,
    required String certificationDocumentUrl,
  }) async {
    final current = _profiles[coachId];
    if (current == null) throw StateError('Perfil de coach no encontrado');
    if (idDocumentUrl.trim().isEmpty ||
        certificationDocumentUrl.trim().isEmpty) {
      throw ArgumentError(
        'Debes subir el documento de identidad y una certificación',
      );
    }
    final updated = current.copyWith(
      verificationStatus: VerificationStatus.inReview,
    );
    _profiles[coachId] = updated;
    _syncToCoachRepository(updated);
    return updated;
  }

  @override
  Future<void> deleteCoachProfile(String coachId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _profiles.remove(coachId);
    _coachRepository.removeCoach(coachId);
    _changes.add(coachId);
  }
}
