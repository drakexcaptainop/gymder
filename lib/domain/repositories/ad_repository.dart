import '../models/ad.dart';

/// Puerto de anuncios y seguimiento publicitario (§7.1, §10).
/// Supabase: tablas `ads` (SELECT vigentes) y `ad_events` (INSERT append-only).
abstract class AdRepository {
  /// Anuncios activos y dentro de su ventana de fechas.
  Future<List<Ad>> getActiveAds();

  /// Registra un evento publicitario (impresión, clic u omitido) con segundos
  /// vistos y posición en el feed opcionales (append-only).
  Future<void> trackEvent({
    required String adId,
    String? profileId,
    required AdEventType type,
    int? viewedSeconds,
    int? feedPosition,
  });
}
