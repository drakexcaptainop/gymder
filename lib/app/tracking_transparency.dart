import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:flutter/foundation.dart';

import '../domain/services/consent_service.dart';

class IosTrackingTransparency implements TrackingTransparencyService {
  const IosTrackingTransparency();

  @override
  Future<TrackingAuthorizationStatus> authorizationStatus({
    bool requestIfUndetermined = false,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      return TrackingAuthorizationStatus.notDetermined;
    }
    var status = await AppTrackingTransparency.trackingAuthorizationStatus;
    if (status == TrackingStatus.notDetermined && requestIfUndetermined) {
      status = await AppTrackingTransparency.requestTrackingAuthorization();
    }
    return switch (status) {
      TrackingStatus.authorized => TrackingAuthorizationStatus.authorized,
      TrackingStatus.denied => TrackingAuthorizationStatus.denied,
      TrackingStatus.restricted => TrackingAuthorizationStatus.restricted,
      TrackingStatus.notSupported ||
      TrackingStatus.notDetermined => TrackingAuthorizationStatus.notDetermined,
    };
  }
}
