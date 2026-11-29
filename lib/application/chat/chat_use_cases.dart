import '../../domain/models/chat_message.dart';
import '../../domain/models/conversation.dart';
import '../../domain/repositories/chat_repository.dart';
import '../../domain/services/media_storage.dart';

/// Lista las conversaciones abiertas del estudiante.
class GetConversations {
  final ChatRepository _repository;

  const GetConversations(this._repository);

  Future<List<Conversation>> call(String studentId) =>
      _repository.getConversations(studentId);
}

/// Busca una conversación por ID. Si se proporciona [readerId], valida participación.
class GetConversation {
  final ChatRepository _repository;

  const GetConversation(this._repository);

  Future<Conversation?> call(String conversationId, {String? readerId}) =>
      _repository.getConversation(conversationId, readerId: readerId);
}

/// Busca la conversación abierta entre un estudiante y un coach.
class FindConversationBetween {
  final ChatRepository _repository;

  const FindConversationBetween(this._repository);

  Future<Conversation?> call({
    required String studentId,
    required String coachId,
  }) => _repository.findConversationBetween(
    studentId: studentId,
    coachId: coachId,
  );
}

/// Abre o reutiliza una conversación directa con un coach que admite mensajes abiertos.
class OpenDirectConversation {
  final ChatRepository _repository;

  const OpenDirectConversation(this._repository);

  Future<Conversation> call({
    required String studentId,
    required String coachId,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
  }) => _repository.openDirectConversation(
    studentId: studentId,
    coachId: coachId,
    inquiredPlanId: inquiredPlanId,
    inquiredPlanTitle: inquiredPlanTitle,
  );
}

/// Bandeja de conversaciones enriquecida para estudiante o coach.
class GetConversationSummaries {
  final ChatRepository _repository;

  const GetConversationSummaries(this._repository);

  Future<List<ConversationSummary>> call(String profileId) =>
      _repository.getConversationSummaries(profileId);
}

/// Historial de una conversación. Si se proporciona [readerId], valida participación.
class GetChatMessages {
  final ChatRepository _repository;

  const GetChatMessages(this._repository);

  Future<List<ChatMessage>> call(String conversationId, {String? readerId}) =>
      _repository.getMessages(conversationId, readerId: readerId);
}

/// Envía un mensaje de texto (o con [imageUrl] ya subido).
/// Valida que haya texto o imagen y que el texto no exceda 2000 caracteres.
class SendChatMessage {
  final ChatRepository _repository;

  const SendChatMessage(this._repository);

  Future<ChatMessage?> call({
    required String conversationId,
    required String senderId,
    String text = '',
    String? imageUrl,
  }) async {
    final body = text.trim();
    final trimmedImage = imageUrl?.trim();
    final hasImage = trimmedImage != null && trimmedImage.isNotEmpty;
    if ((body.isEmpty && !hasImage) || body.length > 2000) return null;
    return _repository.sendMessage(
      conversationId: conversationId,
      senderId: senderId,
      text: body,
      imageUrl: hasImage ? trimmedImage : null,
    );
  }
}

/// Sube una imagen a [MediaStorage] (`chat-media`) y envía el mensaje al chat.
class SendChatImageMessage {
  final ChatRepository _repository;
  final MediaStorage _mediaStorage;

  const SendChatImageMessage(this._repository, this._mediaStorage);

  Future<MediaUploadResult> uploadImage({
    required String senderId,
    required String fileName,
    required List<int> bytes,
  }) {
    return _mediaStorage.uploadMedia(
      ownerId: senderId,
      fileName: fileName,
      mediaType: MediaType.image,
      bytes: bytes,
      folder: 'chat-media',
    );
  }

  Future<ChatMessage> sendUploadedImage({
    required String conversationId,
    required String senderId,
    required String imageUrl,
    String caption = '',
  }) {
    final trimmedCaption = caption.trim();
    if (trimmedCaption.length > 2000) {
      throw ArgumentError('El mensaje no puede superar 2000 caracteres');
    }
    return _repository.sendMessage(
      conversationId: conversationId,
      senderId: senderId,
      text: trimmedCaption,
      imageUrl: imageUrl,
    );
  }

  Future<void> discardUpload(String storagePath) async {
    try {
      await _mediaStorage.deleteMedia(storagePath);
    } catch (_) {
      // Limpieza best-effort de adjunto abandonado.
    }
  }

  Future<ChatMessage> call({
    required String conversationId,
    required String senderId,
    required String fileName,
    required List<int> bytes,
    String caption = '',
  }) async {
    final trimmedCaption = caption.trim();
    if (trimmedCaption.length > 2000) {
      throw ArgumentError('El mensaje no puede superar 2000 caracteres');
    }
    final upload = await uploadImage(
      senderId: senderId,
      fileName: fileName,
      bytes: bytes,
    );
    try {
      return await sendUploadedImage(
        conversationId: conversationId,
        senderId: senderId,
        imageUrl: upload.url,
        caption: trimmedCaption,
      );
    } catch (_) {
      await discardUpload(upload.storagePath);
      rethrow;
    }
  }
}

class MarkChatMessagesRead {
  final ChatRepository _repository;

  const MarkChatMessagesRead(this._repository);

  Future<int> call({
    required String conversationId,
    required String readerId,
  }) => _repository.markMessagesAsRead(
    conversationId: conversationId,
    readerId: readerId,
  );
}

/// Mensajes en tiempo real. Si se proporciona [readerId], valida participación.
class WatchChatMessages {
  final ChatRepository _repository;

  const WatchChatMessages(this._repository);

  Stream<List<ChatMessage>> call(String conversationId, {String? readerId}) =>
      _repository.watchMessages(conversationId, readerId: readerId);
}
