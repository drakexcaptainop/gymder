import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/infrastructure/aws/realtime_transport.dart';

void main() {
  testWidgets(
    'sondea de inmediato, pausa y detiene el temporizador al cancelar',
    (tester) async {
      const transport = PollingRealtimeTransport();
      const interval = Duration(seconds: 3);
      var calls = 0;
      final events = <int>[];
      final subscription = transport
          .watch(() async => ++calls, interval: interval)
          .listen(events.add);
      await tester.pump();
      expect(events, [1]);
      await tester.pump(interval);
      expect(events, [1, 2]);
      subscription.pause();
      await tester.pump(interval * 3);
      expect(events, [1, 2]);
      subscription.resume();
      await tester.pump();
      expect(events, [1, 2, 3]);
      unawaited(subscription.cancel());
      await tester.pump(interval * 3);
      expect(calls, 3);
    },
  );

  testWidgets('descarta la respuesta pendiente y evita peticiones solapadas', (
    tester,
  ) async {
    final pending = Completer<String>();
    const transport = PollingRealtimeTransport();
    const interval = Duration(seconds: 3);
    var calls = 0;
    final received = <String>[];
    final subscription = transport
        .watch(() {
          calls++;
          return pending.future;
        }, interval: interval)
        .listen(received.add);
    await tester.pump(interval * 4);
    expect(calls, 1);
    unawaited(subscription.cancel());
    pending.complete('respuesta');
    await tester.pump(interval * 4);
    expect(received, isEmpty);
    expect(calls, 1);
  });
}
