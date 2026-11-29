import 'dart:async';

import '../../domain/models/app_notification.dart';
import '../../domain/models/contact_request.dart';
import '../../domain/repositories/contact_request_repository.dart';
import '../datasources/mock/mock_catalog_data.dart';
import '../datasources/mock/mock_coaches_data.dart';
import 'mock_chat_repository.dart';
import 'mock_coach_repository.dart';
import 'mock_notification_repository.dart';

class MockContactRequestRepository implements ContactRequestRepository {
  final MockChatRepository _chat;
  final MockNotificationRepository _notifications;
  final MockCoachRepository? _coaches;
  final DateTime Function() _clock;
  final List<ContactRequest> _requests = List.of(kMockContactRequests);
  int _sequence = 100;

  MockContactRequestRepository(
    this._chat,
    this._notifications, {
    MockCoachRepository? coaches,
    DateTime Function()? clock,
  }) : _coaches = coaches,
       _clock = clock ?? (() => DateTime.now().toUtc());

  @override
  Future<ContactRequest> createRequest({
    required String studentId,
    required String coachId,
    String? message,
    bool isSuperInterest = false,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
    String? studentGoal,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));

    final coach = _coaches != null
        ? _coaches.findRawById(coachId)
        : kMockCoaches.cast().firstWhere(
            (c) => c.id == coachId,
            orElse: () => null,
          );
    if (coach == null || !coach.isAvailable || coach.isPaused) {
      throw StateError('El coach no existe o no está activo');
    }

    final hasPending = _requests.any(
      (r) =>
          r.studentId == studentId &&
          r.coachId == coachId &&
          r.status == ContactRequestStatus.pending,
    );
    if (hasPending) {
      throw StateError('Ya tienes una solicitud pendiente con este coach');
    }

    _sequence++;
    final trimmed = message?.trim();
    final request = ContactRequest(
      id: 'req_${_clock().microsecondsSinceEpoch}_$_sequence',
      studentId: studentId,
      coachId: coachId,
      studentName: kMockProfileNames[studentId] ?? 'Estudiante',
      studentAvatarPath: kMockProfileAvatars[studentId],
      coachName: coach.name,
      coachAvatarPath: kMockProfileAvatars[coach.profileId],
      message: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
      isSuperInterest: isSuperInterest,
      inquiredPlanId: inquiredPlanId,
      inquiredPlanTitle: inquiredPlanTitle,
      studentGoal: studentGoal,
      createdAt: _clock().toUtc(),
    );
    _requests.add(request);

    // Trigger contact_requests_notify_created: avisa al coach.
    _notifications.add(
      recipientId: coach.profileId,
      type: NotificationType.contactRequestCreated,
      contactRequestId: request.id,
    );

    return request;
  }

  @override
  Future<List<ContactRequest>> getStudentRequests(String studentId) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final mine = _requests.where((r) => r.studentId == studentId).toList();
    mine.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return mine;
  }

  @override
  Future<List<ContactRequest>> getCoachRequests(String coachId) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final received = _requests.where((r) => r.coachId == coachId).toList();
    received.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return received;
  }

  @override
  Future<ContactRequest> resolveRequest({
    required String requestId,
    required String coachId,
    required ContactRequestStatus status,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));
    if (status != ContactRequestStatus.accepted &&
        status != ContactRequestStatus.declined) {
      throw ArgumentError('El coach solo puede aceptar o rechazar solicitudes');
    }

    final index = _requests.indexWhere((r) => r.id == requestId);
    if (index == -1) throw StateError('Solicitud no encontrada');
    final current = _requests[index];
    if (current.coachId != coachId) {
      throw StateError('La solicitud no pertenece a este coach');
    }
    if (current.status != ContactRequestStatus.pending) {
      throw StateError('La solicitud ya fue resuelta');
    }

    String? openedConversationId;
    if (status == ContactRequestStatus.accepted) {
      final conv = _chat.openConversation(
        current.studentId,
        current.coachId,
        inquiredPlanId: current.inquiredPlanId,
        inquiredPlanTitle: current.inquiredPlanTitle,
      );
      openedConversationId = conv.id;
    }
    final resolved = current.copyWith(
      status: status,
      conversationId: openedConversationId,
      resolvedAt: _clock().toUtc(),
    );
    _requests[index] = resolved;
    _notifications.add(
      recipientId: resolved.studentId,
      type: NotificationType.contactRequestResolved,
      contactRequestId: resolved.id,
    );
    return resolved;
  }

  @override
  Future<ContactRequest> cancelRequest(String requestId) async {
    await Future.delayed(const Duration(milliseconds: 50));
    final index = _requests.indexWhere((r) => r.id == requestId);
    if (index == -1) throw StateError('Solicitud no encontrada');
    if (_requests[index].status != ContactRequestStatus.pending) {
      throw StateError('La solicitud ya fue resuelta');
    }
    final updated = _requests[index].copyWith(
      status: ContactRequestStatus.cancelled,
      resolvedAt: _clock().toUtc(),
    );
    _requests[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteRequestsForCoach(String coachId) async {
    await Future.delayed(const Duration(milliseconds: 20));
    _requests.removeWhere((r) => r.coachId == coachId);
  }
}
