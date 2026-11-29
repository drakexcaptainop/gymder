import '../../domain/models/app_notification.dart';
import '../../domain/models/conversation.dart';
import '../../domain/models/review.dart';
import '../../domain/repositories/review_repository.dart';
import '../datasources/mock/mock_catalog_data.dart';
import '../datasources/mock/mock_coaches_data.dart';
import 'mock_chat_repository.dart';
import 'mock_notification_repository.dart';

class MockReviewRepository implements ReviewRepository {
  static const int maxReplyLength = 1000;

  final MockChatRepository _chat;
  final MockNotificationRepository _notifications;
  final DateTime Function() _clock;
  final List<Review> _reviews = List.of(kMockReviews);

  MockReviewRepository(
    this._chat,
    this._notifications, {
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  /// Rating y cantidad derivados (equivale a la vista coach_stats).
  ({double rating, int count}) statsFor(String coachId) {
    final list = _reviews.where((r) => r.coachId == coachId).toList();
    if (list.isEmpty) return (rating: 0.0, count: 0);
    final sum = list.fold<int>(0, (acc, r) => acc + r.rating);
    final avg = (sum / list.length * 10).round() / 10;
    return (rating: avg, count: list.length);
  }

  @override
  Future<List<Review>> getCoachReviews(String coachId) async {
    await Future.delayed(const Duration(milliseconds: 250));
    final list = _reviews.where((r) => r.coachId == coachId).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<Review> createReview({
    required String studentId,
    required String coachId,
    required int rating,
    String? comment,
  }) async {
    await Future.delayed(const Duration(milliseconds: 250));

    if (rating < 1 || rating > 5) {
      throw ArgumentError('La calificación debe estar entre 1 y 5');
    }

    // Regla de elegibilidad: requiere conversación por match o conversación
    // directa en la que el coach ya haya respondido al menos un mensaje.
    final conversations = await _chat.getConversations(studentId);
    final conv = conversations.cast<Conversation?>().firstWhere(
      (c) => c != null && c.coachId == coachId,
      orElse: () => null,
    );
    if (conv == null) {
      throw StateError(
        'Solo puedes reseñar a un coach con el que tengas una conversación',
      );
    }
    if (conv.origin == ConversationOrigin.directMessage) {
      final messages = await _chat.getMessages(conv.id, readerId: studentId);
      final coachReplied = messages.any((m) => m.senderId != studentId);
      if (!coachReplied) {
        throw StateError(
          'En mensajes abiertos necesitas haber intercambiado mensajes con el coach antes de reseñar',
        );
      }
    }
    if (_reviews.any((r) => r.studentId == studentId && r.coachId == coachId)) {
      throw StateError('Ya reseñaste a este coach');
    }

    final trimmed = comment?.trim();
    final review = Review(
      id: 'review_${DateTime.now().microsecondsSinceEpoch}',
      coachId: coachId,
      studentId: studentId,
      studentName: kMockProfileNames[studentId] ?? 'Estudiante',
      rating: rating,
      comment: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
      createdAt: DateTime.now().toUtc(),
    );
    _reviews.add(review);

    // Trigger reviews_notify_created: avisa al coach.
    for (final coach in kMockCoaches) {
      if (coach.id == coachId) {
        _notifications.add(
          recipientId: coach.profileId,
          type: NotificationType.reviewCreated,
          reviewId: review.id,
        );
      }
    }
    return review;
  }

  @override
  Future<Review> replyToReview({
    required String reviewId,
    required String coachId,
    required String reply,
  }) async {
    await Future.delayed(const Duration(milliseconds: 120));

    final trimmed = reply.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('La respuesta no puede estar vacía');
    }
    if (trimmed.length > maxReplyLength) {
      throw ArgumentError(
        'La respuesta no puede superar $maxReplyLength caracteres',
      );
    }

    final index = _reviews.indexWhere((r) => r.id == reviewId);
    if (index == -1) {
      throw StateError('Reseña no encontrada');
    }
    final current = _reviews[index];
    if (current.coachId != coachId) {
      throw StateError('La reseña no pertenece a este coach');
    }

    final updated = current.copyWith(
      coachReply: trimmed,
      repliedAt: _clock().toUtc(),
    );
    _reviews[index] = updated;
    return updated;
  }
}
