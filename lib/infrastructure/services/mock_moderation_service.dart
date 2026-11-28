import '../../domain/services/moderation_service.dart';

class MockModerationService implements ModerationService {
  final DateTime Function() _clock;
  final List<ModerationReport> _reports = [];
  final Map<String, Set<String>> _blockedByUser = {};
  int _reportSequence = 0;

  MockModerationService({DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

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
  }

  @override
  Future<void> unblockUser({
    required String blockerId,
    required String blockedUserId,
  }) async {
    _blockedByUser[blockerId]?.remove(blockedUserId);
  }

  @override
  Future<Set<String>> getBlockedUserIds(String blockerId) async {
    return Set.unmodifiable(_blockedByUser[blockerId] ?? const <String>{});
  }

  @override
  Future<bool> isBlocked({
    required String blockerId,
    required String targetUserId,
  }) async {
    return _blockedByUser[blockerId]?.contains(targetUserId) ?? false;
  }

  @override
  Future<List<ModerationReport>> getReportsByUser(String reporterId) async {
    final list = _reports.where((r) => r.reporterId == reporterId).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }
}
