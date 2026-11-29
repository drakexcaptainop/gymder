import '../../domain/services/consent_service.dart';

class MockConsentService implements ConsentService {
  final DateTime Function() _clock;
  final Map<String, UserConsent> _consents = {};

  MockConsentService({DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  UserConsent _defaultFor(String userId) => UserConsent(
    userId: userId,
    dataProcessingAccepted: false,
    personalizedAdsAccepted: false,
    trackingStatus: TrackingAuthorizationStatus.notDetermined,
    policyVersion: '',
    updatedAt: _clock().toUtc(),
  );

  @override
  Future<UserConsent> getConsent(String userId) async {
    return _consents[userId] ?? _defaultFor(userId);
  }

  @override
  Future<UserConsent> updateConsent({
    required String userId,
    bool? dataProcessingAccepted,
    bool? personalizedAdsAccepted,
    TrackingAuthorizationStatus? trackingStatus,
    String? policyVersion,
  }) async {
    if (userId.trim().isEmpty) {
      throw ArgumentError('userId es obligatorio');
    }
    final current = _consents[userId] ?? _defaultFor(userId);
    final updated = current.copyWith(
      dataProcessingAccepted: dataProcessingAccepted,
      personalizedAdsAccepted: personalizedAdsAccepted,
      trackingStatus: trackingStatus,
      policyVersion: policyVersion,
      updatedAt: _clock().toUtc(),
    );
    _consents[userId] = updated;
    return updated;
  }

  @override
  Future<bool> canShowPersonalizedAds(String userId) async {
    final consent = await getConsent(userId);
    return consent.canServePersonalizedAds;
  }

  @override
  Future<void> clearConsent(String userId) async {
    _consents.remove(userId);
  }
}
