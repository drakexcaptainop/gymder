import '../../domain/services/consent_service.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';

class AwsConsentService implements ConsentService {
  AwsConsentService(this._api, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AwsApiClient _api;
  final DateTime Function() _clock;

  @override
  Future<UserConsent> getConsent(String userId) async {
    await requireAwsActor(_api, userId);
    final data = await _api.call('consent', 'getConsent', {'userId': userId});
    return awsNullable(data, decodeUserConsent) ??
        UserConsent(
          userId: userId,
          dataProcessingAccepted: false,
          personalizedAdsAccepted: false,
          trackingStatus: TrackingAuthorizationStatus.notDetermined,
          policyVersion: '',
          updatedAt: _clock().toUtc(),
        );
  }

  @override
  Future<UserConsent> updateConsent({
    required String userId,
    bool? dataProcessingAccepted,
    bool? personalizedAdsAccepted,
    TrackingAuthorizationStatus? trackingStatus,
    String? policyVersion,
  }) async {
    await requireAwsActor(_api, userId);
    return decodeUserConsent(
      await _api.call('consent', 'updateConsent', {
        'userId': userId,
        'dataProcessingAccepted': dataProcessingAccepted,
        'personalizedAdsAccepted': personalizedAdsAccepted,
        'trackingStatus': trackingStatus?.name,
        'policyVersion': policyVersion,
      }),
    );
  }

  @override
  Future<bool> canShowPersonalizedAds(String userId) async {
    await requireAwsActor(_api, userId);
    return awsBool(
      await _api.call('consent', 'canShowPersonalizedAds', {'userId': userId}),
    );
  }

  @override
  Future<void> clearConsent(String userId) async {
    await requireAwsActor(_api, userId);
    await _api.call('consent', 'clearConsent', {'userId': userId});
  }
}
