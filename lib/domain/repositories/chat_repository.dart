import '../models/chat_message.dart';
import '../models/conversation.dart';

abstract class ChatRepository {
  /// Conversaciones abiertas del estudiante (las que salen de solicitudes aceptadas).
  Future<List<Conversation>> getConversations(String studentId);

  /// Busca una conversación por su identificador.
  /// Si se proporciona [readerId], exige que pertenezca a la conversación.
  Future<Conversation?> getConversation(
    String conversationId, {
    String? readerId,
  });

  /// Busca la conversación abierta entre un estudiante y un coach, si existe.
  Future<Conversation?> findConversationBetween({
    required String studentId,
    required String coachId,
  });

  /// Abre o reutiliza una conversación directa cuando el coach tiene activado
  /// "Mensajes abiertos" (sin requerir match previo). Valida que el coach esté
  /// activo con `openMessages == true` y que no exista bloqueo bilateral.
  Future<Conversation> openDirectConversation({
    required String studentId,
    required String coachId,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  });

  /// Resúmenes para la bandeja de chats de un estudiante o coach (profiles.id).
  Future<List<ConversationSummary>> getConversationSummaries(String profileId);

  /// Historial ascendente por fecha.
  /// Si se proporciona [readerId], exige que pertenezca a la conversación.
  Future<List<ChatMessage>> getMessages(
    String conversationId, {
    String? readerId,
  });

  /// Devuelve el mensaje ya guardado (con id y fecha definitivos).
  /// Acepta texto, imagen ([imageUrl]) o ambos.
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String senderId,
    String text = '',
    String? imageUrl,
  });

  /// Marca como leídos los mensajes enviados por la contraparte.
  Future<int> markMessagesAsRead({
    required String conversationId,
    required String readerId,
  });

  /// Emite la lista completa al conectar y de nuevo en cada cambio.
  /// Si se proporciona [readerId], exige que pertenezca a la conversación.
  Stream<List<ChatMessage>> watchMessages(
    String conversationId, {
    String? readerId,
  });

  /// Elimina de forma idempotente las conversaciones y mensajes de un coach.
  Future<void> deleteConversationsForCoach(String coachId);

  /// Emite un identificador de conversación cada vez que se abre, modifica o elimina.
  Stream<String> get onConversationsChanged => const Stream<String>.empty();
}
