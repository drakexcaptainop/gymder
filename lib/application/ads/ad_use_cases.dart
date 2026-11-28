import '../../domain/models/ad.dart';
import '../../domain/repositories/ad_repository.dart';

/// Anuncios vigentes para mostrar en la app.
class GetActiveAds {
  final AdRepository _repository;

  const GetActiveAds(this._repository);

  Future<List<Ad>> call() => _repository.getActiveAds();
}

/// Registra un evento publicitario: impresión, clic u omitido, con segundos
/// vistos y posición en el feed opcionales (§7.1, §10).
class TrackAdEvent {
  final AdRepository _repository;

  const TrackAdEvent(this._repository);

  Future<void> call({
    required String adId,
    String? profileId,
    required AdEventType type,
    int? viewedSeconds,
    int? feedPosition,
  }) => _repository.trackEvent(
    adId: adId,
    profileId: profileId,
    type: type,
    viewedSeconds: viewedSeconds,
    feedPosition: feedPosition,
  );
}
