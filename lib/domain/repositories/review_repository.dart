import '../models/review.dart';

abstract class ReviewRepository {
  /// Más recientes primero.
  Future<List<Review>> getCoachReviews(String coachId);

  /// Lanza StateError si el estudiante no tiene conversación con el coach
  /// o si ya lo reseñó; ArgumentError si la calificación no está entre 1 y 5.
  Future<Review> createReview({
    required String studentId,
    required String coachId,
    required int rating,
    String? comment,
  });

  /// El coach responde públicamente a una reseña de su perfil (§8.4).
  /// Las reseñas no se pueden borrar.
  /// Lanza ArgumentError si la respuesta está vacía o excede 1000 caracteres;
  /// StateError si la reseña no existe o no pertenece al coach.
  Future<Review> replyToReview({
    required String reviewId,
    required String coachId,
    required String reply,
  });
}
