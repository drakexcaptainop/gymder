/// Estado del permiso de App Tracking Transparency (ATT) en iOS (§11, App Store).
enum TrackingAuthorizationStatus {
  notDetermined,
  authorized,
  denied,
  restricted,
}

abstract interface class TrackingTransparencyService {
  Future<TrackingAuthorizationStatus> authorizationStatus({
    bool requestIfUndetermined = false,
  });
}

/// Registro de consentimientos de privacidad y publicidad personalizada (§11).
class UserConsent {
  final String userId;
  final bool dataProcessingAccepted;
  final bool personalizedAdsAccepted;
  final TrackingAuthorizationStatus trackingStatus;
  final String policyVersion;
  final DateTime updatedAt;

  const UserConsent({
    required this.userId,
    required this.dataProcessingAccepted,
    required this.personalizedAdsAccepted,
    required this.trackingStatus,
    required this.policyVersion,
    required this.updatedAt,
  });

  /// La publicidad personalizada solo puede activarse si el usuario aceptó el
  /// consentimiento en la app Y autorizó ATT en el sistema operativo.
  bool get canServePersonalizedAds =>
      personalizedAdsAccepted &&
      trackingStatus == TrackingAuthorizationStatus.authorized;

  UserConsent copyWith({
    bool? dataProcessingAccepted,
    bool? personalizedAdsAccepted,
    TrackingAuthorizationStatus? trackingStatus,
    String? policyVersion,
    DateTime? updatedAt,
  }) {
    return UserConsent(
      userId: userId,
      dataProcessingAccepted:
          dataProcessingAccepted ?? this.dataProcessingAccepted,
      personalizedAdsAccepted:
          personalizedAdsAccepted ?? this.personalizedAdsAccepted,
      trackingStatus: trackingStatus ?? this.trackingStatus,
      policyVersion: policyVersion ?? this.policyVersion,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Puerto de consentimiento de datos y publicidad personalizada (§11).
/// Supabase: tabla `user_consents` (SELECT, UPSERT por `user_id`) sincronizada
/// con el estado de ATT (`NSUserTrackingUsageDescription`) en iOS.
abstract class ConsentService {
  Future<UserConsent> getConsent(String userId);

  Future<UserConsent> updateConsent({
    required String userId,
    bool? dataProcessingAccepted,
    bool? personalizedAdsAccepted,
    TrackingAuthorizationStatus? trackingStatus,
    String? policyVersion,
  });

  Future<bool> canShowPersonalizedAds(String userId);

  /// Limpia el consentimiento local tras eliminar la cuenta. En el servidor,
  /// los registros se eliminan con la cuenta en la misma operación.
  Future<void> clearConsent(String userId);
}
