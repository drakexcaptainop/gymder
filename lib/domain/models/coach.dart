/// Modalidad de entrenamiento (coaches.modality en la migración).
enum CoachModality { online, inPerson, hybrid }

/// Estado del proceso de verificación del coach (§8.4).
enum VerificationStatus { notSubmitted, inReview, verified, rejected }

/// Certificación profesional de un coach (§6.2, §7.3, §8.4).
class CoachCertification {
  final String name;
  final String institution;
  final int year;

  const CoachCertification({
    required this.name,
    required this.institution,
    required this.year,
  });

  CoachCertification copyWith({String? name, String? institution, int? year}) {
    return CoachCertification(
      name: name ?? this.name,
      institution: institution ?? this.institution,
      year: year ?? this.year,
    );
  }
}

/// Entrenador. Une las tablas: coaches + profiles (nombre) + coach_media (fotos)
/// + reviews (rating y reviewsCount, que son derivados, no se guardan).
class Coach {
  final String id; // coaches.id
  final String profileId; // coaches.profile_id (el "senderId" de sus mensajes)
  final String name; // profiles.full_name
  final String? specialty; // coaches.specialty (compatibilidad previa)
  final List<String> specialties; // hasta 5 especialidades (§6.2)
  final String? bio;
  final int experienceYears;
  final List<CoachCertification> certifications;
  final List<String> languages;
  final String? city;
  final String? zone; // ubicación aproximada (nunca dirección exacta)
  final String? schedule; // horarios generales
  final CoachModality? modality;
  final double? distanceKm; // null si es solo online
  final double? startingPrice;
  final String? currencyCode; // 'BOB', 'USD'...
  final bool trialClassAvailable;
  final double? trialClassPrice;
  final bool isVerified;
  final VerificationStatus verificationStatus;
  final bool isAvailable; // coaches.status == 'active'
  final bool isPaused;
  final bool openMessages; // permite mensajes directos sin match previo
  final List<String> photos; // coach_media ordenado por sort_order (0 = portada)
  final String? shortVideoUrl; // video corto opcional (máx. 30 s)
  final double rating; // promedio de reviews (0 si no hay)
  final int reviewsCount;
  final double recentActivityScore; // 0.0..1.0 para compatibilidad (5%)
  final String? gender; // opcional para filtro (§7.2)

  const Coach({
    required this.id,
    required this.profileId,
    required this.name,
    this.specialty,
    this.specialties = const [],
    this.bio,
    this.experienceYears = 0,
    this.certifications = const [],
    this.languages = const ['Español'],
    this.city,
    this.zone,
    this.schedule,
    this.modality,
    this.distanceKm,
    this.startingPrice,
    this.currencyCode,
    this.trialClassAvailable = false,
    this.trialClassPrice,
    this.isVerified = false,
    this.verificationStatus = VerificationStatus.notSubmitted,
    this.isAvailable = true,
    this.isPaused = false,
    this.openMessages = false,
    this.photos = const [],
    this.shortVideoUrl,
    this.rating = 0,
    this.reviewsCount = 0,
    this.recentActivityScore = 1.0,
    this.gender,
  });

  /// Especialidades normalizadas: usa [specialties] si existen o cae a [specialty].
  List<String> get effectiveSpecialties {
    if (specialties.isNotEmpty) return specialties;
    final single = specialty?.trim();
    if (single == null || single.isEmpty) return const [];
    return [single];
  }

  /// Foto de portada de la tarjeta de swipe (primera de la galería).
  String? get coverPhoto => photos.isEmpty ? null : photos.first;

  Coach copyWith({
    String? id,
    String? profileId,
    String? name,
    String? specialty,
    List<String>? specialties,
    String? bio,
    int? experienceYears,
    List<CoachCertification>? certifications,
    List<String>? languages,
    String? city,
    String? zone,
    String? schedule,
    CoachModality? modality,
    double? distanceKm,
    double? startingPrice,
    String? currencyCode,
    bool? trialClassAvailable,
    double? trialClassPrice,
    bool? isVerified,
    VerificationStatus? verificationStatus,
    bool? isAvailable,
    bool? isPaused,
    bool? openMessages,
    List<String>? photos,
    String? shortVideoUrl,
    double? rating,
    int? reviewsCount,
    double? recentActivityScore,
    String? gender,
  }) {
    return Coach(
      id: id ?? this.id,
      profileId: profileId ?? this.profileId,
      name: name ?? this.name,
      specialty: specialty ?? this.specialty,
      specialties: specialties ?? this.specialties,
      bio: bio ?? this.bio,
      experienceYears: experienceYears ?? this.experienceYears,
      certifications: certifications ?? this.certifications,
      languages: languages ?? this.languages,
      city: city ?? this.city,
      zone: zone ?? this.zone,
      schedule: schedule ?? this.schedule,
      modality: modality ?? this.modality,
      distanceKm: distanceKm ?? this.distanceKm,
      startingPrice: startingPrice ?? this.startingPrice,
      currencyCode: currencyCode ?? this.currencyCode,
      trialClassAvailable: trialClassAvailable ?? this.trialClassAvailable,
      trialClassPrice: trialClassPrice ?? this.trialClassPrice,
      isVerified: isVerified ?? this.isVerified,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      isAvailable: isAvailable ?? this.isAvailable,
      isPaused: isPaused ?? this.isPaused,
      openMessages: openMessages ?? this.openMessages,
      photos: photos ?? this.photos,
      shortVideoUrl: shortVideoUrl ?? this.shortVideoUrl,
      rating: rating ?? this.rating,
      reviewsCount: reviewsCount ?? this.reviewsCount,
      recentActivityScore: recentActivityScore ?? this.recentActivityScore,
      gender: gender ?? this.gender,
    );
  }
}
