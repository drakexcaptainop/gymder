import '../../domain/models/ad.dart';
import '../../domain/models/coach.dart';
import '../../domain/models/contact_request.dart';
import '../../domain/models/student_profile.dart';
import '../../domain/models/swipe.dart';
import '../../domain/repositories/ad_repository.dart';
import '../../domain/repositories/coach_repository.dart';
import '../../domain/repositories/contact_request_repository.dart';
import '../../domain/repositories/student_profile_repository.dart';
import '../../domain/repositories/swipe_repository.dart';
import '../../domain/services/ad_feed_inserter.dart';
import '../../domain/services/analytics_service.dart';
import '../../domain/services/compatibility_scorer.dart';
import '../../domain/services/moderation_service.dart';

/// Obtiene el feed de Descubrir ordenado por compatibilidad (§7.1, §7.2, §9):
/// - Excluye coaches ya vistos en [sessionId].
/// - Excluye coaches bloqueados por [studentId].
/// - Aplica [filter] si está presente.
/// - Ordena por puntaje de compatibilidad descendente.
class GetDiscoveryFeed {
  final CoachRepository _coaches;
  final StudentProfileRepository _studentProfiles;
  final SwipeRepository _swipes;
  final ModerationService _moderation;
  final AdRepository _ads;
  final AdFeedInserter _adInserter;
  final ContactRequestRepository? _contacts;

  const GetDiscoveryFeed({
    required CoachRepository coaches,
    required StudentProfileRepository studentProfiles,
    required SwipeRepository swipes,
    required ModerationService moderation,
    required AdRepository ads,
    AdFeedInserter adInserter = const AdFeedInserter(),
    ContactRequestRepository? contacts,
  }) : _coaches = coaches,
       _studentProfiles = studentProfiles,
       _swipes = swipes,
       _moderation = moderation,
       _ads = ads,
       _adInserter = adInserter,
       _contacts = contacts;

  String _norm(String value) => value.trim().toLowerCase();

  bool _matchesFilter(Coach coach, DiscoveryFilter filter) {
    if (filter.modality != null) {
      final coachMod = coach.modality ?? CoachModality.hybrid;
      if (filter.modality != CoachModality.hybrid &&
          coachMod != filter.modality &&
          coachMod != CoachModality.hybrid) {
        return false;
      }
    }
    if (filter.maxDistanceKm != null && coach.distanceKm != null) {
      if (coach.distanceKm! > filter.maxDistanceKm!) return false;
    }
    if (filter.specialties.isNotEmpty) {
      final wanted = filter.specialties.map(_norm).toSet();
      final coachSpecs = coach.effectiveSpecialties.map(_norm);
      if (!coachSpecs.any((spec) => wanted.any((w) => spec.contains(w)))) {
        return false;
      }
    }
    if (filter.minPrice != null &&
        (coach.startingPrice == null ||
            coach.startingPrice! < filter.minPrice!)) {
      return false;
    }
    if (filter.maxPrice != null &&
        (coach.startingPrice == null ||
            coach.startingPrice! > filter.maxPrice!)) {
      return false;
    }
    if (filter.minRating != null && coach.rating < filter.minRating!) {
      return false;
    }
    if (filter.gender != null && filter.gender!.trim().isNotEmpty) {
      if (_norm(coach.gender ?? '') != _norm(filter.gender!)) return false;
    }
    if (filter.language != null && filter.language!.trim().isNotEmpty) {
      final wantedLang = _norm(filter.language!);
      if (!coach.languages.any((l) => _norm(l) == wantedLang)) return false;
    }
    return true;
  }

  Future<List<RankedCoach>> call({
    required String studentId,
    required String sessionId,
    DiscoveryFilter filter = const DiscoveryFilter(),
  }) async {
    final student =
        await _studentProfiles.getStudentProfile(studentId) ??
        StudentProfile(userId: studentId);
    final allCoaches = await _coaches.getDiscoveryCoaches();
    final (seen, passed, blockedIds, requests) = await (
      _swipes.getSeenCoachIds(studentId: studentId, sessionId: sessionId),
      _swipes.getPassedCoaches(studentId),
      _moderation.getBlockedUserIds(studentId),
      _contacts?.getStudentRequests(studentId) ??
          Future.value(<ContactRequest>[]),
    ).wait;
    final seenIds = {
      ...seen,
      for (final coach in passed) coach.id,
      for (final request in requests)
        if (request.status == ContactRequestStatus.pending ||
            request.status == ContactRequestStatus.accepted)
          request.coachId,
    };

    final ranked = <RankedCoach>[];
    for (final coach in allCoaches) {
      if (seenIds.contains(coach.id)) continue;
      if (blockedIds.contains(coach.id) ||
          blockedIds.contains(coach.profileId)) {
        continue;
      }
      if (!_matchesFilter(coach, filter)) continue;
      ranked.add(
        RankedCoach(
          coach: coach,
          compatibility: computeCompatibility(student, coach),
        ),
      );
    }

    ranked.sort((a, b) {
      final scoreCmp = b.compatibility.score.compareTo(a.compatibility.score);
      if (scoreCmp != 0) return scoreCmp;
      final ratingCmp = b.coach.rating.compareTo(a.coach.rating);
      if (ratingCmp != 0) return ratingCmp;
      return a.coach.name.compareTo(b.coach.name);
    });
    return ranked;
  }

  /// Devuelve el feed ordenado ya intercalado con anuncios cada 7 coaches (§7.1).
  Future<List<FeedItem<RankedCoach>>> withAds({
    required String studentId,
    required String sessionId,
    DiscoveryFilter filter = const DiscoveryFilter(),
    int previouslySeenCoaches = 0,
    bool adFree = false,
    bool includeDueAd = false,
    Future<List<Ad>> Function()? loadAds,
  }) async {
    final student =
        await _studentProfiles.getStudentProfile(studentId) ??
        StudentProfile(userId: studentId);
    final coaches = await call(
      studentId: studentId,
      sessionId: sessionId,
      filter: filter,
    );
    if (adFree || student.adFree) {
      return _adInserter.buildFeed(
        coaches: coaches,
        activeAds: const [],
        adFree: true,
        previouslySeenCoaches: previouslySeenCoaches,
      );
    }
    final activeAds = await (loadAds?.call() ?? _ads.getActiveAds());
    final currentSlot =
        previouslySeenCoaches -
        previouslySeenCoaches % AdFeedInserter.coachesPerAd;
    return [
      if (includeDueAd && currentSlot > 0)
        AdFeedItem(
          ad: _adInserter.pickAdForSlot(
            totalCoachesSeen: currentSlot,
            activeAds: activeAds,
          ),
          feedPosition: currentSlot,
        ),
      ..._adInserter.buildFeed<RankedCoach>(
        coaches: coaches,
        activeAds: activeAds,
        previouslySeenCoaches: previouslySeenCoaches,
      ),
    ];
  }
}

/// Registra un swipe (`favorite | pass`) y emite evento analítico.
class RecordSwipe {
  final SwipeRepository _repository;
  final AnalyticsService? _analytics;

  const RecordSwipe(this._repository, {AnalyticsService? analytics})
    : _analytics = analytics;

  Future<SwipeResult> call({
    required String studentId,
    required String coachId,
    required SwipeType type,
    required String sessionId,
    String? message,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  }) async {
    final result = await _repository.recordSwipe(
      studentId: studentId,
      coachId: coachId,
      type: type,
      sessionId: sessionId,
      message: message,
      inquiredPlanId: inquiredPlanId,
      inquiredPlanTitle: inquiredPlanTitle,
    );
    // La decisión ya se guardó. La telemetría no debe provocar otro swipe.
    _analytics
        ?.track(
          name: AnalyticsEventName.swipe,
          userId: studentId,
          properties: {'coachId': coachId, 'type': type.name},
        )
        .ignore();
    return result;
  }
}

/// Deshace el último swipe de la sesión (límite gratuito: 1 por sesión).
class UndoLastSwipe {
  final SwipeRepository _repository;

  const UndoLastSwipe(this._repository);

  Future<Swipe?> call({required String studentId, required String sessionId}) =>
      _repository.undoLastSwipe(studentId: studentId, sessionId: sessionId);
}

class GetSessionSwipes {
  const GetSessionSwipes(this._repository);

  final SwipeRepository _repository;

  Future<List<Swipe>> call({
    required String studentId,
    required String sessionId,
  }) =>
      _repository.getSessionSwipes(studentId: studentId, sessionId: sessionId);
}

/// Lista los coaches a los que el estudiante dio "Pasar" ("Revisar los que pasaste").
class GetPassedCoaches {
  final SwipeRepository _repository;

  const GetPassedCoaches(this._repository);

  Future<List<Coach>> call(String studentId) =>
      _repository.getPassedCoaches(studentId);
}

/// Reincorpora al feed los coaches que el estudiante pasó.
class ResetPassedCoaches {
  final SwipeRepository _repository;

  const ResetPassedCoaches(this._repository);

  Future<void> call({required String studentId, required String sessionId}) =>
      _repository.resetPassedCoaches(
        studentId: studentId,
        sessionId: sessionId,
      );
}

/// Consulta el límite vigente de deshacer por sesión.
class GetSwipeLimits {
  final SwipeRepository _repository;

  const GetSwipeLimits(this._repository);

  Future<SwipeLimits> call({
    required String studentId,
    required String sessionId,
  }) => _repository.getSwipeLimits(studentId: studentId, sessionId: sessionId);
}
