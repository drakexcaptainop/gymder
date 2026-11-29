import '../../domain/models/ad.dart';
import '../../domain/repositories/ad_repository.dart';

typedef PersonalizedAdInventory = Future<List<Ad>> Function(String studentId);

/// Anuncios vigentes para mostrar en la app.
class GetActiveAds {
  final AdRepository _repository;
  final PersonalizedAdInventory? _personalized;

  const GetActiveAds(this._repository, {PersonalizedAdInventory? personalized})
    : _personalized = personalized;

  Future<List<Ad>> call({String? authorizedProfileId}) {
    if (authorizedProfileId != null && _personalized != null) {
      return _personalized(authorizedProfileId);
    }
    return _repository.getActiveAds();
  }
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
