import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/services/moderation_service.dart';
import '../supabase_chat_support.dart';

class SupabaseModerationService implements ModerationService {
  final SupabaseClient client;
  final _changes = StreamController<void>.broadcast();
  SupabaseModerationService(this.client);
  Future<String> _profile(String id) async {
    final coach = await client
        .from('coaches')
        .select('profile_id')
        .eq('id', id)
        .maybeSingle();
    if (coach != null) return coach['profile_id'] as String;
    // Un coach bloqueado ya no es visible: se resuelve con la función dedicada.
    final blocked = await client.rpc(
      'blocked_coach_profile',
      params: {'p_coach_id': id},
    );
    return blocked as String? ?? id;
  }

  ModerationReport _map(Map<String, dynamic> r) => ModerationReport(
    id: r['id'],
    reporterId: r['reporter_id'],
    targetId: r['target_id'],
    targetType: ReportTargetType.values.firstWhere(
      (v) => chatSnake(v.name) == r['target_type'],
    ),
    reason: ReportReason.values.firstWhere(
      (v) => chatSnake(v.name) == r['reason'],
    ),
    details: r['details'],
    createdAt: chatDate(r['created_at']),
  );
  @override
  Future<ModerationReport> reportContent({
    required String reporterId,
    required String targetId,
    required ReportTargetType targetType,
    required ReportReason reason,
    String? details,
  }) => chatRequest(() async {
    chatActor(client, reporterId);
    if (targetId.trim().isEmpty || reporterId == targetId)
      throw ArgumentError('Reporte inválido');
    if (targetType == ReportTargetType.coachProfile &&
        await _profile(targetId) == reporterId)
      throw ArgumentError('No puedes reportarte a ti mismo');
    final trimmed = details?.trim();
    final row = await client
        .from('moderation_reports')
        .insert({
          'reporter_id': reporterId,
          'target_id': targetId,
          'target_type': chatSnake(targetType.name),
          'reason': chatSnake(reason.name),
          'details': trimmed == null || trimmed.isEmpty ? null : trimmed,
        })
        .select()
        .maybeSingle();
    if (row == null) throw StateError('Recurso no visible');
    return _map(row);
  });
  @override
  Future<void> blockUser({
    required String blockerId,
    required String blockedUserId,
  }) => chatRequest(() async {
    chatActor(client, blockerId);
    if (blockedUserId.trim().isEmpty)
      throw ArgumentError('Usuario obligatorio');
    final target = await _profile(blockedUserId);
    if (target == blockerId) throw ArgumentError('No puedes bloquearte');
    await client
        .from('blocked_users')
        .upsert(
          {'blocker_id': blockerId, 'blocked_id': target},
          onConflict: 'blocker_id,blocked_id',
          ignoreDuplicates: true,
        );
    _changes.add(null);
  });
  @override
  Future<void> unblockUser({
    required String blockerId,
    required String blockedUserId,
  }) => chatRequest(() async {
    chatActor(client, blockerId);
    final target = await _profile(blockedUserId);
    await client
        .from('blocked_users')
        .delete()
        .eq('blocker_id', blockerId)
        .eq('blocked_id', target);
    _changes.add(null);
  });
  @override
  Future<Set<String>> getBlockedUserIds(String blockerId) =>
      chatRequest(() async {
        chatActor(client, blockerId);
        final result = <String>{};
        const size = 500;
        for (var offset = 0; ; offset += size) {
          final rows = await client
              .from('blocked_users')
              .select('blocked_id')
              .eq('blocker_id', blockerId)
              .order('blocked_id', ascending: true)
              .range(offset, offset + size - 1);
          result.addAll(rows.map((r) => r['blocked_id'] as String));
          if (rows.length < size) return result;
        }
      });
  @override
  Future<Set<String>> getMutuallyBlockedUserIds(String userId) =>
      chatRequest(() async {
        chatActor(client, userId);
        final rows = await client.rpc('get_mutual_blocks') as List;
        return rows.map((r) => r['profile_id'] as String).toSet();
      });
  @override
  Future<bool> isBlocked({
    required String blockerId,
    required String targetUserId,
  }) async => (await getBlockedUserIds(
    blockerId,
  )).contains(await _profile(targetUserId));
  @override
  Future<bool> isBlockedBetween({
    required String userA,
    required String userB,
  }) async {
    final actor = chatActor(client);
    if (userA != actor && userB != actor)
      throw StateError('Identidad incorrecta');
    final target = await _profile(userA == actor ? userB : userA);
    return (await getMutuallyBlockedUserIds(actor)).contains(target);
  }

  @override
  Future<List<ModerationReport>> getReportsByUser(String reporterId) =>
      chatRequest(() async {
        chatActor(client, reporterId);
        final all = <ModerationReport>[];
        const size = 500;
        for (var offset = 0; ; offset += size) {
          final rows = await client
              .from('moderation_reports')
              .select()
              .eq('reporter_id', reporterId)
              .order('created_at', ascending: false)
              .order('id', ascending: false)
              .range(offset, offset + size - 1);
          all.addAll(rows.map(_map));
          if (rows.length < size) return all;
        }
      });
  @override
  Stream<void> get onBlocksChanged => Stream.multi((out) {
    RealtimeChannel? channel;
    StreamSubscription<void>? local;
    _ResumeObserver? observer;
    var closed = false;
    Future<void> refresh() async {
      try {
        final actor = chatActor(client);
        await getMutuallyBlockedUserIds(actor);
        if (!closed) out.add(null);
      } catch (e, s) {
        if (!closed) out.addError(e, s);
      }
    }

    try {
      final actor = chatActor(client);
      local = _changes.stream.listen((_) {
        if (!closed) out.add(null);
      });
      observer = _ResumeObserver(() => unawaited(refresh()));
      WidgetsBinding.instance.addObserver(observer);
      channel = client
          .channel('chat-blocks-${identityHashCode(out)}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'blocked_users',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'blocker_id',
              value: actor,
            ),
            callback: (_) {
              if (!closed) out.add(null);
            },
          )
          .subscribe((status, error) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              unawaited(refresh());
            }
          });
    } catch (e, s) {
      out.addError(e, s);
    }
    out.onCancel = () async {
      closed = true;
      if (observer != null) WidgetsBinding.instance.removeObserver(observer);
      await local?.cancel();
      if (channel != null) await client.removeChannel(channel);
    };
  });
}

class _ResumeObserver extends WidgetsBindingObserver {
  final void Function() onResume;
  _ResumeObserver(this.onResume);
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) onResume();
  }
}
