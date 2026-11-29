import '../../domain/models/ad.dart';
import '../../domain/repositories/ad_repository.dart';
import '../../domain/services/ad_feed_inserter.dart';
import '../datasources/mock/mock_catalog_data.dart';

class MockAdRepository implements AdRepository {
  final DateTime Function() _clock;
  final List<Ad> _ads = List.of(kMockAds);
  final List<AdEvent> _events = List.of(kMockAdEvents);
  int _sequence = 100;

  MockAdRepository({DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  List<AdEvent> get trackedEvents => List.unmodifiable(_events);

  @override
  Future<List<Ad>> getActiveAds() async {
    await Future.delayed(const Duration(milliseconds: 50));
    final now = _clock().toUtc();
    return _ads.where((a) => a.isRunningAt(now)).toList();
  }

  @override
  Future<void> trackEvent({
    required String adId,
    String? profileId,
    required AdEventType type,
    int? viewedSeconds,
    int? feedPosition,
  }) async {
    if (viewedSeconds != null && viewedSeconds < 0) {
      throw ArgumentError('viewedSeconds no puede ser negativo');
    }
    final isKnownAd =
        _ads.any((a) => a.id == adId) ||
        adId == AdFeedInserter.defaultHouseAd.id;
    if (!isKnownAd) {
      throw StateError('Anuncio no encontrado');
    }
    _sequence++;
    _events.add(
      AdEvent(
        id: 'adevt_$_sequence',
        adId: adId,
        profileId: profileId,
        type: type,
        viewedSeconds: viewedSeconds,
        feedPosition: feedPosition,
        createdAt: _clock().toUtc(),
      ),
    );
  }
}
