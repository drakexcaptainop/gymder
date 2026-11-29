enum ContactRequestStatus { pending, accepted, declined, cancelled }

/// Solicitud de contacto (tabla contact_requests): el "match" de Its Gymtastic.
/// El estudiante la envía (vía swipe "Me interesa"/"Super interés" o consulta);
/// si el coach la acepta se abre la conversación.
class ContactRequest {
  final String id;
  final String studentId;
  final String coachId;
  final String? studentName;
  final String? studentAvatarPath;
  final String? coachName;
  final String? coachAvatarPath;
  final String? message;
  final bool isSuperInterest;
  final String? inquiredPlanId;
  final String? inquiredPlanTitle;
  final String? studentGoal;
  final ContactRequestStatus status;
  final String? conversationId; // se rellena al aceptar (match confirmado)
  final DateTime createdAt;
  final DateTime? resolvedAt; // solo cuando status != pending

  const ContactRequest({
    required this.id,
    required this.studentId,
    required this.coachId,
    this.studentName,
    this.studentAvatarPath,
    this.coachName,
    this.coachAvatarPath,
    this.message,
    this.isSuperInterest = false,
    this.inquiredPlanId,
    this.inquiredPlanTitle,
    this.studentGoal,
    this.status = ContactRequestStatus.pending,
    this.conversationId,
    required this.createdAt,
    this.resolvedAt,
  });

  ContactRequest copyWith({
    ContactRequestStatus? status,
    String? conversationId,
    DateTime? resolvedAt,
    bool? isSuperInterest,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
    String? studentGoal,
  }) {
    return ContactRequest(
      id: id,
      studentId: studentId,
      coachId: coachId,
      studentName: studentName,
      studentAvatarPath: studentAvatarPath,
      coachName: coachName,
      coachAvatarPath: coachAvatarPath,
      message: message,
      isSuperInterest: isSuperInterest ?? this.isSuperInterest,
      inquiredPlanId: inquiredPlanId ?? this.inquiredPlanId,
      inquiredPlanTitle: inquiredPlanTitle ?? this.inquiredPlanTitle,
      studentGoal: studentGoal ?? this.studentGoal,
      status: status ?? this.status,
      conversationId: conversationId ?? this.conversationId,
      createdAt: createdAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
    );
  }
}
