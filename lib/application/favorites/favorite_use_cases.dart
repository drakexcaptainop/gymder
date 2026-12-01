import '../../domain/models/coach.dart';
import '../../domain/models/contact_request.dart';
import '../../domain/repositories/contact_request_repository.dart';
import '../../domain/repositories/favorite_repository.dart';

/// Alterna el estado guardado en el repositorio de Favoritos.
class ToggleFavorite {
  final FavoriteRepository _repository;

  final RemoveFavorite? _remove;

  const ToggleFavorite(this._repository, {RemoveFavorite? remove})
    : _remove = remove;

  Future<bool> call({
    required String studentId,
    required String coachId,
  }) async {
    final isAlreadyFavorite = await _repository.isFavorite(
      studentId: studentId,
      coachId: coachId,
    );

    if (isAlreadyFavorite) {
      await (_remove?.call(studentId: studentId, coachId: coachId) ??
          _repository.removeFavorite(studentId: studentId, coachId: coachId));
      return false; // Ya no es favorito
    } else {
      await _repository.addFavorite(studentId: studentId, coachId: coachId);
      return true; // Ahora es favorito
    }
  }
}

class IsFavorite {
  const IsFavorite(this._repository);

  final FavoriteRepository _repository;

  Future<bool> call({required String studentId, required String coachId}) =>
      _repository.isFavorite(studentId: studentId, coachId: coachId);
}

class RemoveFavorite {
  const RemoveFavorite(this._favorites, this._contacts);

  final FavoriteRepository _favorites;
  final ContactRequestRepository _contacts;

  Future<void> call({
    required String studentId,
    required String coachId,
  }) async {
    final requests = await _contacts.getStudentRequests(studentId);
    for (final request in requests) {
      if (request.coachId == coachId &&
          request.status == ContactRequestStatus.pending) {
        try {
          await _contacts.cancelRequest(request.id);
        } catch (_) {
          final latest = await _contacts.getStudentRequests(studentId);
          if (latest.any(
            (item) =>
                item.id == request.id &&
                item.status == ContactRequestStatus.pending,
          )) {
            rethrow;
          }
        }
      }
    }
    await _favorites.removeFavorite(studentId: studentId, coachId: coachId);
  }
}

/// Caso de uso: Listar todos los coaches guardados en favoritos
class GetFavoriteCoaches {
  final FavoriteRepository _repository;

  const GetFavoriteCoaches(this._repository);

  Future<List<Coach>> call(String studentId) async {
    return await _repository.getFavoriteCoaches(studentId);
  }
}
