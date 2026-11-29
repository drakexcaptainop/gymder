/// Tipo de evento publicitario (§7.1, §10): impresión, clic u omitido.
enum AdEventType { impression, click, skipped }

/// Tipo de recurso visual de un anuncio.
enum AdMediaType { image, video }

/// Anuncio (tabla ads).
class Ad {
  final String id;
  final String advertiserName;
  final String title;
  final String? body;
  final String ctaLabel;
  final String? imageUrl;
  final AdMediaType mediaType;
  final int? videoDurationSeconds;
  final String destinationUrl;
  final bool isActive; // ads.status == 'active'
  final bool isHouseAd; // anuncio de relleno cuando no hay inventario
  final DateTime? startsAt;
  final DateTime? endsAt;

  const Ad({
    required this.id,
    required this.advertiserName,
    required this.title,
    this.body,
    this.ctaLabel = 'Conocer más',
    this.imageUrl,
    this.mediaType = AdMediaType.image,
    this.videoDurationSeconds,
    required this.destinationUrl,
    this.isActive = true,
    this.isHouseAd = false,
    this.startsAt,
    this.endsAt,
  });

  /// Activo y dentro de su ventana de fechas (sin fecha = sin límite).
  bool isRunningAt(DateTime now) {
    if (!isActive) return false;
    if (startsAt != null && now.isBefore(startsAt!)) return false;
    if (endsAt != null && now.isAfter(endsAt!)) return false;
    return true;
  }
}

/// Evento sobre un anuncio (tabla ad_events, solo se agrega, nunca se edita).
class AdEvent {
  final String id;
  final String adId;
  final String? profileId; // null si el perfil fue borrado o es anónimo
  final AdEventType type;
  final int? viewedSeconds;
  final int? feedPosition;
  final DateTime createdAt;

  const AdEvent({
    required this.id,
    required this.adId,
    this.profileId,
    required this.type,
    this.viewedSeconds,
    this.feedPosition,
    required this.createdAt,
  });
}
