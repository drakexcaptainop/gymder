import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/models/coach.dart';
import 'supabase_catalog_support.dart';

/// Shared catalog projection for discovery, favorites and individual lookups.
class CatalogCoachLoader {
  final SupabaseClient client;
  CatalogCoachLoader(this.client);

  Future<List<Coach>> load(
    List<Map<String, dynamic>> rows, {
    bool requireProfile = false,
  }) async {
    if (rows.isEmpty) return [];
    final profiles = <String, Map<String, dynamic>>{};
    final media = <String, List<Map<String, dynamic>>>{};
    final certs = <String, List<Map<String, dynamic>>>{};
    final stats = <String, Map<String, dynamic>>{};
    // Bound URL size and paginate each relation independently.
    for (var start = 0; start < rows.length; start += 100) {
      final batch = rows.skip(start).take(100).toList();
      final ids = batch.map((r) => r['id'] as String).toList();
      final profileIds = batch
          .map((r) => r['profile_id'] as String)
          .toSet()
          .toList();
      final results = await Future.wait([
        catalogPages(
          (from, to) async => await client
              .from('profiles')
              .select('id,full_name')
              .inFilter('id', profileIds)
              .order('id', ascending: true)
              .range(from, to),
        ),
        catalogPages(
          (from, to) async => await client
              .from('coach_media')
              .select()
              .inFilter('coach_id', ids)
              .order('sort_order', ascending: true)
              .order('id', ascending: true)
              .range(from, to),
        ),
        catalogPages(
          (from, to) async => await client
              .from('coach_certifications')
              .select()
              .inFilter('coach_id', ids)
              .order('sort_order', ascending: true)
              .order('id', ascending: true)
              .range(from, to),
        ),
        catalogPages(
          (from, to) async => await client
              .from('coach_stats')
              .select('coach_id,rating,reviews_count')
              .inFilter('coach_id', ids)
              .order('coach_id', ascending: true)
              .range(from, to),
        ),
      ]);
      for (final row in results[0]) {
        profiles[row['id'] as String] = row;
      }
      for (final row in results[1]) {
        media.putIfAbsent(row['coach_id'] as String, () => []).add(row);
      }
      for (final row in results[2]) {
        certs.putIfAbsent(row['coach_id'] as String, () => []).add(row);
      }
      for (final row in results[3]) {
        stats[row['coach_id'] as String] = row;
      }
    }
    final result = <Coach>[];
    for (final row in rows) {
      final profile = profiles[row['profile_id']];
      if (profile == null) {
        if (requireProfile) throw StateError('Perfil no visible');
        continue;
      }
      final id = row['id'] as String;
      result.add(
        _map(row, profile, media[id] ?? [], certs[id] ?? [], stats[id]),
      );
    }
    return result;
  }

  Future<List<Coach>> loadIds(List<String> ids) async {
    final byId = <String, Coach>{};
    for (var start = 0; start < ids.length; start += 100) {
      final batch = ids.skip(start).take(100).toList();
      final rows = await catalogPages(
        (from, to) async => await client
            .from('coaches')
            .select()
            .inFilter('id', batch)
            .order('id', ascending: true)
            .range(from, to),
      );
      for (final coach in await load(rows)) {
        byId[coach.id] = coach;
      }
    }
    return [
      for (final id in ids)
        if (byId[id] case final coach?) coach,
    ];
  }

  Coach _map(
    Map<String, dynamic> row,
    Map<String, dynamic> profile,
    List<Map<String, dynamic>> media,
    List<Map<String, dynamic>> certs,
    Map<String, dynamic>? stats,
  ) {
    final id = row['id'] as String;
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
}
