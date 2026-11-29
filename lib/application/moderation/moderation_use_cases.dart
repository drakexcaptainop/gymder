import '../../domain/services/moderation_service.dart';

/// Reporta un perfil, anuncio o mensaje (§7.3, §11, App Store 1.2).
class ReportContent {
  final ModerationService _service;

  const ReportContent(this._service);

  Future<ModerationReport> call({
    required String reporterId,
    required String targetId,
    required ReportTargetType targetType,
    required ReportReason reason,
    String? details,
  }) => _service.reportContent(
    reporterId: reporterId,
    targetId: targetId,
    targetType: targetType,
    reason: reason,
    details: details,
  );
}

/// Bloquea a un usuario o coach para que desaparezca del feed y bandejas.
class BlockUser {
  final ModerationService _service;

  const BlockUser(this._service);

  Future<void> call({
    required String blockerId,
    required String blockedUserId,
  }) => _service.blockUser(blockerId: blockerId, blockedUserId: blockedUserId);
}

/// Desbloquea a un usuario previamente bloqueado.
class UnblockUser {
  final ModerationService _service;

  const UnblockUser(this._service);

  Future<void> call({
    required String blockerId,
    required String blockedUserId,
  }) =>
      _service.unblockUser(blockerId: blockerId, blockedUserId: blockedUserId);
}

/// Lista los IDs bloqueados por un usuario.
class GetBlockedUsers {
  final ModerationService _service;

  const GetBlockedUsers(this._service);

  Future<Set<String>> call(String blockerId) =>
      _service.getBlockedUserIds(blockerId);
}

/// Lista los IDs con bloqueo bilateral respecto a un usuario.
class GetMutuallyBlockedUsers {
  final ModerationService _service;

  const GetMutuallyBlockedUsers(this._service);

  Future<Set<String>> call(String userId) =>
      _service.getMutuallyBlockedUserIds(userId);
}

/// Verifica si existe bloqueo en cualquiera de los dos sentidos entre dos perfiles.
class IsBlockedBetween {
  final ModerationService _service;

  const IsBlockedBetween(this._service);

  Future<bool> call({required String userA, required String userB}) =>
      _service.isBlockedBetween(userA: userA, userB: userB);
}
