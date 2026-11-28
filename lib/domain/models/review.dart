/// Reseña de un estudiante a un coach (tabla reviews). Una por (estudiante, coach).
class Review {
  final String id;
  final String coachId;
  final String studentId;
  final String studentName; // profiles.full_name del autor (para mostrarlo)
  final int rating; // 1..5
  final String? comment;
  final String? coachReply; // respuesta pública del coach (§8.4)
  final DateTime? repliedAt;
  final DateTime createdAt;

  const Review({
    required this.id,
    required this.coachId,
    required this.studentId,
    required this.studentName,
    required this.rating,
    this.comment,
    this.coachReply,
    this.repliedAt,
    required this.createdAt,
  });

  Review copyWith({String? coachReply, DateTime? repliedAt}) {
    return Review(
      id: id,
      coachId: coachId,
      studentId: studentId,
      studentName: studentName,
      rating: rating,
      comment: comment,
      coachReply: coachReply ?? this.coachReply,
      repliedAt: repliedAt ?? this.repliedAt,
      createdAt: createdAt,
    );
  }
}
