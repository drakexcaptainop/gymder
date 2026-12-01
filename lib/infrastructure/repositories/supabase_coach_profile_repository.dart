import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/coach.dart';
import '../../domain/models/coach_profile.dart';
import '../../domain/repositories/coach_profile_repository.dart';
import '../supabase_coach_support.dart';

class SupabaseCoachProfileRepository implements CoachProfileRepository {
  SupabaseCoachProfileRepository(this._client);
  final SupabaseClient _client;
  @override
  Stream<String> get onProfileChanged {
    late StreamController<String> controller;
    RealtimeChannel? channel;
    var closed = false;
    var refreshing = false;
    var refreshPending = false;
    var initialized = false;
    var version = 0;
    var snapshot = <String, String?>{};

    Future<void> refresh() async {
      refreshPending = true;
      if (refreshing) return;
      refreshing = true;
      try {
        while (refreshPending && !closed) {
          refreshPending = false;
          final before = version;
          final next = <String, String?>{};
          var offset = 0;
          while (true) {
            final page = await _client
                .from('coaches')
                .select('id,updated_at')
                .order('id', ascending: true)
                .range(offset, offset + 999);
            for (final row in page) {
              next[row['id'] as String] = row['updated_at'] as String?;
            }
            if (page.length < 1000) break;
            offset += page.length;
          }
          if (closed) return;
          if (before != version) {
            refreshPending = true;
            continue;
          }
          if (initialized) {
            for (final id in {...snapshot.keys, ...next.keys}) {
              if (!snapshot.containsKey(id) ||
                  !next.containsKey(id) ||
                  snapshot[id] != next[id]) {
                controller.add(id);
              }
            }
          }
          snapshot = next;
          initialized = true;
        }
      } catch (error, stack) {
        if (!closed) controller.addError(error, stack);
      } finally {
        refreshing = false;
      }
    }

    controller = StreamController<String>(
      onListen: () {
        channel =
            _client.channel(
                'coach-profile-changes-${identityHashCode(controller)}',
              )
              ..onPostgresChanges(
                event: PostgresChangeEvent.all,
                schema: 'public',
                table: 'coaches',
                callback: (payload) {
                  final record = payload.eventType == PostgresChangeEvent.delete
                      ? payload.oldRecord
                      : payload.newRecord;
                  final id = record['id'];
                  if (closed || id is! String) return;
                  version++;
                  if (payload.eventType == PostgresChangeEvent.delete) {
                    snapshot.remove(id);
                  } else {
                    snapshot[id] = record['updated_at'] as String?;
                  }
                  controller.add(id);
                },
              )
              ..subscribe((status, [error]) {
                if (!closed && status == RealtimeSubscribeStatus.subscribed) {
                  unawaited(refresh());
                }
              });
      },
      onCancel: () async {
        closed = true;
        if (channel != null) await _client.removeChannel(channel!);
      },
    );
    return controller.stream;
  }

  @override
  Future<String?> getCoachIdForProfile(String profileId) =>
      coachGuard(() async {
        coachActor(_client, profileId);
        final r = await _client
            .from('coaches')
            .select('id')
            .eq('profile_id', profileId)
            .maybeSingle();
        return r?['id'] as String?;
      });
  @override
  Future<String> ensureCoachProfile({
    required String profileId,
    required String displayName,
    String? city,
  }) => coachGuard(() async {
    coachActor(_client, profileId);
    if (displayName.trim().isEmpty) throw ArgumentError('Nombre obligatorio');
    final profile = await _client
        .from('profiles')
        .update({'full_name': displayName.trim()})
        .eq('id', profileId)
        .eq('role', 'coach')
        .select('id')
        .maybeSingle();
    if (profile == null) throw StateError('Perfil de coach no encontrado');
    await _client
        .from('coaches')
        .upsert(
          {'profile_id': profileId, 'city': city?.trim(), 'visible': false},
          onConflict: 'profile_id',
          ignoreDuplicates: true,
        );
    final id = await getCoachIdForProfile(profileId);
    if (id == null) throw StateError('Perfil de coach no encontrado');
    return id;
  });
  @override
  Future<CoachProfile?> getCoachProfile(String coachId) => coachGuard(() async {
    final c = await _client
        .from('coaches')
        .select('*,profiles!coaches_profile_id_fkey(full_name,avatar_path)')
        .eq('id', coachId)
        .maybeSingle();
    if (c == null) return null;
    final media = await _client
        .from('coach_media')
        .select('image_url')
        .eq('coach_id', coachId)
        .order('sort_order', ascending: true)
        .order('id', ascending: true);
    final certs = await _client
        .from('coach_certifications')
        .select('name,institution,year')
        .eq('coach_id', coachId)
        .order('sort_order', ascending: true)
        .order('id', ascending: true);
    final v = await _client
        .from('coach_verifications')
        .select('status')
        .eq('coach_id', coachId)
        .maybeSingle();
    final p = c['profiles'] as Map<String, dynamic>;
    return CoachProfile(
      coachId: c['id'],
      profileId: c['profile_id'],
      publicName: p['full_name'],
      avatarUrl: p['avatar_path'],
      bio: c['bio'],
      experienceYears: c['experience_years'],
      specialties: List<String>.from(c['specialties']),
      certifications: certs
          .map(
            (e) => CoachCertification(
              name: e['name'],
              institution: e['institution'],
              year: e['year'],
            ),
          )
          .toList(),
      languages: List<String>.from(c['languages']),
      modality: CoachModality.values.byName(
        c['modality'] == 'in_person' || c['modality'] == null
            ? 'inPerson'
            : c['modality'],
      ),
      city: c['city'],
      zone: c['zone'],
      schedule: c['schedule'],
      startingPrice: (c['starting_price'] as num?)?.toDouble(),
      // Una ficha nueva aún no tiene moneda; sin ella no se puede guardar precio.
      currencyCode: c['currency_code'] as String? ?? 'BOB',
      gallery: media.map((e) => e['image_url'] as String).toList(),
      shortVideoUrl: c['short_video_url'],
      visible: c['visible'],
      isPaused: c['is_paused'],
      openMessages: c['open_messages'],
      verificationStatus: switch (v?['status']) {
        'in_review' => VerificationStatus.inReview,
        'verified' => VerificationStatus.verified,
        'rejected' => VerificationStatus.rejected,
        _ => VerificationStatus.notSubmitted,
      },
    );
  });
  Future<CoachProfile> _required(String id) async =>
      await getCoachProfile(id) ??
      (throw StateError('Perfil de coach no encontrado'));
  @override
  Future<CoachProfile> updateCoachProfile(CoachProfile p) =>
      coachGuard(() async {
        coachActor(_client, p.profileId);
        if (p.publicName.trim().isEmpty ||
            (p.bio?.length ?? 0) > 300 ||
            p.specialties.length > 5 ||
            p.gallery.length > 6 ||
            p.experienceYears < 0 ||
            (p.startingPrice != null && p.startingPrice! < 0))
          throw ArgumentError('Perfil inválido');
        final data = {
          'public_name': p.publicName.trim(),
          'avatar_url': p.avatarUrl,
          'bio': p.bio?.trim(),
          'experience_years': p.experienceYears,
          'specialties': p.specialties,
          'languages': p.languages,
          'modality': coachSnake(p.modality.name),
          'city': p.city,
          'zone': p.zone,
          'schedule': p.schedule,
          'starting_price': p.startingPrice,
          'currency_code': p.currencyCode,
          'short_video_url': p.shortVideoUrl,
          'visible': p.visible,
          'is_paused': p.isPaused,
          'open_messages': p.openMessages,
          'certifications': p.certifications
              .map(
                (c) => {
                  'name': c.name,
                  'institution': c.institution,
                  'year': c.year,
                },
              )
              .toList(),
          'gallery': p.gallery,
        };
        final r = await _client.rpc(
          'save_coach_profile',
          params: {'p_coach_id': p.coachId, 'p_profile': data},
        );
        if (r == null) throw StateError('Perfil no encontrado');
        return _required(p.coachId);
      });
  @override
  Future<CoachProfile> reorderGallery({
    required String coachId,
    required List<String> orderedUrls,
  }) => coachGuard(() async {
    if (orderedUrls.length > 6) throw ArgumentError('Máximo seis fotos');
    await _client.rpc(
      'replace_coach_gallery',
      params: {'p_coach_id': coachId, 'p_gallery': orderedUrls},
    );
    return _required(coachId);
  });
  Future<CoachProfile> _set(String id, Map<String, dynamic> data) =>
      coachGuard(() async {
        final r = await _client
            .from('coaches')
            .update(data)
            .eq('id', id)
            .select('id')
            .maybeSingle();
        if (r == null) throw StateError('Perfil no encontrado');
        return _required(id);
      });
  @override
  Future<CoachProfile> setVisibility({
    required String coachId,
    required bool visible,
  }) => _set(coachId, {'visible': visible});
  @override
  Future<CoachProfile> setPaused({
    required String coachId,
    required bool isPaused,
  }) => _set(coachId, {'is_paused': isPaused});
  @override
  Future<CoachProfileCompletion> getProfileCompletion(String coachId) async =>
      (await _required(coachId)).computeCompletion();
  @override
  Future<CoachProfile> submitVerification({
    required String coachId,
    required String idDocumentUrl,
    required String certificationDocumentUrl,
  }) => coachGuard(() async {
    final actor = coachActor(_client);
    const prefix = 'storage://verification-docs/';
    String path(String url) {
      if (!url.startsWith('$prefix$actor/'))
        throw ArgumentError('Documento inválido');
      final p = url.substring(prefix.length);
      if (p.split('/').any((s) => s.isEmpty || s == '.' || s == '..') ||
          p.contains('?') ||
          p.contains('#'))
        throw ArgumentError('Documento inválido');
      return p;
    }

    final r = await _client.rpc(
      'submit_coach_verification',
      params: {
        'p_coach_id': coachId,
        'p_id_document_path': path(idDocumentUrl),
        'p_certification_document_path': path(certificationDocumentUrl),
      },
    );
    if (r == null) throw StateError('Perfil no encontrado');
    return _required(coachId);
  });
  @override
  Future<void> deleteCoachProfile(String coachId) => coachGuard(() async {
    final actor = coachActor(_client);
    await _client
        .from('coaches')
        .delete()
        .eq('id', coachId)
        .eq('profile_id', actor);
  });
}
