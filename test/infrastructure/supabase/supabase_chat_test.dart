import 'dart:convert';
import 'dart:async';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:gymder/domain/services/media_storage.dart';
import 'package:gymder/domain/services/moderation_service.dart';
import 'package:gymder/domain/services/push_notification_service.dart';
import 'package:gymder/infrastructure/repositories/supabase_chat_repository.dart';
import 'package:gymder/infrastructure/repositories/supabase_notification_repository.dart';
import 'package:gymder/infrastructure/repositories/supabase_quick_reply_repository.dart';
import 'package:gymder/infrastructure/services/supabase_moderation_service.dart';
import 'package:gymder/infrastructure/services/supabase_push_notification_service.dart';

const actor = '00000000-0000-4000-8000-000000000001';
const stamp = '2026-11-01T00:00:00Z';

class FakeMedia extends MediaStorage {
  @override
  Future<String?> resolveDisplayUrl(String url) async => 'signed:$url';
  @override
  Future<MediaUploadResult> uploadMedia({
    required String ownerId,
    required String fileName,
    required MediaType mediaType,
    required List<int> bytes,
    String folder = 'general',
  }) => throw UnimplementedError();
  @override
  Future<void> deleteMedia(String storagePath) => throw UnimplementedError();
}

class _Socket implements WebSocketChannel {
  final controller = StreamController<dynamic>();
  final socketSink = _Sink();
  @override
  Stream<dynamic> get stream => controller.stream;
  @override
  WebSocketSink get sink => socketSink;
  @override
  Future<void> get ready => Future.value();
  @override
  String? get protocol => null;
  @override
  int? get closeCode => null;
  @override
  String? get closeReason => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sink implements WebSocketSink {
  final controller = StreamController<dynamic>();
  @override
  void add(dynamic event) => controller.add(event);
  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      controller.addError(error, stackTrace);
  @override
  Future<void> addStream(Stream<dynamic> stream) =>
      controller.addStream(stream);
  @override
  Future<void> close([int? closeCode, String? closeReason]) =>
      controller.close();
  @override
  Future<void> get done => controller.done;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SupabaseClient client;
  late List<http.Request> requests;
  late List<http.Response> replies;
  http.Response json(
    Object? data, [
    int status = 200,
    Map<String, String>? headers,
  ]) => http.Response(
    jsonEncode(data),
    status,
    headers: {'content-type': 'application/json', ...?headers},
  );
  setUp(() async {
    requests = [];
    replies = [];
    client = SupabaseClient(
      'http://localhost:54321',
      'test-key',
      httpClient: MockClient((req) async {
        if (req.url.path.endsWith('/token'))
          return json({
            'access_token': 'test-token',
            'refresh_token': 'test-refresh',
            'token_type': 'bearer',
            'expires_in': 3600,
            'user': {
              'id': actor,
              'aud': 'authenticated',
              'created_at': stamp,
              'app_metadata': {},
              'user_metadata': {},
            },
          });
        requests.add(req);
        if (replies.isEmpty)
          throw StateError('Unexpected request: ${req.method} ${req.url}');
        final reply = replies.removeAt(0);
        return http.Response.bytes(
          reply.bodyBytes,
          reply.statusCode,
          headers: reply.headers,
          request: req,
        );
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      realtimeClientOptions: RealtimeClientOptions(
        transport: (_, __) => _Socket(),
        timeout: const Duration(milliseconds: 50),
        disconnectOnEmptyChannelsAfter: Duration.zero,
      ),
    );
    await client.auth.signInWithPassword(
      email: 'test@example.invalid',
      password: 'test-password',
    );
  });
  tearDown(() async {
    await client.dispose();
  });
  Map<String, dynamic> body(http.Request r) =>
      jsonDecode(r.body) as Map<String, dynamic>;
  test('quick replies validate, order, create, update and delete', () async {
    final repo = SupabaseQuickReplyRepository(client);
    final row = {
      'id': 'q',
      'coach_id': 'c',
      'title': 'Hola',
      'body': 'Texto',
      'sort_order': 2,
      'created_at': stamp,
      'updated_at': stamp,
    };
    replies.add(json([row]));
    expect((await repo.getTemplates('c')).single.title, 'Hola');
    expect(
      requests.last.url.queryParameters['order'],
      'sort_order.asc.nullslast,created_at.asc.nullslast,id.asc.nullslast',
    );
    replies.addAll([
      json([
        {'sort_order': 1},
      ]),
      json(row),
    ]);
    expect(
      (await repo.createTemplate(
        coachId: 'c',
        title: ' Hola ',
        body: ' Texto ',
      )).sortOrder,
      2,
    );
    expect(body(requests.last), {
      'coach_id': 'c',
      'title': 'Hola',
      'body': 'Texto',
      'sort_order': 2,
    });
    replies.add(json(null, 406));
    await expectLater(
      repo.updateTemplate(coachId: 'c', templateId: 'q', title: 'a', body: 'b'),
      throwsA(isA<PostgrestException>()),
    );
    replies.add(json([]));
    await expectLater(
      repo.deleteTemplate(coachId: 'c', templateId: 'q'),
      throwsStateError,
    );
    replies.add(http.Response('', 204));
    await repo.deleteAllTemplates('c');
    await expectLater(
      repo.createTemplate(coachId: 'c', title: ' ', body: 'b'),
      throwsArgumentError,
    );
  });
  test(
    'notifications and push tokens use session and expected filters',
    () async {
      final n = SupabaseNotificationRepository(
        client,
        clock: () => DateTime.utc(2026),
      );
      replies.add(
        json([
          {
            'id': 'n',
            'recipient_id': actor,
            'notification_type': 'review_created',
            'contact_request_id': null,
            'review_id': 'r',
            'created_at': stamp,
            'read_at': null,
          },
        ]),
      );
      expect((await n.getNotifications(actor)).single.reviewId, 'r');
      replies.add(json([], 200, {'content-range': '0-0/3'}));
      expect(await n.getUnreadCount(actor), 3);
      replies.add(http.Response('', 204));
      await n.markAsRead('n');
      expect(requests.last.url.queryParameters['read_at'], 'is.null');
      final p = SupabasePushNotificationService(client);
      replies.add(http.Response('', 201));
      await p.registerToken(
        userId: actor,
        token: ' tok ',
        platform: PushPlatform.ios,
      );
      expect(body(requests.last), {
        'user_id': actor,
        'token': 'tok',
        'platform': 'ios',
      });
      expect(requests.last.url.queryParameters['on_conflict'], 'user_id,token');
      replies.add(
        json([
          {'token': 'tok'},
        ]),
      );
      expect(await p.getRegisteredToken(actor), 'tok');
      replies.add(http.Response('', 204));
      await p.unregisterToken(userId: actor, token: 'tok');
      await expectLater(n.getNotifications('other'), throwsStateError);
    },
  );
  test(
    'moderation maps reports, blocks profile IDs and translates errors',
    () async {
      final m = SupabaseModerationService(client);
      final report = {
        'id': 'r',
        'reporter_id': actor,
        'target_id': 'ad',
        'target_type': 'ad',
        'reason': 'misleading_ad',
        'details': null,
        'created_at': stamp,
      };
      replies.add(json(report));
      expect(
        (await m.reportContent(
          reporterId: actor,
          targetId: 'ad',
          targetType: ReportTargetType.ad,
          reason: ReportReason.misleadingAd,
        )).reason,
        ReportReason.misleadingAd,
      );
      expect(body(requests.last)['reason'], 'misleading_ad');
      replies.addAll([
        json({'profile_id': 'other'}),
        http.Response('', 201),
      ]);
      await m.blockUser(blockerId: actor, blockedUserId: 'coach');
      expect(body(requests.last)['blocked_id'], 'other');
      replies.addAll([json(null), http.Response('', 204)]);
      await m.unblockUser(blockerId: actor, blockedUserId: 'other');
      replies.add(
        json([
          {'blocked_id': 'other'},
        ]),
      );
      expect(await m.getBlockedUserIds(actor), {'other'});
      replies.add(
        json([
          {'profile_id': 'other'},
        ]),
      );
      expect(await m.getMutuallyBlockedUserIds(actor), {'other'});
      replies.add(json([report]));
      expect((await m.getReportsByUser(actor)).single.id, 'r');
      replies.add(json({'code': '42501', 'message': 'denied'}, 403));
      await expectLater(m.getReportsByUser(actor), throwsStateError);
      replies.add(json({'code': 'XX000', 'message': 'unknown'}, 400));
      await expectLater(
        m.getReportsByUser(actor),
        throwsA(isA<PostgrestException>()),
      );
      await expectLater(
        m.blockUser(blockerId: actor, blockedUserId: ''),
        throwsArgumentError,
      );
    },
  );
  test('chat maps rows, signs image and protects identity', () async {
    final c = SupabaseChatRepository(
      client,
      FakeMedia(),
      clock: () => DateTime.utc(2026),
    );
    final conv = {
      'id': 'c',
      'student_id': actor,
      'coach_id': 'coach',
      'origin': 'direct_message',
      'inquired_plan_id': null,
      'inquired_plan_title': null,
      'created_at': stamp,
    };
    final msg = {
      'id': 'm',
      'conversation_id': 'c',
      'sender_id': actor,
      'body': 'hello',
      'image_url': 'storage://chat-media/$actor/x',
      'created_at': stamp,
      'read_at': null,
    };
    replies.add(json([conv]));
    expect((await c.getConversations(actor)).single.id, 'c');
    replies.add(json(conv));
    expect((await c.getConversation('c'))!.id, 'c');
    replies.add(json(conv));
    expect(
      (await c.findConversationBetween(studentId: actor, coachId: 'coach'))!.id,
      'c',
    );
    replies.add(json(conv));
    expect(
      (await c.openDirectConversation(studentId: actor, coachId: 'coach')).id,
      'c',
    );
    expect(requests.last.url.path, endsWith('/rpc/open_direct_conversation'));
    replies.addAll([
      json(conv),
      json([msg]),
    ]);
    final messages = await c.getMessages('c');
    expect(messages.single.imageUrl, 'signed:storage://chat-media/$actor/x');
    expect(
      requests.last.url.queryParameters['order'],
      'created_at.asc.nullslast,id.asc.nullslast',
    );
    replies.add(json(msg));
    final sent = await c.sendMessage(
      conversationId: 'c',
      senderId: actor,
      text: ' hello ',
      imageUrl: 'storage://chat-media/$actor/x',
    );
    expect(sent.text, 'hello');
    expect(body(requests.last)['image_url'], 'storage://chat-media/$actor/x');
    replies.addAll([
      json(conv),
      json([
        {'id': 'm'},
      ]),
    ]);
    expect(await c.markMessagesAsRead(conversationId: 'c', readerId: actor), 1);
    expect(requests.last.url.queryParameters['read_at'], 'is.null');
    replies.add(http.Response('', 204));
    await c.deleteConversationsForCoach('coach');
    await expectLater(
      c.sendMessage(conversationId: 'c', senderId: 'other', text: 'x'),
      throwsStateError,
    );
    await expectLater(
      c.sendMessage(conversationId: 'c', senderId: actor),
      throwsArgumentError,
    );
    replies.add(json(null));
    await expectLater(c.getMessages('missing'), throwsStateError);
  });
  test(
    'realtime subscriptions are removed on cancellation without a server',
    () async {
      final chat = SupabaseChatRepository(client, FakeMedia());
      final moderation = SupabaseModerationService(client);
      final conv = {
        'id': 'c',
        'student_id': actor,
        'coach_id': 'coach',
        'origin': 'match',
        'inquired_plan_id': null,
        'inquired_plan_title': null,
        'created_at': stamp,
      };
      replies.addAll([json(conv), json([])]);
      final messages = chat.watchMessages('c').listen((_) {}, onError: (_) {});
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(client.getChannels(), hasLength(1));
      await messages.cancel();
      expect(client.getChannels(), isEmpty);
      final conversations = chat.onConversationsChanged.listen(
        (_) {},
        onError: (_) {},
      );
      expect(client.getChannels(), hasLength(1));
      await conversations.cancel();
      expect(client.getChannels(), isEmpty);
      final blocks = moderation.onBlocksChanged.listen((_) {}, onError: (_) {});
      expect(client.getChannels(), hasLength(1));
      await blocks.cancel();
      expect(client.getChannels(), isEmpty);
    },
  );
  test(
    'summaries use visible profiles, last message and unread count',
    () async {
      final c = SupabaseChatRepository(client, FakeMedia());
      final conv = {
        'id': 'c',
        'student_id': actor,
        'coach_id': 'coach',
        'origin': 'match',
        'inquired_plan_id': 'p',
        'inquired_plan_title': 'Plan',
        'created_at': stamp,
      };
      final msg = {
        'id': 'm',
        'conversation_id': 'c',
        'sender_id': 'other',
        'body': 'hello',
        'image_url': 'storage://chat-media/other/x',
        'created_at': stamp,
        'read_at': null,
      };
      replies.addAll([
        json(null),
        json([conv]),
        json({'profile_id': 'other'}),
        json({'full_name': 'Persona', 'avatar_path': 'avatar'}),
        json({'title': 'Plan actualizado'}),
        json([msg]),
        json([], 200, {'content-range': '0-0/2'}),
      ]);
      final summary = (await c.getConversationSummaries(actor)).single;
      expect(summary.otherProfileId, 'other');
      expect(summary.inquiredPlanTitle, 'Plan');
      expect(
        summary.lastMessage!.imageUrl,
        'signed:storage://chat-media/other/x',
      );
      expect(summary.unreadCount, 2);
    },
  );
  test(
    'remaining moderation queries and quick reply update respect scope',
    () async {
      final m = SupabaseModerationService(client);
      replies.addAll([
        json([
          {'blocked_id': 'other'},
        ]),
        json(null),
      ]);
      expect(
        await m.isBlocked(blockerId: actor, targetUserId: 'other'),
        isTrue,
      );
      replies.addAll([
        json(null),
        json([
          {'profile_id': 'other'},
        ]),
      ]);
      expect(await m.isBlockedBetween(userA: actor, userB: 'other'), isTrue);
      await expectLater(
        m.isBlockedBetween(userA: 'a', userB: 'b'),
        throwsStateError,
      );
      final q = SupabaseQuickReplyRepository(client);
      replies.add(
        json({
          'id': 'q',
          'coach_id': 'c',
          'title': 'A',
          'body': 'B',
          'sort_order': 0,
          'created_at': stamp,
          'updated_at': stamp,
        }),
      );
      expect(
        (await q.updateTemplate(
          coachId: 'c',
          templateId: 'q',
          title: ' A ',
          body: ' B ',
        )).title,
        'A',
      );
      expect(requests.last.url.queryParameters['coach_id'], 'eq.c');
      expect(body(requests.last), {'title': 'A', 'body': 'B'});
    },
  );
}
