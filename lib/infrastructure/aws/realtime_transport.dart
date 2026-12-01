import 'dart:async';

abstract interface class RealtimeTransport {
  Stream<T> watch<T>(Future<T> Function() fetch, {required Duration interval});
}

/// Una consulta a la vez por escucha. Cancelar detiene el próximo sondeo y
/// descarta la respuesta en curso.
class PollingRealtimeTransport implements RealtimeTransport {
  const PollingRealtimeTransport();

  @override
  Stream<T> watch<T>(Future<T> Function() fetch, {required Duration interval}) {
    if (interval <= Duration.zero) {
      throw ArgumentError.value(interval, 'interval', 'Intervalo inválido');
    }
    return Stream.multi((out) {
      Timer? timer;
      var running = false;
      var paused = false;
      var cancelled = false;

      Future<void> poll() async {
        running = true;
        try {
          final data = await fetch();
          if (!cancelled) out.add(data);
        } catch (error, stack) {
          if (!cancelled) out.addError(error, stack);
        } finally {
          running = false;
          if (!cancelled && !paused) timer = Timer(interval, poll);
        }
      }

      out.onPause = () {
        paused = true;
        timer?.cancel();
      };
      out.onResume = () {
        paused = false;
        if (!running) unawaited(poll());
      };
      out.onCancel = () {
        cancelled = true;
        timer?.cancel();
      };
      unawaited(poll());
    });
  }
}
