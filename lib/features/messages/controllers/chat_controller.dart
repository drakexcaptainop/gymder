import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../application/chat/chat_use_cases.dart';
import '../../../application/coach/coach_use_cases.dart';
import '../../../application/coach_profile/coach_profile_use_cases.dart';
import '../../../application/moderation/moderation_use_cases.dart';
import '../../../application/quick_replies/quick_reply_use_cases.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../domain/auth/app_user.dart';
import '../../../domain/models/chat_message.dart';
import '../../../domain/models/conversation.dart';
import '../../../domain/models/quick_reply_template.dart';
import '../../../domain/services/media_storage.dart';
import '../../../domain/services/moderation_service.dart';
import '../utils/media_picker_helper.dart';

/// Controlador de una conversación en tiempo real (§7.6 y §8.3).
class ChatController extends ChangeNotifier {
  final String conversationId;
  final UserRole role;
  final String currentProfileId;
  String? _coachId;
  final GetCoachIdForProfile? _getCoachIdForProfile;
  final String? _explicitPlanId;
  final String? _explicitPlanTitle;
  final GetConversation _getConversation;
  final OpenDirectConversation? _openDirectConversation;
  final GetConversationSummaries _getSummaries;
  final GetCoachDetail _getCoachDetail;
  final WatchChatMessages _watchMessages;
  final GetChatMessages? _getMessages;
  final SendChatMessage _sendChatMessage;
  final SendChatImageMessage _sendChatImageMessage;
  final MarkChatMessagesRead _markMessagesRead;
  final GetQuickReplyTemplates? _getQuickReplies;
  final CreateQuickReplyTemplate? _createQuickReply;
  final UpdateQuickReplyTemplate? _updateQuickReply;
  final DeleteQuickReplyTemplate? _deleteQuickReply;
  final ReportContent _reportContent;
  final BlockUser _blockUser;
  final GetBlockedUsers _getBlockedUsers;
  final IsBlockedBetween? _isBlockedBetween;
  final Stream<void>? _onBlocksChanged;
  final AppPreferences _preferences;
  final Duration initialLoadTimeout;

  ChatController({
    required this.conversationId,
    required this.role,
    required this.currentProfileId,
    String? coachId,
    GetCoachIdForProfile? getCoachIdForProfile,
    String? inquiredPlanId,
    String? inquiredPlanTitle,
    String? initialOtherDisplayName,
    String? initialOtherAvatarPath,
    String? initialOtherProfileId,
    required GetConversation getConversation,
    OpenDirectConversation? openDirectConversation,
    required GetConversationSummaries getSummaries,
    required GetCoachDetail getCoachDetail,
    required WatchChatMessages watchMessages,
    GetChatMessages? getMessages,
    required SendChatMessage sendChatMessage,
    required SendChatImageMessage sendChatImageMessage,
    required MarkChatMessagesRead markMessagesRead,
    GetQuickReplyTemplates? getQuickReplies,
    CreateQuickReplyTemplate? createQuickReply,
    UpdateQuickReplyTemplate? updateQuickReply,
    DeleteQuickReplyTemplate? deleteQuickReply,
    required ReportContent reportContent,
    required BlockUser blockUser,
    required GetBlockedUsers getBlockedUsers,
    IsBlockedBetween? isBlockedBetween,
    Stream<void>? onBlocksChanged,
    required AppPreferences preferences,
    this.initialLoadTimeout = const Duration(seconds: 15),
  }) : _coachId = coachId,
       _getCoachIdForProfile = getCoachIdForProfile,
       _explicitPlanId = inquiredPlanId,
       _explicitPlanTitle = inquiredPlanTitle,
       _otherDisplayName = initialOtherDisplayName,
       _otherAvatarPath = initialOtherAvatarPath,
       _otherProfileId = initialOtherProfileId,
       _getConversation = getConversation,
       _openDirectConversation = openDirectConversation,
       _getSummaries = getSummaries,
       _getCoachDetail = getCoachDetail,
       _watchMessages = watchMessages,
       _getMessages = getMessages,
       _sendChatMessage = sendChatMessage,
       _sendChatImageMessage = sendChatImageMessage,
       _markMessagesRead = markMessagesRead,
       _getQuickReplies = getQuickReplies,
       _createQuickReply = createQuickReply,
       _updateQuickReply = updateQuickReply,
       _deleteQuickReply = deleteQuickReply,
       _reportContent = reportContent,
       _blockUser = blockUser,
       _getBlockedUsers = getBlockedUsers,
       _isBlockedBetween = isBlockedBetween,
       _onBlocksChanged = onBlocksChanged,
       _preferences = preferences;

  StreamSubscription<List<ChatMessage>>? _subscription;
  Timer? _mediaRefreshTimer;
  int _messageRevision = 0;
  StreamSubscription<void>? _blocksSubscription;
  int _initGeneration = 0;
  bool _disposed = false;

  bool _isLoading = true;
  String? _errorMessage;
  List<ChatMessage> _messages = const [];
  Conversation? _conversation;
  String? _otherDisplayName;
  String? _otherAvatarPath;
  String? _otherProfileId;
  bool _showSafetyNotice = false;
  bool _canSend = false;
  String? _disabledReason;
  bool _isSending = false;
  String? _sendError;
  String? _failedTextDraft;
  PickedMediaFile? _failedImageDraft;
  String? _failedImageCaption;
  MediaUploadResult? _failedUploadedMedia;
  List<QuickReplyTemplate> _quickReplies = const [];
  String? _quickRepliesError;
  bool _blockedByMe = false;
  bool _blockedByOther = false;

  String? get coachId => _coachId;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  List<ChatMessage> get messages => _messages;
  Conversation? get conversation => _conversation;
  String get otherDisplayName => _otherDisplayName ?? 'Conversación';
  String? get otherAvatarPath => _otherAvatarPath;
  String? get otherProfileId => _otherProfileId;
  bool get showSafetyNotice => _showSafetyNotice;
  bool get isBlocked => _blockedByMe || _blockedByOther;
  bool get canBlock =>
      !_isLoading &&
      _errorMessage == null &&
      _otherProfileId != null &&
      !_blockedByMe;
  bool get canSend =>
      !_isLoading && _errorMessage == null && _canSend && !isBlocked;
  String? get disabledReason {
    if (_blockedByMe) {
      return 'Bloqueaste a este usuario. No puedes enviar mensajes.';
    }
    if (_blockedByOther) {
      return 'No puedes enviar mensajes en esta conversación.';
    }
    return _disabledReason;
  }

  bool get isSending => _isSending;
  String? get sendError => _sendError;
  bool get hasRetryableSendError =>
      _sendError != null &&
      (_failedTextDraft != null || _failedImageDraft != null);
  List<QuickReplyTemplate> get quickReplies => _quickReplies;
  String? get quickRepliesError => _quickRepliesError;

  String? get inquiredPlanTitle {
    final explicit = _explicitPlanTitle?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    return _conversation?.inquiredPlanTitle;
  }

  bool _isCurrentInit(int gen) => !_disposed && gen == _initGeneration;

  Future<void> init() async {
    final gen = ++_initGeneration;
    _mediaRefreshTimer?.cancel();
    await _subscription?.cancel();
    _subscription = null;
    await _blocksSubscription?.cancel();
    _blocksSubscription = null;
    if (!_isCurrentInit(gen)) return;

    _isLoading = true;
    _errorMessage = null;
    _canSend = false;
    _safeNotify();

    try {
      final noticeSeen = await _preferences.getBool(
        PrefKeys.chatSafetyNoticeSeen,
        defaultValue: false,
      );
      if (!_isCurrentInit(gen)) return;
      _showSafetyNotice = !noticeSeen;

      final conv = await _getConversation(
        conversationId,
        readerId: currentProfileId,
      );
      if (!_isCurrentInit(gen)) return;
      _conversation = conv;

      if (role == UserRole.coach &&
          (_coachId == null || _coachId!.isEmpty) &&
          _getCoachIdForProfile != null) {
        _coachId = await _getCoachIdForProfile(currentProfileId);
        if (!_isCurrentInit(gen)) return;
      }

      final summaries = await _getSummaries(currentProfileId);
      if (!_isCurrentInit(gen)) return;
      ConversationSummary? matchingSummary;
      for (final s in summaries) {
        if (s.conversationId == conversationId) {
          matchingSummary = s;
          _otherDisplayName ??= s.otherDisplayName;
          _otherAvatarPath ??= s.otherAvatarPath;
          _otherProfileId ??= s.otherProfileId;
          break;
        }
      }

      if (conv != null &&
          matchingSummary == null &&
          conv.studentId != currentProfileId) {
        // Doble verificación de participante incluso con adaptadores sin filtro propio.
        final isCoachOwner =
            role == UserRole.coach &&
            _coachId != null &&
            conv.coachId == _coachId;
        if (!isCoachOwner) {
          _messages = const [];
          _canSend = false;
          _isLoading = false;
          _errorMessage = 'No tienes permiso para acceder a esta conversación.';
          _safeNotify();
          return;
        }
      }

      if (conv == null) {
        // Sin match previo: solo habilitado si el coach tiene mensajes abiertos.
        var openMessages = false;
        if (coachId != null) {
          final coach = await _getCoachDetail(coachId!);
          if (!_isCurrentInit(gen)) return;
          if (coach != null) {
            openMessages =
                coach.openMessages && coach.isAvailable && !coach.isPaused;
            _otherProfileId ??= coach.profileId;
            _otherDisplayName ??= coach.name;
            _otherAvatarPath ??= coach.coverPhoto;
          }
        }
        await _refreshBlockStatus();
        if (!_isCurrentInit(gen)) return;
        if (_onBlocksChanged != null) {
          _blocksSubscription = _onBlocksChanged.listen((_) {
            if (_isCurrentInit(gen)) unawaited(_refreshBlockStatus());
          });
        }
        _canSend = openMessages;
        _disabledReason = openMessages
            ? null
            : 'Solo puedes escribir cuando haya match o si el coach activa mensajes abiertos.';
        _messages = const [];
        _isLoading = false;
        _safeNotify();
        return;
      }

      _disabledReason = null;

      await _refreshBlockStatus();
      if (!_isCurrentInit(gen)) return;
      if (_onBlocksChanged != null) {
        _blocksSubscription = _onBlocksChanged.listen((_) {
          if (_isCurrentInit(gen)) unawaited(_refreshBlockStatus());
        });
      }

      // Aislar fallo de carga de plantillas para no impedir leer el historial.
      if (role == UserRole.coach &&
          coachId != null &&
          _getQuickReplies != null) {
        try {
          _quickReplies = await _getQuickReplies(coachId!);
          _quickRepliesError = null;
        } catch (_) {
          _quickRepliesError = 'No pudimos cargar tus plantillas rápidas.';
        }
        if (!_isCurrentInit(gen)) return;
      }

      await _markReadSafely();
      if (!_isCurrentInit(gen)) return;

      final firstEmission = Completer<void>();
      _subscription = _watchMessages(conversationId, readerId: currentProfileId)
          .listen(
            (list) {
              if (!_isCurrentInit(gen)) return;
              _messageRevision++;
              _messages = list;
              _errorMessage = null;
              _canSend = true;
              _isLoading = false;
              if (!firstEmission.isCompleted) firstEmission.complete();
              _safeNotify();
              if (list.any(
                (m) => m.senderId != currentProfileId && !m.isRead,
              )) {
                unawaited(_markReadSafely());
              }
            },
            onError: (Object error, StackTrace _) {
              if (!_isCurrentInit(gen)) return;
              _isLoading = false;
              _canSend = false;
              _messages = const [];
              _errorMessage = error is StateError
                  ? 'No tienes permiso para acceder a esta conversación.'
                  : 'No pudimos cargar los mensajes. Intenta de nuevo.';
              if (!firstEmission.isCompleted) firstEmission.complete();
              _safeNotify();
            },
            onDone: () {
              if (!_isCurrentInit(gen)) return;
              if (!firstEmission.isCompleted) {
                _isLoading = false;
                _canSend = false;
                _errorMessage =
                    'La conexión del chat se cerró antes de cargar los mensajes. Intenta de nuevo.';
                firstEmission.complete();
                _safeNotify();
              }
            },
          );

      if (_getMessages != null) {
        _mediaRefreshTimer = Timer.periodic(const Duration(seconds: 45), (_) {
          unawaited(_refreshMedia(gen));
        });
      }
      try {
        await firstEmission.future.timeout(initialLoadTimeout);
      } on TimeoutException {
        if (!_isCurrentInit(gen)) return;
        await _subscription?.cancel();
        _subscription = null;
        _isLoading = false;
        _canSend = false;
        _errorMessage =
            'La conexión del chat tardó demasiado. Intenta de nuevo.';
        _safeNotify();
      }
    } on StateError {
      if (!_isCurrentInit(gen)) return;
      _isLoading = false;
      _canSend = false;
      _messages = const [];
      _errorMessage = 'No tienes permiso para acceder a esta conversación.';
      _safeNotify();
    } catch (_) {
      if (!_isCurrentInit(gen)) return;
      _isLoading = false;
      _canSend = false;
      _errorMessage = 'No pudimos abrir esta conversación. Intenta de nuevo.';
      _safeNotify();
    }
  }

  Future<void> refreshMedia() => _refreshMedia(_initGeneration);

  Future<void> _refreshMedia(int generation) async {
    if (!_messages.any((message) => message.imageUrl != null)) return;
    final revision = _messageRevision;
    try {
      final messages = await _getMessages!(
        _activeConversationId,
        readerId: currentProfileId,
      );
      if (!_isCurrentInit(generation) || revision != _messageRevision) return;
      _messages = messages;
      _messageRevision++;
      if (_errorMessage ==
          'No pudimos actualizar las imágenes. Intenta de nuevo.') {
        _errorMessage = null;
        _canSend = true;
      }
      _safeNotify();
    } catch (_) {
      if (!_isCurrentInit(generation)) return;
      _errorMessage = 'No pudimos actualizar las imágenes. Intenta de nuevo.';
      _canSend = false;
      _safeNotify();
    }
  }

  Future<void> _markReadSafely() async {
    try {
      await _markMessagesRead(
        conversationId: _activeConversationId,
        readerId: currentProfileId,
      );
    } catch (_) {
      // Si el usuario no participa aún, ignoramos silenciosamente.
    }
  }

  Future<void> dismissSafetyNotice() async {
    _showSafetyNotice = false;
    _safeNotify();
    await _preferences.setBool(PrefKeys.chatSafetyNoticeSeen, true);
  }

  String get _activeConversationId => _conversation?.id ?? conversationId;

  Future<String> _ensureDirectConversationIfNeeded() async {
    if (_conversation != null) return _conversation!.id;
    if (role == UserRole.student &&
        _coachId != null &&
        _openDirectConversation != null) {
      final opened = await _openDirectConversation(
        studentId: currentProfileId,
        coachId: _coachId!,
        inquiredPlanId: _explicitPlanId,
        inquiredPlanTitle: _explicitPlanTitle,
      );
      _conversation = opened;
      await _subscription?.cancel();
      _subscription = _watchMessages(opened.id, readerId: currentProfileId)
          .listen((list) {
            _messages = list;
            _errorMessage = null;
            _safeNotify();
          });
      return opened.id;
    }
    return conversationId;
  }

  Future<bool> sendText(String rawText) async {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty || !canSend || _isSending) return false;
    if (trimmed.length > 2000) {
      _sendError = 'El mensaje no puede superar los 2000 caracteres.';
      _safeNotify();
      return false;
    }

    _discardPendingUpload();
    _isSending = true;
    _sendError = null;
    _failedTextDraft = null;
    _failedImageDraft = null;
    _failedImageCaption = null;
    _safeNotify();

    try {
      final targetConvId = await _ensureDirectConversationIfNeeded();
      final result = await _sendChatMessage(
        conversationId: targetConvId,
        senderId: currentProfileId,
        text: trimmed,
      );
      if (result == null) {
        _sendError = 'El mensaje no es válido.';
        return false;
      }
      return true;
    } catch (_) {
      _failedTextDraft = trimmed;
      _sendError = 'No pudimos enviar el mensaje. Toca Reintentar.';
      return false;
    } finally {
      _isSending = false;
      _safeNotify();
    }
  }

  void _discardPendingUpload() {
    final pending = _failedUploadedMedia;
    _failedUploadedMedia = null;
    if (pending != null) {
      unawaited(_sendChatImageMessage.discardUpload(pending.storagePath));
    }
  }

  Future<bool> sendImage(PickedMediaFile file, {String caption = ''}) async {
    return _sendImageInternal(file, caption: caption, reusedUpload: null);
  }

  Future<bool> _sendImageInternal(
    PickedMediaFile file, {
    required String caption,
    MediaUploadResult? reusedUpload,
  }) async {
    if (!canSend || _isSending) return false;

    if (reusedUpload == null) {
      _discardPendingUpload();
    }
    _isSending = true;
    _sendError = null;
    _failedTextDraft = null;
    _failedImageDraft = null;
    _failedImageCaption = null;
    _safeNotify();

    MediaUploadResult? uploaded = reusedUpload;
    try {
      final targetConvId = await _ensureDirectConversationIfNeeded();
      uploaded ??= await _sendChatImageMessage.uploadImage(
        senderId: currentProfileId,
        fileName: file.fileName,
        bytes: file.bytes,
      );
      await _sendChatImageMessage.sendUploadedImage(
        conversationId: targetConvId,
        senderId: currentProfileId,
        imageUrl: uploaded.url,
        caption: caption,
      );
      _failedUploadedMedia = null;
      return true;
    } catch (_) {
      _failedImageDraft = file;
      _failedImageCaption = caption;
      _failedUploadedMedia = uploaded;
      _sendError = 'No pudimos enviar la imagen. Toca Reintentar.';
      return false;
    } finally {
      _isSending = false;
      _safeNotify();
    }
  }

  Future<bool> retryLastSend() async {
    if (_failedImageDraft != null) {
      final img = _failedImageDraft!;
      final caption = _failedImageCaption ?? '';
      final uploaded = _failedUploadedMedia;
      return _sendImageInternal(img, caption: caption, reusedUpload: uploaded);
    }
    if (_failedTextDraft != null) {
      final draft = _failedTextDraft!;
      return sendText(draft);
    }
    return false;
  }

  void clearSendError() {
    _discardPendingUpload();
    _sendError = null;
    _failedTextDraft = null;
    _failedImageDraft = null;
    _failedImageCaption = null;
    _safeNotify();
  }

  Future<QuickReplyTemplate?> createQuickReply({
    required String title,
    required String body,
  }) async {
    if (coachId == null || _createQuickReply == null) return null;
    final created = await _createQuickReply(
      coachId: coachId!,
      title: title,
      body: body,
    );
    _quickReplies = [..._quickReplies, created];
    _quickRepliesError = null;
    _safeNotify();
    try {
      await reloadQuickReplies();
    } catch (_) {
      // Plantilla ya creada y reflejada localmente.
    }
    return created;
  }

  Future<QuickReplyTemplate?> updateQuickReply({
    required String templateId,
    required String title,
    required String body,
  }) async {
    if (coachId == null || _updateQuickReply == null) return null;
    final updated = await _updateQuickReply(
      coachId: coachId!,
      templateId: templateId,
      title: title,
      body: body,
    );
    _quickReplies = [
      for (final t in _quickReplies) t.id == updated.id ? updated : t,
    ];
    _quickRepliesError = null;
    _safeNotify();
    try {
      await reloadQuickReplies();
    } catch (_) {
      // Plantilla ya actualizada y reflejada localmente.
    }
    return updated;
  }

  Future<void> deleteQuickReply(String templateId) async {
    if (coachId == null || _deleteQuickReply == null) return;
    await _deleteQuickReply(coachId: coachId!, templateId: templateId);
    _quickReplies = _quickReplies.where((t) => t.id != templateId).toList();
    _quickRepliesError = null;
    _safeNotify();
    try {
      await reloadQuickReplies();
    } catch (_) {
      // Plantilla ya eliminada localmente.
    }
  }

  Future<void> reloadQuickReplies() async {
    if (coachId == null || _getQuickReplies == null) return;
    _quickReplies = await _getQuickReplies(coachId!);
    _safeNotify();
  }

  Future<void> reportConversation({
    required ReportReason reason,
    String? details,
  }) async {
    await _reportContent(
      reporterId: currentProfileId,
      targetId: _activeConversationId,
      targetType: ReportTargetType.conversation,
      reason: reason,
      details: details,
    );
  }

  Future<void> reportMessage({
    required String messageId,
    required ReportReason reason,
    String? details,
  }) async {
    final exists = _messages.any((m) => m.id == messageId);
    if (!exists) {
      throw ArgumentError('El mensaje seleccionado no pertenece a este chat.');
    }
    await _reportContent(
      reporterId: currentProfileId,
      targetId: messageId,
      targetType: ReportTargetType.message,
      reason: reason,
      details: details,
    );
  }

  Future<void> _refreshBlockStatus() async {
    final other = _otherProfileId;
    if (other == null) {
      _blockedByMe = false;
      _blockedByOther = false;
      return;
    }
    try {
      final myBlocked = await _getBlockedUsers(currentProfileId);
      final blockedByMe = myBlocked.contains(other);
      var blockedByOther = false;
      if (!blockedByMe && _isBlockedBetween != null) {
        blockedByOther = await _isBlockedBetween(
          userA: currentProfileId,
          userB: other,
        );
      }
      if (blockedByMe != _blockedByMe || blockedByOther != _blockedByOther) {
        _blockedByMe = blockedByMe;
        _blockedByOther = blockedByOther;
        _safeNotify();
      }
    } catch (_) {
      // Mantiene el último estado de bloqueo conocido si falla una actualización.
    }
  }

  Future<bool> blockOtherUser() async {
    final targetId = _otherProfileId;
    if (targetId == null || _blockedByMe) return false;
    await _blockUser(blockerId: currentProfileId, blockedUserId: targetId);
    _blockedByMe = true;
    _safeNotify();
    return true;
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _initGeneration++;
    _disposed = true;
    _mediaRefreshTimer?.cancel();
    _discardPendingUpload();
    unawaited(_subscription?.cancel());
    unawaited(_blocksSubscription?.cancel());
    super.dispose();
  }
}
