import 'coach.dart';

/// Resultado de completitud del perfil del coach (§6.2, §8.1).
class CoachProfileCompletion {
  final int percentage; // 0..100
  final List<String> pendingItems;

  /// Verdadero solo si completó los pasos 1–3 y tiene al menos 3 fotos.
  final bool isEligibleForFeed;

  const CoachProfileCompletion({
    required this.percentage,
    required this.pendingItems,
    required this.isEligibleForFeed,
  });
}

/// Ficha editable del perfil del coach (§6.2, §8.4, §10).
class CoachProfile {
  static const int maxBioLength = 300;
  static const int maxSpecialties = 5;
  static const int minGalleryPhotosForFeed = 3;
  static const int maxGalleryPhotos = 6;

  final String coachId; // coaches.id
  final String profileId; // coaches.profile_id
  final String publicName;
  final String? avatarUrl;
  final String? bio; // máx. 300 caracteres
  final int experienceYears;
  final List<String> specialties; // máx. 5
  final List<CoachCertification> certifications;
  final List<String> languages;
  final CoachModality modality;
  final String? city;
  final String? zone; // ubicación aproximada
  final String? schedule;
  final double? startingPrice;
  final String? currencyCode;
  final List<String> gallery; // ordenada; índice 0 es portada
  final String? shortVideoUrl; // máx. 30 s
  final bool visible;
  final bool isPaused;
  final bool openMessages;
  final VerificationStatus verificationStatus;

  const CoachProfile({
    required this.coachId,
    required this.profileId,
    required this.publicName,
    this.avatarUrl,
    this.bio,
    this.experienceYears = 0,
    this.specialties = const [],
    this.certifications = const [],
    this.languages = const ['Español'],
    this.modality = CoachModality.inPerson,
    this.city,
    this.zone,
    this.schedule,
    this.startingPrice,
    this.currencyCode = 'BOB',
    this.gallery = const [],
    this.shortVideoUrl,
    this.visible = true,
    this.isPaused = false,
    this.openMessages = false,
    this.verificationStatus = VerificationStatus.notSubmitted,
  });

  /// Primera foto de la galería (portada de la tarjeta de swipe).
  String? get coverPhotoUrl => gallery.isEmpty ? avatarUrl : gallery.first;

  /// Calcula el porcentaje de completitud, los pendientes y la elegibilidad
  /// para aparecer en el feed (§6.2: pasos 1–3 completos + ≥3 fotos).
  CoachProfileCompletion computeCompletion() {
    final pending = <String>[];

    // Paso 1: Identidad (nombre público, ciudad, experiencia > 0 o definida)
    final hasIdentity =
        publicName.trim().isNotEmpty &&
        (city?.trim().isNotEmpty ?? false) &&
        experienceYears > 0;
    if (!hasIdentity) {
      pending.add('Completa tu nombre, ciudad y años de experiencia');
    }

    // Paso 2: Especialidades (1..5)
    final hasSpecialties =
        specialties.isNotEmpty && specialties.length <= maxSpecialties;
    if (!hasSpecialties) {
      pending.add('Selecciona al menos una especialidad');
    }

    // Paso 3: Bio (≤300) y credenciales/idiomas
    final trimmedBio = bio?.trim() ?? '';
    final hasBio = trimmedBio.isNotEmpty && trimmedBio.length <= maxBioLength;
    if (!hasBio) {
      pending.add('Agrega una bio de hasta 300 caracteres');
    }
    final hasLanguages = languages.isNotEmpty;
    if (!hasLanguages) {
      pending.add('Indica al menos un idioma');
    }
    final hasCertifications = certifications.isNotEmpty;
    if (!hasCertifications) {
      pending.add('Agrega una certificación');
    }

    // Paso 4: Modalidad, zona (si no es solo online) y tarifa
    final needsZone = modality != CoachModality.online;
    final hasLocationAndRate =
        (!needsZone || (zone?.trim().isNotEmpty ?? false)) &&
        startingPrice != null &&
        startingPrice! > 0;
    if (!hasLocationAndRate) {
      pending.add('Completa modalidad, zona y precio de referencia');
    }

    // Paso 5: Galería (mínimo 3 fotos para aparecer en el feed)
    final missingPhotos = minGalleryPhotosForFeed - gallery.length;
    final hasEnoughPhotos = missingPhotos <= 0;
    if (!hasEnoughPhotos) {
      final plural = missingPhotos == 1 ? 'foto más' : 'fotos más';
      pending.add('Sube $missingPhotos $plural');
    }

    // Ponderación sobre 6 bloques clave (pasos 1–5 + certificaciones)
    var completedWeight = 0;
    if (hasIdentity) completedWeight += 20;
    if (hasSpecialties) completedWeight += 15;
    if (hasBio && hasLanguages) completedWeight += 20;
    if (hasCertifications) completedWeight += 10;
    if (hasLocationAndRate) completedWeight += 15;
    if (hasEnoughPhotos) {
      completedWeight += 20;
    } else if (gallery.isNotEmpty) {
      completedWeight += (gallery.length * 6).clamp(0, 18);
    }

    final steps1To3Complete =
        hasIdentity && hasSpecialties && hasBio && hasLanguages;
    final eligible = steps1To3Complete && hasEnoughPhotos;

    return CoachProfileCompletion(
      percentage: completedWeight.clamp(0, 100),
      pendingItems: List.unmodifiable(pending),
      isEligibleForFeed: eligible,
    );
  }

  /// Verdadero cuando el perfil cumple los requisitos y está activo/visible.
  bool get isLiveInFeed =>
      visible && !isPaused && computeCompletion().isEligibleForFeed;

  CoachProfile copyWith({
    String? publicName,
    String? avatarUrl,
    String? bio,
    int? experienceYears,
    List<String>? specialties,
    List<CoachCertification>? certifications,
    List<String>? languages,
    CoachModality? modality,
    String? city,
    String? zone,
    String? schedule,
    double? startingPrice,
    String? currencyCode,
    List<String>? gallery,
    String? shortVideoUrl,
    bool? visible,
    bool? isPaused,
    bool? openMessages,
    VerificationStatus? verificationStatus,
  }) {
    return CoachProfile(
      coachId: coachId,
      profileId: profileId,
      publicName: publicName ?? this.publicName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bio: bio ?? this.bio,
      experienceYears: experienceYears ?? this.experienceYears,
      specialties: specialties ?? this.specialties,
      certifications: certifications ?? this.certifications,
      languages: languages ?? this.languages,
      modality: modality ?? this.modality,
      city: city ?? this.city,
      zone: zone ?? this.zone,
      schedule: schedule ?? this.schedule,
      startingPrice: startingPrice ?? this.startingPrice,
      currencyCode: currencyCode ?? this.currencyCode,
      gallery: gallery ?? this.gallery,
      shortVideoUrl: shortVideoUrl ?? this.shortVideoUrl,
      visible: visible ?? this.visible,
      isPaused: isPaused ?? this.isPaused,
      openMessages: openMessages ?? this.openMessages,
      verificationStatus: verificationStatus ?? this.verificationStatus,
    );
  }
}
