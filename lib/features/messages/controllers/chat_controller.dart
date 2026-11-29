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
  StreamSubscription<void>? _blocksSubscription;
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
  List<QuickReplyTemplate> _quickReplies = const [];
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

  String? get inquiredPlanTitle {
    final explicit = _explicitPlanTitle?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    return _conversation?.inquiredPlanTitle;
  }

  Future<void> init() async {
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final noticeSeen = await _preferences.getBool(
        PrefKeys.chatSafetyNoticeSeen,
        defaultValue: false,
      );
      _showSafetyNotice = !noticeSeen;

      final conv = await _getConversation(
        conversationId,
        readerId: currentProfileId,
      );
      _conversation = conv;

      if (role == UserRole.coach &&
          (_coachId == null || _coachId!.isEmpty) &&
          _getCoachIdForProfile != null) {
        _coachId = await _getCoachIdForProfile(currentProfileId);
      }

      final summaries = await _getSummaries(currentProfileId);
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
          await _subscription?.cancel();
          _subscription = null;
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
          if (coach != null) {
            openMessages = coach.openMessages && coach.isAvailable && !coach.isPaused;
            _otherProfileId ??= coach.profileId;
            _otherDisplayName ??= coach.name;
            _otherAvatarPath ??= coach.coverPhoto;
          }
        }
        await _refreshBlockStatus();
        await _blocksSubscription?.cancel();
        if (_onBlocksChanged != null) {
          _blocksSubscription = _onBlocksChanged.listen((_) {
            if (!_disposed) unawaited(_refreshBlockStatus());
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
      } else {
        _canSend = true;
        _disabledReason = null;
      }

      await _refreshBlockStatus();
      await _blocksSubscription?.cancel();
      if (_onBlocksChanged != null) {
        _blocksSubscription = _onBlocksChanged.listen((_) {
          if (!_disposed) unawaited(_refreshBlockStatus());
        });
      }

      if (role == UserRole.coach &&
          coachId != null &&
          _getQuickReplies != null) {
        _quickReplies = await _getQuickReplies(coachId!);
      }

      await _markReadSafely();

      await _subscription?.cancel();
      final firstEmission = Completer<void>();
      _subscription = _watchMessages(
        conversationId,
        readerId: currentProfileId,
      ).listen(
        (list) {
          _messages = list;
          _isLoading = false;
          if (!firstEmission.isCompleted) firstEmission.complete();
          _safeNotify();
          if (list.any((m) => m.senderId != currentProfileId && !m.isRead)) {
            unawaited(_markReadSafely());
          }
        },
        onError: (Object error, StackTrace _) {
          _isLoading = false;
          _canSend = false;
          _messages = const [];
          _errorMessage = error is StateError
              ? 'No tienes permiso para acceder a esta conversación.'
              : 'No pudimos cargar los mensajes. Intenta de nuevo.';
          if (!firstEmission.isCompleted) firstEmission.complete();
          _safeNotify();
        },
      );
      await firstEmission.future;
    } on StateError {
      _isLoading = false;
      _canSend = false;
      _messages = const [];
      _errorMessage = 'No tienes permiso para acceder a esta conversación.';
      _safeNotify();
    } catch (_) {
      _isLoading = false;
      _canSend = false;
      _errorMessage = 'No pudimos abrir esta conversación. Intenta de nuevo.';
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
      _subscription = _watchMessages(
        opened.id,
        readerId: currentProfileId,
      ).listen((list) {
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

    _isSending = true;
    _sendError = null;
    _failedTextDraft = null;
    _failedImageDraft = null;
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

  Future<bool> sendImage(PickedMediaFile file, {String caption = ''}) async {
    if (!canSend || _isSending) return false;

    _isSending = true;
    _sendError = null;
    _failedTextDraft = null;
    _failedImageDraft = null;
    _safeNotify();

    try {
      final targetConvId = await _ensureDirectConversationIfNeeded();
      await _sendChatImageMessage(
        conversationId: targetConvId,
        senderId: currentProfileId,
        fileName: file.fileName,
        bytes: file.bytes,
        caption: caption,
      );
      return true;
    } catch (_) {
      _failedImageDraft = file;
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
      return sendImage(img);
    }
    if (_failedTextDraft != null) {
      final draft = _failedTextDraft!;
      return sendText(draft);
    }
    return false;
  }

  void clearSendError() {
    _sendError = null;
    _failedTextDraft = null;
    _failedImageDraft = null;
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
    await reloadQuickReplies();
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
    await reloadQuickReplies();
    return updated;
  }

  Future<void> deleteQuickReply(String templateId) async {
    if (coachId == null || _deleteQuickReply == null) return;
    await _deleteQuickReply(coachId: coachId!, templateId: templateId);
    await reloadQuickReplies();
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
    final targetId = _otherProfileId ?? conversationId;
    await _reportContent(
      reporterId: currentProfileId,
      targetId: targetId,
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
    _disposed = true;
    unawaited(_subscription?.cancel());
    unawaited(_blocksSubscription?.cancel());
    super.dispose();
  }
}
