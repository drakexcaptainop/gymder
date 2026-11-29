import 'dart:async';

import '../../domain/services/moderation_service.dart';

class MockModerationService implements ModerationService {
  final DateTime Function() _clock;
  final List<ModerationReport> _reports = [];
  final Map<String, Set<String>> _blockedByUser = {};
  final StreamController<void> _blocksChanged =
      StreamController<void>.broadcast();
  bool Function(String messageId)? _messageExists;
  bool Function(String conversationId)? _conversationExists;
  int _reportSequence = 0;

  MockModerationService({DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  /// Valida que los reportes de mensaje o conversación apunten a entidades válidas.
  void attachValidators({
    bool Function(String messageId)? messageExists,
    bool Function(String conversationId)? conversationExists,
  }) {
    _messageExists = messageExists;
    _conversationExists = conversationExists;
  }

  @override
  Stream<void> get onBlocksChanged => _blocksChanged.stream;

  @override
  Future<ModerationReport> reportContent({
    required String reporterId,
    required String targetId,
    required ReportTargetType targetType,
    required ReportReason reason,
    String? details,
  }) async {
    if (reporterId.trim().isEmpty || targetId.trim().isEmpty) {
      throw ArgumentError('reporterId y targetId son obligatorios');
    }
    if (reporterId == targetId) {
      throw ArgumentError('No puedes reportarte a ti mismo');
    }
    if (targetType == ReportTargetType.message &&
        _messageExists != null &&
        !_messageExists!(targetId)) {
      throw ArgumentError('El mensaje reportado no existe');
    }
    if (targetType == ReportTargetType.conversation &&
        _conversationExists != null &&
        !_conversationExists!(targetId)) {
      throw ArgumentError('La conversación reportada no existe');
    }

    _reportSequence++;
    final trimmedDetails = details?.trim();
    final report = ModerationReport(
      id: 'rep_$_reportSequence',
      reporterId: reporterId,
      targetId: targetId,
      targetType: targetType,
      reason: reason,
      details: (trimmedDetails == null || trimmedDetails.isEmpty)
          ? null
          : trimmedDetails,
      createdAt: _clock().toUtc(),
    );
    _reports.add(report);
    return report;
  }

  @override
  Future<void> blockUser({
    required String blockerId,
    required String blockedUserId,
  }) async {
    if (blockerId.trim().isEmpty || blockedUserId.trim().isEmpty) {
      throw ArgumentError('blockerId y blockedUserId son obligatorios');
    }
    if (blockerId == blockedUserId) {
      throw ArgumentError('No puedes bloquearte a ti mismo');
    }
    _blockedByUser.putIfAbsent(blockerId, () => <String>{}).add(blockedUserId);
    _blocksChanged.add(null);
  }

  @override
  Future<void> unblockUser({
    required String blockerId,
    required String blockedUserId,
  }) async {
    final removed = _blockedByUser[blockerId]?.remove(blockedUserId) ?? false;
    if (removed) _blocksChanged.add(null);
  }

  @override
  Future<Set<String>> getBlockedUserIds(String blockerId) async {
    return Set.unmodifiable(_blockedByUser[blockerId] ?? const <String>{});
  }

  @override
  Future<Set<String>> getMutuallyBlockedUserIds(String userId) async {
    final result = <String>{...?_blockedByUser[userId]};
    for (final entry in _blockedByUser.entries) {
      if (entry.value.contains(userId)) {
        result.add(entry.key);
      }
    }
    return Set.unmodifiable(result);
  }

  @override
  Future<bool> isBlocked({
    required String blockerId,
    required String targetUserId,
  }) async {
    return _blockedByUser[blockerId]?.contains(targetUserId) ?? false;
  }

  @override
  Future<bool> isBlockedBetween({
    required String userA,
    required String userB,
  }) async {
    return (_blockedByUser[userA]?.contains(userB) ?? false) ||
        (_blockedByUser[userB]?.contains(userA) ?? false);
  }

  @override
  Future<List<ModerationReport>> getReportsByUser(String reporterId) async {
    final list = _reports.where((r) => r.reporterId == reporterId).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }
}
