/// Mensaje (tabla messages). El receptor no se guarda: se deduce de la conversación.
/// Soporta texto, imagen (`imageUrl`) o ambos (§7.6, §8.3).
class ChatMessage {
  final String id;
  final String conversationId;
  final String senderId; // profiles.id de quien envía
  final String text; // messages.body (puede ser vacío si trae imageUrl)
  final String? imageUrl; // URL en MediaStorage (`chat-media`)
  final DateTime sentAt; // messages.created_at
  final DateTime? readAt; // messages.read_at (null = no leído)

  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.text,
    this.imageUrl,
    required this.sentAt,
    this.readAt,
  });

  bool get isRead => readAt != null;
  bool get hasImage => imageUrl != null && imageUrl!.trim().isNotEmpty;

  ChatMessage copyWith({
    String? id,
    String? conversationId,
    String? senderId,
    String? text,
    String? imageUrl,
    DateTime? sentAt,
    DateTime? readAt,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      senderId: senderId ?? this.senderId,
      text: text ?? this.text,
      imageUrl: imageUrl ?? this.imageUrl,
      sentAt: sentAt ?? this.sentAt,
      readAt: readAt ?? this.readAt,
    );
  }
}
