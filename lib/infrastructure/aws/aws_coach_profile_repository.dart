import 'dart:convert';

import '../../domain/models/coach_profile.dart';
import '../../domain/repositories/coach_profile_repository.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';
import 'realtime_transport.dart';

class AwsCoachProfileRepository implements CoachProfileRepository {
  AwsCoachProfileRepository(
    this._api, {
    RealtimeTransport realtime = const PollingRealtimeTransport(),
    this.listPollInterval = const Duration(seconds: 15),
  }) : _realtime = realtime;

  final AwsApiClient _api;
  final RealtimeTransport _realtime;
  final Duration listPollInterval;

  @override
  Future<String?> getCoachIdForProfile(String profileId) async {
    await requireAwsActor(_api, profileId);
    return awsNullable(
      await _api.call('coach-profile', 'getCoachIdForProfile', {
        'profileId': profileId,
      }),
      awsString,
    );
  }

  @override
  Future<String> ensureCoachProfile({
    required String profileId,
    required String displayName,
    String? city,
  }) async {
    await requireAwsActor(_api, profileId);
    if (displayName.trim().isEmpty) throw ArgumentError('Nombre obligatorio');
    return awsString(
      await _api.call('coach-profile', 'ensureCoachProfile', {
        'profileId': profileId,
        'displayName': displayName.trim(),
        'city': city?.trim(),
      }),
    );
  }

  @override
  Future<CoachProfile?> getCoachProfile(String coachId) async {
    return awsNullable(
      await _api.call('coach-profile', 'getCoachProfile', {'coachId': coachId}),
      decodeCoachProfile,
    );
  }

  @override
  Future<CoachProfile> updateCoachProfile(CoachProfile profile) async {
    await requireAwsActor(_api, profile.profileId);
    if (profile.publicName.trim().isEmpty ||
        (profile.bio?.length ?? 0) > 300 ||
        profile.specialties.length > 5 ||
        profile.gallery.length > 6 ||
        profile.experienceYears < 0 ||
        (profile.startingPrice != null &&
            (!profile.startingPrice!.isFinite || profile.startingPrice! < 0))) {
      throw ArgumentError('Perfil inválido');
    }
    return decodeCoachProfile(
      await _api.call('coach-profile', 'updateCoachProfile', {
        'profile': encodeCoachProfile(profile),
      }),
    );
  }

  @override
  Future<CoachProfile> reorderGallery({
    required String coachId,
    required List<String> orderedUrls,
  }) async {
    if (orderedUrls.length > 6) throw ArgumentError('Máximo seis fotos');
    return decodeCoachProfile(
      await _api.call('coach-profile', 'reorderGallery', {
        'coachId': coachId,
        'orderedUrls': orderedUrls,
      }),
    );
  }

  @override
  Future<CoachProfile> setVisibility({
    required String coachId,
    required bool visible,
  }) async {
    return decodeCoachProfile(
      await _api.call('coach-profile', 'setVisibility', {
        'coachId': coachId,
        'visible': visible,
      }),
    );
  }

  @override
  Future<CoachProfile> setPaused({
    required String coachId,
    required bool isPaused,
  }) async {
    return decodeCoachProfile(
      await _api.call('coach-profile', 'setPaused', {
        'coachId': coachId,
        'isPaused': isPaused,
      }),
    );
  }

  @override
  Future<CoachProfileCompletion> getProfileCompletion(String coachId) async {
    return decodeCoachProfileCompletion(
      await _api.call('coach-profile', 'getProfileCompletion', {
        'coachId': coachId,
      }),
    );
  }

  @override
  Future<CoachProfile> submitVerification({
    required String coachId,
    required String idDocumentUrl,
    required String certificationDocumentUrl,
  }) async {
    final actor = await requireAwsActor(_api);
    validateAwsMediaReference(idDocumentUrl, 'verification-docs', actor);
    validateAwsMediaReference(
      certificationDocumentUrl,
      'verification-docs',
      actor,
    );
    return decodeCoachProfile(
      await _api.call('coach-profile', 'submitVerification', {
        'coachId': coachId,
        'idDocumentUrl': idDocumentUrl,
        'certificationDocumentUrl': certificationDocumentUrl,
      }),
    );
  }

  @override
  Future<void> deleteCoachProfile(String coachId) async {
    await requireAwsActor(_api);
    await _api.call('coach-profile', 'deleteCoachProfile', {
      'coachId': coachId,
    });
  }

  @override
  Stream<String> get onProfileChanged async* {
    final actor = await _api.currentUserId;
    if (actor == null) return;
    String? previousId;
    String? previousSnapshot;
    await for (final (id, snapshot) in _realtime.watch(() async {
      if (await _api.currentUserId != actor) return (null, null);
      final id = await getCoachIdForProfile(actor);
      final data = id == null
          ? null
          : await _api.call('coach-profile', 'getCoachProfile', {
              'coachId': id,
            });
      return (id, jsonEncode(data));
    }, interval: listPollInterval)) {
      if (snapshot == null) return;
      final changedId = id ?? previousId;
      final changed = previousSnapshot != null && previousSnapshot != snapshot;
      previousId = id;
      previousSnapshot = snapshot;
      if (changed && changedId != null) yield changedId;
    }
  }
}
