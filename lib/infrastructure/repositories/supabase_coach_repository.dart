import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/models/coach.dart';
import '../../domain/repositories/coach_repository.dart';
import '../supabase_catalog_support.dart';

class SupabaseCoachRepository implements CoachRepository {
  final SupabaseClient _client;
  SupabaseCoachRepository(this._client);

  Future<Coach> _map(Map<String, dynamic> row) async {
    final id = row['id'] as String;
    final profile = await _client
        .from('profiles')
        .select('full_name')
        .eq('id', row['profile_id'])
        .maybeSingle();
    if (profile == null) throw StateError('Perfil no visible');
    final media = await catalogPages(
      (from, to) async => await _client
          .from('coach_media')
          .select()
          .eq('coach_id', id)
          .order('sort_order', ascending: true)
          .order('id', ascending: true)
          .range(from, to),
    );
    final certs = await catalogPages(
      (from, to) async => await _client
          .from('coach_certifications')
          .select()
          .eq('coach_id', id)
          .order('sort_order', ascending: true)
          .order('id', ascending: true)
          .range(from, to),
    );
    final stats = await _client
        .from('coach_stats')
        .select('rating,reviews_count')
        .eq('coach_id', id)
        .maybeSingle();
    final verified = row['is_verified'] == true;
    final modality = switch (row['modality']) {
      'online' => CoachModality.online,
      'in_person' => CoachModality.inPerson,
      'hybrid' => CoachModality.hybrid,
      _ => null,
    };
    return Coach(
      id: id,
      profileId: row['profile_id'] as String,
      name: profile['full_name'] as String,
      specialty: row['specialty'] as String?,
      specialties: List<String>.from(row['specialties'] as List),
      bio: row['bio'] as String?,
      experienceYears: row['experience_years'] as int,
      certifications: certs
          .map(
            (c) => CoachCertification(
              name: c['name'] as String,
              institution: c['institution'] as String,
              year: c['year'] as int,
            ),
          )
          .toList(),
      languages: List<String>.from(row['languages'] as List),
      city: row['city'] as String?,
      zone: row['zone'] as String?,
      schedule: row['schedule'] as String?,
      modality: modality,
      startingPrice: (row['starting_price'] as num?)?.toDouble(),
      currencyCode: row['currency_code'] as String?,
      trialClassAvailable: row['trial_class_available'] as bool,
      trialClassPrice: (row['trial_class_price'] as num?)?.toDouble(),
      isVerified: verified,
      verificationStatus: verified
          ? VerificationStatus.verified
          : VerificationStatus.notSubmitted,
      isAvailable: row['status'] == 'active',
      isPaused: row['is_paused'] as bool,
      openMessages: row['open_messages'] as bool,
      photos: media.map((m) => m['image_url'] as String).toList(),
      shortVideoUrl: row['short_video_url'] as String?,
      rating: (stats?['rating'] as num?)?.toDouble() ?? 0,
      reviewsCount: (stats?['reviews_count'] as num?)?.toInt() ?? 0,
      gender: row['gender'] as String?,
    );
  }

  @override
  Future<List<Coach>> getDiscoveryCoaches() => catalogErrors(() async {
    final rows = await catalogPages(
      (from, to) async => await _client
          .from('coaches')
          .select()
          .eq('status', 'active')
          .eq('visible', true)
          .eq('is_paused', false)
          .order('id', ascending: true)
          .range(from, to),
    );
    final result = <Coach>[];
    for (final row in rows) {
      result.add(await _map(row));
    }
    return result;
  });

  @override
  Future<Coach?> getCoachById(String id) => catalogErrors(() async {
    final row = await _client
        .from('coaches')
        .select()
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : await _map(row);
  });

  @override
  Future<List<Coach>> getCoachesBySpecialty(String specialty) async {
    final query = specialty.toLowerCase();
    return (await getDiscoveryCoaches())
        .where(
          (c) =>
              (c.specialty ?? '').toLowerCase().contains(query) ||
              c.specialties.any((s) => s.toLowerCase().contains(query)),
        )
        .toList();
  }
}
