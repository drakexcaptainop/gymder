import 'dart:convert';

import '../../domain/services/moderation_service.dart';

import 'aws_api_client.dart';
import 'aws_json.dart';
import 'aws_validation.dart';
import 'realtime_transport.dart';

class AwsModerationService implements ModerationService {
  AwsModerationService(
    this._api, {
    RealtimeTransport realtime = const PollingRealtimeTransport(),
    this.listPollInterval = const Duration(seconds: 15),
  }) : _realtime = realtime;

  final AwsApiClient _api;
  final RealtimeTransport _realtime;
  final Duration listPollInterval;

  @override
  Future<ModerationReport> reportContent({
    required String reporterId,
    required String targetId,
    required ReportTargetType targetType,
    required ReportReason reason,
    String? details,
  }) async {
    await requireAwsActor(_api, reporterId);
    if (targetId.trim().isEmpty || reporterId == targetId) {
      throw ArgumentError('Reporte inválido');
    }
    return decodeModerationReport(
      await _api.call('moderation', 'reportContent', {
        'reporterId': reporterId,
        'targetId': targetId,
        'targetType': targetType.name,
        'reason': reason.name,
        'details': awsOptionalText(details),
      }),
    );
  }

  @override
  Future<void> blockUser({
    required String blockerId,
    required String blockedUserId,
  }) async {
    await requireAwsActor(_api, blockerId);
    if (blockedUserId.trim().isEmpty) {
      throw ArgumentError('Usuario obligatorio');
    }
    if (blockerId == blockedUserId) throw ArgumentError('No puedes bloquearte');
    await _api.call('moderation', 'blockUser', {
      'blockerId': blockerId,
      'blockedUserId': blockedUserId,
    });
  }

  @override
  Future<void> unblockUser({
    required String blockerId,
    required String blockedUserId,
  }) async {
    await requireAwsActor(_api, blockerId);
    await _api.call('moderation', 'unblockUser', {
      'blockerId': blockerId,
      'blockedUserId': blockedUserId,
    });
  }

  @override
  Future<Set<String>> getBlockedUserIds(String blockerId) async {
    await requireAwsActor(_api, blockerId);
    return awsList(
      await _api.call('moderation', 'getBlockedUserIds', {
        'blockerId': blockerId,
      }),
      awsString,
    ).toSet();
  }

  @override
  Future<Set<String>> getMutuallyBlockedUserIds(String userId) async {
    await requireAwsActor(_api, userId);
    return awsList(
      await _api.call('moderation', 'getMutuallyBlockedUserIds', {
        'userId': userId,
      }),
      awsString,
    ).toSet();
  }

  @override
  Future<bool> isBlocked({
    required String blockerId,
    required String targetUserId,
  }) async {
    await requireAwsActor(_api, blockerId);
    return awsBool(
      await _api.call('moderation', 'isBlocked', {
        'blockerId': blockerId,
        'targetUserId': targetUserId,
      }),
    );
  }

  @override
  Future<bool> isBlockedBetween({
    required String userA,
    required String userB,
  }) async {
    final actor = await requireAwsActor(_api);
    if (userA != actor && userB != actor) {
      throw StateError('Identidad incorrecta');
    }
    return awsBool(
      await _api.call('moderation', 'isBlockedBetween', {
        'userA': userA,
        'userB': userB,
      }),
    );
  }

  @override
  Future<List<ModerationReport>> getReportsByUser(String reporterId) async {
    await requireAwsActor(_api, reporterId);
    return awsList(
      await _api.call('moderation', 'getReportsByUser', {
        'reporterId': reporterId,
      }),
      decodeModerationReport,
    );
  }

  @override
  Stream<void> get onBlocksChanged async* {
    final actor = await _api.currentUserId;
    if (actor == null) return;
    String? previous;
    final snapshots = _realtime
        .watch(() async {
          if (await _api.currentUserId != actor) return null;
          final ids = await getMutuallyBlockedUserIds(actor);
          return jsonEncode(ids.toList()..sort());
        }, interval: listPollInterval)
        .handleError((Object _) {});
    await for (final next in snapshots) {
      if (next == null) return;
      final changed = previous != null && previous != next;
      previous = next;
      if (changed) yield null;
    }
  }
}
