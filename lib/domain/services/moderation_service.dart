/// Entidad sobre la que se levanta un reporte de moderación (§7.3, §11).
enum ReportTargetType { coachProfile, studentProfile, ad, message, conversation }

/// Motivo del reporte de moderación.
enum ReportReason {
  spam,
  inappropriateContent,
  harassment,
  fakeProfile,
  misleadingAd,
  other,
}

/// Reporte registrado por un usuario.
class ModerationReport {
  final String id;
  final String reporterId;
  final String targetId;
  final ReportTargetType targetType;
  final ReportReason reason;
  final String? details;
  final DateTime createdAt;

  const ModerationReport({
    required this.id,
    required this.reporterId,
    required this.targetId,
    required this.targetType,
    required this.reason,
    this.details,
    required this.createdAt,
  });
}

/// Puerto de moderación, reportes y bloqueo de usuarios (§7.3, §11, App Store 1.2).
/// Supabase: tablas `moderation_reports` (INSERT, SELECT por `reporter_id`) y
/// `blocked_users` (INSERT, DELETE, SELECT por `blocker_id`).
abstract class ModerationService {
  /// Reporta un perfil, anuncio o mensaje.
  Future<ModerationReport> reportContent({
    required String reporterId,
    required String targetId,
    required ReportTargetType targetType,
    required ReportReason reason,
    String? details,
  });

  /// Bloquea a [blockedUserId] para [blockerId]. Los coaches bloqueados dejan
  /// de aparecer de inmediato en el feed y listados del estudiante.
  Future<void> blockUser({
    required String blockerId,
    required String blockedUserId,
  });

  /// Revierte un bloqueo previo.
  Future<void> unblockUser({
    required String blockerId,
    required String blockedUserId,
  });

  /// IDs (de perfil o coach) bloqueados por [blockerId].
  Future<Set<String>> getBlockedUserIds(String blockerId);

  /// IDs con bloqueo en cualquiera de los dos sentidos respecto a [userId].
  Future<Set<String>> getMutuallyBlockedUserIds(String userId) async =>
      getBlockedUserIds(userId);

  /// Indica si [blockerId] bloqueó a [targetUserId].
  Future<bool> isBlocked({
    required String blockerId,
    required String targetUserId,
  });

  /// Indica si existe bloqueo en cualquiera de los dos sentidos entre [userA] y [userB].
  Future<bool> isBlockedBetween({
    required String userA,
    required String userB,
  }) async {
    return await isBlocked(blockerId: userA, targetUserId: userB) ||
        await isBlocked(blockerId: userB, targetUserId: userA);
  }

  /// Emite cuando cambia cualquier relación de bloqueo.
  Stream<void> get onBlocksChanged => const Stream<void>.empty();

  /// Reportes enviados por [reporterId].
  Future<List<ModerationReport>> getReportsByUser(String reporterId);
}
