import '../../domain/models/coach.dart';
import '../../domain/models/contact_request.dart';
import '../../domain/models/swipe.dart';
import '../../domain/repositories/coach_repository.dart';
import '../../domain/repositories/contact_request_repository.dart';
import '../../domain/repositories/favorite_repository.dart';
import '../../domain/repositories/swipe_repository.dart';

class _RecordedSwipeEntry {
  final Swipe swipe;
  final bool createdFavorite;
  final String? createdContactRequestId;

  const _RecordedSwipeEntry({
    required this.swipe,
    required this.createdFavorite,
    this.createdContactRequestId,
  });
}

/// Implementación mock determinista de [SwipeRepository] con reloj inyectable.
/// Reglas de negocio (§7.1, §9):
/// - Cuenta gratuita: 1 super interés por día calendario (UTC) y 1 deshacer por sesión.
/// - "Me interesa" / "Super interés" => agrega favorito + crea solicitud de
///   contacto pendiente (el coach acepta con `resolveContactRequest` para match).
/// - Excluye coaches ya vistos en la sesión hasta `resetPassedCoaches`.
class MockSwipeRepository implements SwipeRepository {
  final CoachRepository _coaches;
  final FavoriteRepository _favorites;
  final ContactRequestRepository _contactRequests;
  final DateTime Function() _clock;

  final List<_RecordedSwipeEntry> _entries = [];
  final Map<String, int> _undosBySessionKey = {};
  int _sequence = 0;

  MockSwipeRepository({
    required CoachRepository coaches,
    required FavoriteRepository favorites,
    required ContactRequestRepository contactRequests,
    DateTime Function()? clock,
  }) : _coaches = coaches,
       _favorites = favorites,
       _contactRequests = contactRequests,
       _clock = clock ?? (() => DateTime.now().toUtc());

  String _sessionKey(String studentId, String sessionId) =>
      '$studentId::$sessionId';

  bool _isSameUtcDay(DateTime a, DateTime b) {
    final au = a.toUtc();
    final bu = b.toUtc();
    return au.year == bu.year && au.month == bu.month && au.day == bu.day;
  }

  int _superCountToday(String studentId, DateTime now) {
    return _entries
        .where(
          (e) =>
              e.swipe.studentId == studentId &&
              e.swipe.type == SwipeType.superInterest &&
              _isSameUtcDay(e.swipe.createdAt, now),
        )
        .length;
  }

  SwipeLimits _buildLimits(String studentId, String sessionId, DateTime now) {
    final key = _sessionKey(studentId, sessionId);
    final hasUndoable = _entries.any(
      (e) => e.swipe.studentId == studentId && e.swipe.sessionId == sessionId,
    );
    return SwipeLimits(
      superInterestsUsedToday: _superCountToday(studentId, now),
      undosUsedInSession: _undosBySessionKey[key] ?? 0,
      hasUndoableSwipe: hasUndoable,
    );
  }

  @override
  Future<SwipeResult> recordSwipe({
    required String studentId,
    required String coachId,
    required SwipeType type,
    required String sessionId,
    String? message,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  }) async {
    final now = _clock().toUtc();
    final coach = await _coaches.getCoachById(coachId);
    if (coach == null || !coach.isAvailable || coach.isPaused) {
      throw StateError('El coach no existe o no está activo');
    }

    if (type == SwipeType.superInterest) {
      if (_superCountToday(studentId, now) >= SwipeLimits.freeDailySuperLimit) {
        throw StateError('Ya usaste tu Super interés de hoy');
      }
    }

    var createdFavorite = false;
    ContactRequest? contactRequest;
    var isMatch = false;
    String? createdRequestId;

    if (type == SwipeType.like || type == SwipeType.superInterest) {
      final alreadyFav = await _favorites.isFavorite(
        studentId: studentId,
        coachId: coachId,
      );
      if (!alreadyFav) {
        await _favorites.addFavorite(studentId: studentId, coachId: coachId);
        createdFavorite = true;
      }

      final existingRequests = await _contactRequests.getStudentRequests(
        studentId,
      );
      final accepted = existingRequests.cast<ContactRequest?>().firstWhere(
        (r) =>
            r != null &&
            r.coachId == coachId &&
            r.status == ContactRequestStatus.accepted,
        orElse: () => null,
      );
      final pending = existingRequests.cast<ContactRequest?>().firstWhere(
        (r) =>
            r != null &&
            r.coachId == coachId &&
            r.status == ContactRequestStatus.pending,
        orElse: () => null,
      );

      if (accepted != null) {
        contactRequest = accepted;
        isMatch = true;
      } else if (pending != null) {
        contactRequest = pending;
      } else {
        contactRequest = await _contactRequests.createRequest(
          studentId: studentId,
          coachId: coachId,
          message: message,
          isSuperInterest: type == SwipeType.superInterest,
          inquiredPlanId: inquiredPlanId,
          inquiredPlanTitle: inquiredPlanTitle,
        );
        createdRequestId = contactRequest.id;
      }
    }

    _sequence++;
    final swipe = Swipe(
      id: 'swipe_$_sequence',
      studentId: studentId,
      coachId: coachId,
      type: type,
      sessionId: sessionId,
      createdAt: now,
    );
    _entries.add(
      _RecordedSwipeEntry(
        swipe: swipe,
        createdFavorite: createdFavorite,
        createdContactRequestId: createdRequestId,
      ),
    );

    return SwipeResult(
      swipe: swipe,
      contactRequest: contactRequest,
      isMatch: isMatch,
      limits: _buildLimits(studentId, sessionId, now),
    );
  }

  @override
  Future<Swipe?> undoLastSwipe({
    required String studentId,
    required String sessionId,
  }) async {
    final key = _sessionKey(studentId, sessionId);
    final usedUndos = _undosBySessionKey[key] ?? 0;
    if (usedUndos >= SwipeLimits.freeSessionUndoLimit) {
      throw StateError('Deshacer está disponible 1 vez por sesión');
    }

    final index = _entries.lastIndexWhere(
      (e) => e.swipe.studentId == studentId && e.swipe.sessionId == sessionId,
    );
    if (index == -1) return null;

    final removed = _entries.removeAt(index);
    _undosBySessionKey[key] = usedUndos + 1;

    if (removed.createdFavorite) {
      await _favorites.removeFavorite(
        studentId: studentId,
        coachId: removed.swipe.coachId,
      );
    }
    if (removed.createdContactRequestId != null) {
      try {
        await _contactRequests.cancelRequest(removed.createdContactRequestId!);
      } on StateError {
        // Si el coach ya resolvió la solicitud entretanto, no falla el undo.
      }
    }

    return removed.swipe;
  }

  @override
  Future<List<Swipe>> getSessionSwipes({
    required String studentId,
    required String sessionId,
  }) async {
    return _entries
        .where(
          (e) =>
              e.swipe.studentId == studentId && e.swipe.sessionId == sessionId,
        )
        .map((e) => e.swipe)
        .toList();
  }

  @override
  Future<Set<String>> getSeenCoachIds({
    required String studentId,
    required String sessionId,
  }) async {
    return _entries
        .where(
          (e) =>
              e.swipe.studentId == studentId &&
              (e.swipe.sessionId == sessionId ||
                  e.swipe.type != SwipeType.pass),
        )
        .map((e) => e.swipe.coachId)
        .toSet();
  }

  @override
  Future<List<Coach>> getPassedCoaches(String studentId) async {
    // Último swipe por coach del estudiante.
    final latestByCoach = <String, Swipe>{};
    for (final entry in _entries) {
      if (entry.swipe.studentId != studentId) continue;
      latestByCoach[entry.swipe.coachId] = entry.swipe;
    }

    final passedSwipes =
        latestByCoach.values.where((s) => s.type == SwipeType.pass).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final result = <Coach>[];
    for (final swipe in passedSwipes) {
      final coach = await _coaches.getCoachById(swipe.coachId);
      if (coach != null && coach.isAvailable && !coach.isPaused) {
        result.add(coach);
      }
    }
    return result;
  }

  @override
  Future<void> resetPassedCoaches({
    required String studentId,
    required String sessionId,
  }) async {
    _entries.removeWhere(
      (e) => e.swipe.studentId == studentId && e.swipe.type == SwipeType.pass,
    );
  }

  @override
  Future<SwipeLimits> getSwipeLimits({
    required String studentId,
    required String sessionId,
  }) async {
    return _buildLimits(studentId, sessionId, _clock().toUtc());
  }
}
