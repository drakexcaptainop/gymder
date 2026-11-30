import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/services/consent_service.dart';
import '../supabase_student_support.dart';

class SupabaseConsentService implements ConsentService {
  SupabaseConsentService(this._client, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final SupabaseClient _client;
  final DateTime Function() _clock;
  UserConsent _map(Map<String, dynamic> row) => UserConsent(
    userId: row['user_id'] as String,
    dataProcessingAccepted: row['data_processing_accepted'] as bool,
    personalizedAdsAccepted: row['personalized_ads_accepted'] as bool,
    trackingStatus: TrackingAuthorizationStatus.values.byName(
      row['tracking_status'] == 'not_determined'
          ? 'notDetermined'
          : row['tracking_status'] as String,
    ),
    policyVersion: row['policy_version'] as String,
    updatedAt: DateTime.parse(row['updated_at'] as String),
  );
  @override
  Future<UserConsent> getConsent(String userId) => studentGuard(() async {
    studentActor(_client, userId);
    final row = await _client
        .from('user_consents')
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    return row == null
        ? UserConsent(
            userId: userId,
            dataProcessingAccepted: false,
            personalizedAdsAccepted: false,
            trackingStatus: TrackingAuthorizationStatus.notDetermined,
            policyVersion: '',
            updatedAt: _clock().toUtc(),
          )
        : _map(row);
  });
  @override
  Future<UserConsent> updateConsent({
    required String userId,
    bool? dataProcessingAccepted,
    bool? personalizedAdsAccepted,
    TrackingAuthorizationStatus? trackingStatus,
    String? policyVersion,
  }) => studentGuard(() async {
    final old = await getConsent(userId);
    final status = trackingStatus ?? old.trackingStatus;
    final row = await _client
        .from('user_consents')
        .upsert({
          'user_id': userId,
          'data_processing_accepted':
              dataProcessingAccepted ?? old.dataProcessingAccepted,
          'personalized_ads_accepted':
              personalizedAdsAccepted ?? old.personalizedAdsAccepted,
          'tracking_status': status == TrackingAuthorizationStatus.notDetermined
              ? 'not_determined'
              : status.name,
          'policy_version': policyVersion ?? old.policyVersion,
        }, onConflict: 'user_id')
        .select()
        .single();
    return _map(row);
  });
  @override
  Future<bool> canShowPersonalizedAds(String userId) async =>
      (await getConsent(userId)).canServePersonalizedAds;
  @override
  Future<void> clearConsent(String userId) => studentGuard(() async {
    studentActor(_client, userId);
    await _client.from('user_consents').delete().eq('user_id', userId);
  });
}
