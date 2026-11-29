import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../application/chat/chat_use_cases.dart';
import '../../../application/moderation/moderation_use_cases.dart';
import '../../../domain/models/conversation.dart';

/// Controlador de la bandeja de conversaciones compartida (§7.6 y §8.3).
class MessagesListController extends ChangeNotifier {
  final GetConversationSummaries _getSummaries;
  final GetBlockedUsers _getBlockedUsers;
  final GetMutuallyBlockedUsers? _getMutuallyBlockedUsers;
  final String profileId;
  StreamSubscription<void>? _blocksSub;
  StreamSubscription<String>? _conversationsSub;

  MessagesListController({
    required GetConversationSummaries getSummaries,
    required GetBlockedUsers getBlockedUsers,
    GetMutuallyBlockedUsers? getMutuallyBlockedUsers,
    Stream<void>? onBlocksChanged,
    Stream<String>? onConversationsChanged,
    required this.profileId,
  }) : _getSummaries = getSummaries,
       _getBlockedUsers = getBlockedUsers,
       _getMutuallyBlockedUsers = getMutuallyBlockedUsers {
    if (onBlocksChanged != null) {
      _blocksSub = onBlocksChanged.listen((_) {
        if (!_disposed) unawaited(load());
      });
    }
    if (onConversationsChanged != null) {
      _conversationsSub = onConversationsChanged.listen((_) {
        if (!_disposed) unawaited(load());
      });
    }
  }

  List<ConversationSummary> _summaries = const [];
  bool _isLoading = false;
  String? _errorMessage;
  bool _disposed = false;

  List<ConversationSummary> get summaries => _summaries;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isEmpty => !_isLoading && _errorMessage == null && _summaries.isEmpty;

  int get totalUnreadCount =>
      _summaries.fold<int>(0, (acc, item) => acc + item.unreadCount);

  Future<void> load() async {
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    try {
      final results = await Future.wait([
        _getSummaries(profileId),
        _getMutuallyBlockedUsers != null
            ? _getMutuallyBlockedUsers(profileId)
            : _getBlockedUsers(profileId),
      ]);
      final allSummaries = results[0] as List<ConversationSummary>;
      final blocked = results[1] as Set<String>;
      _summaries = allSummaries
          .where((s) => !blocked.contains(s.otherProfileId))
          .toList(growable: false);
    } catch (_) {
      _errorMessage = 'No pudimos cargar tus conversaciones. Intenta de nuevo.';
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_blocksSub?.cancel());
    unawaited(_conversationsSub?.cancel());
    super.dispose();
  }
}
