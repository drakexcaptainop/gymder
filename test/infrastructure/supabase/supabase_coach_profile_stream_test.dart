import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:gymder/infrastructure/repositories/supabase_coach_profile_repository.dart';

class _Channel implements RealtimeChannel {
  late void Function(PostgresChangePayload) change;
  late void Function(RealtimeSubscribeStatus, Object?) status;
  String? table;
  String? schema;
  PostgresChangeEvent? event;
  @override
  RealtimeChannel onPostgresChanges({
    required PostgresChangeEvent event,
    String? schema,
    String? table,
    PostgresChangeFilter? filter,
    List<PostgresChangeFilter>? filters,
    List<String>? select,
    required void Function(PostgresChangePayload) callback,
  }) {
    this.event = event;
    this.table = table;
    this.schema = schema;
    change = callback;
    return this;
  }

  @override
  RealtimeChannel subscribe([
    void Function(RealtimeSubscribeStatus, Object?)? callback,
    Duration? timeout,
  ]) {
    status = callback!;
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client extends SupabaseClient {
  _Client(http.Client httpClient)
    : super(
        'http://localhost:54321',
        'test-key',
        httpClient: httpClient,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
  final fakeChannel = _Channel();
  bool removed = false;
  @override
  RealtimeChannel channel(
    String name, {
    RealtimeChannelConfig opts = const RealtimeChannelConfig(),
  }) => fakeChannel;
  @override
  Future<String> removeChannel(RealtimeChannel channel) async {
    removed = identical(channel, fakeChannel);
    return 'ok';
  }
}

PostgresChangePayload _event(
  PostgresChangeEvent type,
  String id, [
  String? updated,
]) => PostgresChangePayload(
  schema: 'public',
  table: 'coaches',
  commitTimestamp: DateTime.utc(2026),
  eventType: type,
  newRecord: type == PostgresChangeEvent.delete
      ? {}
      : {'id': id, 'updated_at': updated},
  oldRecord: type == PostgresChangeEvent.delete ? {'id': id} : {},
  errors: null,
);
void main() {
  test(
    'emite solo cambios, recupera diferencias tras reconexión y libera canal',
    () async {
      var rows = <Map<String, String>>[
        {'id': 'a', 'updated_at': '1'},
        {'id': 'b', 'updated_at': '1'},
      ];
      final client = _Client(
        MockClient(
          (req) async => http.Response(
            jsonEncode(rows),
            200,
            request: req,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      final changes = <String>[];
      final sub = SupabaseCoachProfileRepository(
        client,
      ).onProfileChanged.listen(changes.add);
      final channel = client.fakeChannel;
      expect(channel.event, PostgresChangeEvent.all);
      expect(channel.schema, 'public');
      expect(channel.table, 'coaches');
      channel.status(RealtimeSubscribeStatus.subscribed, null);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(changes, isEmpty);
      channel.change(_event(PostgresChangeEvent.update, 'a', '2'));
      await Future<void>.delayed(Duration.zero);
      expect(changes, ['a']);
      rows = [
        {'id': 'a', 'updated_at': '2'},
        {'id': 'b', 'updated_at': '3'},
        {'id': 'c', 'updated_at': '1'},
      ];
      channel.status(RealtimeSubscribeStatus.subscribed, null);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(changes, ['a', 'b', 'c']);
      channel.change(_event(PostgresChangeEvent.delete, 'a'));
      await Future<void>.delayed(Duration.zero);
      expect(changes, ['a', 'b', 'c', 'a']);
      await sub.cancel();
      expect(client.removed, isTrue);
      await client.dispose();
    },
  );
  test('reintenta captura si llega cambio durante reconexión', () async {
    final pending = Completer<http.Response>();
    var calls = 0;
    final client = _Client(
      MockClient((req) async {
        calls++;
        if (calls == 2) return pending.future;
        return http.Response(
          jsonEncode([
            {'id': 'a', 'updated_at': calls == 1 ? '1' : '2'},
          ]),
          200,
          request: req,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final changes = <String>[];
    final sub = SupabaseCoachProfileRepository(
      client,
    ).onProfileChanged.listen(changes.add);
    client.fakeChannel.status(RealtimeSubscribeStatus.subscribed, null);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    client.fakeChannel.status(RealtimeSubscribeStatus.subscribed, null);
    await Future<void>.delayed(Duration.zero);
    client.fakeChannel.change(_event(PostgresChangeEvent.update, 'a', '2'));
    pending.complete(
      http.Response(
        jsonEncode([
          {'id': 'a', 'updated_at': '1'},
        ]),
        200,
        request: http.Request('GET', Uri.parse('http://localhost/coaches')),
        headers: {'content-type': 'application/json'},
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(calls, 3);
    expect(changes, ['a']);
    await sub.cancel();
    await client.dispose();
  });
}
