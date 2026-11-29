import '../models/ad.dart';

/// Elemento heterogéneo de la pila de Descubrir (tarjeta de coach o anuncio).
sealed class FeedItem<T> {
  const FeedItem();
}

/// Tarjeta de coach dentro de la pila de Descubrir.
final class CoachFeedItem<T> extends FeedItem<T> {
  final T coach;
  final int coachIndex; // índice 1-based de coaches vistos

  const CoachFeedItem({required this.coach, required this.coachIndex});
}

/// Tarjeta publicitaria intercalada cada 7 coaches (§7.1).
final class AdFeedItem<T> extends FeedItem<T> {
  final Ad ad;

  /// Número de tarjetas de coach mostradas antes de este anuncio (7, 14, 21...).
  final int feedPosition;

  const AdFeedItem({required this.ad, required this.feedPosition});
}

/// Servicio puro e independiente de Flutter que intercala anuncios en el feed
/// siguiendo las reglas centrales de §7.1:
/// - 1 anuncio cada 7 tarjetas de coach vistas (coaches 1–7 -> anuncio -> 8–14 -> anuncio).
/// - Nunca en la primera posición de la sesión.
/// - Nunca dos anuncios seguidos.
/// - El contador cuenta únicamente coaches, no anuncios.
/// - Si no hay inventario activo, usa el anuncio de relleno (house ad).
/// - Si el usuario tiene `adFree == true`, no se insertan anuncios.
class AdFeedInserter {
  static const int coachesPerAd = 7;

  static const Ad defaultHouseAd = Ad(
    id: 'house-ad-its-gymtastic',
    advertiserName: 'Its Gymtastic',
    title: 'Invita a tu coach a la app',
    body:
        'Si tu coach aún no está aquí, compártele el enlace para que arme su perfil.',
    ctaLabel: 'Compartir enlace',
    destinationUrl: 'https://itsgymtastic.app/invitar',
    isActive: true,
    isHouseAd: true,
  );

  const AdFeedInserter();

  /// Construye la secuencia de tarjetas [FeedItem] intercalando anuncios cada
  /// [coachesPerAd] coaches.
  List<FeedItem<T>> buildFeed<T>({
    required List<T> coaches,
    required List<Ad> activeAds,
    int previouslySeenCoaches = 0,
    bool adFree = false,
    Ad? houseAd,
    DateTime? now,
  }) {
    if (coaches.isEmpty) return const [];

    final referenceTime = (now ?? DateTime.now()).toUtc();
    final runningAds = activeAds
        .where((ad) => ad.isRunningAt(referenceTime) && !ad.isHouseAd)
        .toList();
    final fallbackHouseAd =
        houseAd ??
        activeAds.cast<Ad?>().firstWhere(
          (ad) => ad != null && ad.isHouseAd && ad.isRunningAt(referenceTime),
          orElse: () => null,
        ) ??
        defaultHouseAd;

    final result = <FeedItem<T>>[];
    var seenCoaches = previouslySeenCoaches < 0 ? 0 : previouslySeenCoaches;
    var adSlotCounter = previouslySeenCoaches > 0
        ? previouslySeenCoaches ~/ coachesPerAd
        : 0;
    var lastWasAd = false;

    for (final coach in coaches) {
      seenCoaches++;
      result.add(CoachFeedItem<T>(coach: coach, coachIndex: seenCoaches));
      lastWasAd = false;

      if (!adFree &&
          !lastWasAd &&
          seenCoaches > 0 &&
          seenCoaches % coachesPerAd == 0) {
        final ad = runningAds.isNotEmpty
            ? runningAds[adSlotCounter % runningAds.length]
            : fallbackHouseAd;
        result.add(AdFeedItem<T>(ad: ad, feedPosition: seenCoaches));
        adSlotCounter++;
        lastWasAd = true;
      }
    }

    return result;
  }

  /// Indica si después de haber visto [totalCoachesSeen] coaches corresponde
  /// mostrar una tarjeta publicitaria (nunca en 0).
  bool shouldShowAdAfterCoach(int totalCoachesSeen, {bool adFree = false}) {
    if (adFree || totalCoachesSeen <= 0) return false;
    return totalCoachesSeen % coachesPerAd == 0;
  }

  /// Selecciona de forma determinista el anuncio correspondiente al slot actual
  /// o el house ad si no hay inventario activo.
  Ad pickAdForSlot({
    required int totalCoachesSeen,
    required List<Ad> activeAds,
    Ad? houseAd,
    DateTime? now,
  }) {
    final referenceTime = (now ?? DateTime.now()).toUtc();
    final runningAds = activeAds
        .where((ad) => ad.isRunningAt(referenceTime) && !ad.isHouseAd)
        .toList();
    if (runningAds.isEmpty) {
      return houseAd ??
          activeAds.cast<Ad?>().firstWhere(
            (ad) => ad != null && ad.isHouseAd && ad.isRunningAt(referenceTime),
            orElse: () => null,
          ) ??
          defaultHouseAd;
    }
    final slotIndex = ((totalCoachesSeen ~/ coachesPerAd) - 1).clamp(
      0,
      1 << 30,
    );
    return runningAds[slotIndex % runningAds.length];
  }
}
