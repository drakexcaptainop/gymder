import 'chat_message.dart';

/// Origen de una conversación entre estudiante y coach.
enum ConversationOrigin { match, directMessage }

/// Conversación entre un estudiante y un coach (tabla conversations).
/// Se crea cuando el coach acepta una solicitud de contacto (match) o cuando
/// el coach habilita "Mensajes abiertos" y un estudiante abre chat directo.
class Conversation {
  final String id;
  final String studentId; // profiles.id del estudiante
  final String coachId; // coaches.id
  final ConversationOrigin origin;
  final String? inquiredPlanId; // plan consultado opcional (§8.3)
  final String? inquiredPlanTitle; // nombre del plan consultado (§8.3)
  final DateTime createdAt;

  const Conversation({
    required this.id,
    required this.studentId,
    required this.coachId,
    this.origin = ConversationOrigin.match,
    this.inquiredPlanId,
    this.inquiredPlanTitle,
    required this.createdAt,
  });

  Conversation copyWith({
    ConversationOrigin? origin,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  }) {
    return Conversation(
      id: id,
      studentId: studentId,
      coachId: coachId,
      origin: origin ?? this.origin,
      inquiredPlanId: inquiredPlanId ?? this.inquiredPlanId,
      inquiredPlanTitle: inquiredPlanTitle ?? this.inquiredPlanTitle,
      createdAt: createdAt,
    );
  }
}

/// Proyección lista para pintar una fila de chat para cualquier rol.
class ConversationSummary {
  final String conversationId;
  final String otherProfileId;
  final String otherDisplayName;
  final String? otherAvatarPath;
  final String? inquiredPlanId;
  final String? inquiredPlanTitle;
  final ChatMessage? lastMessage;
  final int unreadCount;
  final DateTime updatedAt;

  const ConversationSummary({
    required this.conversationId,
    required this.otherProfileId,
    required this.otherDisplayName,
    this.otherAvatarPath,
    this.inquiredPlanId,
    this.inquiredPlanTitle,
    this.lastMessage,
    required this.unreadCount,
    required this.updatedAt,
  });
}
