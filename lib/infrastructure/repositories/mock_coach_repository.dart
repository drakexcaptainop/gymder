import '../../domain/models/coach.dart';
import '../../domain/repositories/coach_repository.dart';
import '../datasources/mock/mock_coaches_data.dart';
import 'mock_review_repository.dart';

class MockCoachRepository implements CoachRepository {
  final MockReviewRepository _reviews;
  final List<Coach> _coaches = List.of(kMockCoaches);

  MockCoachRepository(this._reviews);

  // rating y reviewsCount se derivan de las reseñas (como la vista coach_stats).
  Coach _withStats(Coach coach) {
    final stats = _reviews.statsFor(coach.id);
    return coach.copyWith(rating: stats.rating, reviewsCount: stats.count);
  }

  /// Sincroniza cambios hechos desde [MockCoachProfileRepository].
  void upsertCoach(Coach updated) {
    final index = _coaches.indexWhere((c) => c.id == updated.id);
    if (index == -1) {
      _coaches.add(updated);
    } else {
      _coaches[index] = updated;
    }
  }

  /// Retira al coach del catálogo público y de búsqueda.
  void removeCoach(String coachId) {
    _coaches.removeWhere((c) => c.id == coachId);
  }

  /// Acceso interno para otros repositorios mock.
  Coach? findRawById(String id) {
    for (final coach in _coaches) {
      if (coach.id == id) return _withStats(coach);
    }
    return null;
  }

  @override
  Future<List<Coach>> getDiscoveryCoaches() async {
    await Future.delayed(const Duration(milliseconds: 50));
    return _coaches
        .where((c) => c.isAvailable && !c.isPaused)
        .map(_withStats)
        .toList();
  }

  @override
  Future<Coach?> getCoachById(String id) async {
    await Future.delayed(const Duration(milliseconds: 50));
    return findRawById(id);
  }

  @override
  Future<List<Coach>> getCoachesBySpecialty(String specialty) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final query = specialty.toLowerCase();
    return _coaches
        .where((c) {
          if (!c.isAvailable || c.isPaused) return false;
          final inLegacy = (c.specialty ?? '').toLowerCase().contains(query);
          final inList = c.specialties.any(
            (s) => s.toLowerCase().contains(query),
          );
          return inLegacy || inList;
        })
        .map(_withStats)
        .toList();
  }
}
