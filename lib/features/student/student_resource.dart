import 'package:flutter/material.dart';

import '../../ui/ui.dart';
import 'student_support.dart';

class StudentResource<T extends Object> extends ChangeNotifier {
  StudentResource(this._fetch);
  final Future<T?> Function() _fetch;

  bool loading = true;
  T? value;
  Object? error;
  bool busy = false;
  Object? actionError;
  VoidCallback? retryAction;
  bool _disposed = false;
  int _loadRevision = 0;

  Future<void> load() async {
    final revision = ++_loadRevision;
    loading = true;
    error = null;
    _notify();
    try {
      final loaded = await _fetch();
      if (revision == _loadRevision) value = loaded;
    } catch (failure) {
      if (revision == _loadRevision) error = failure;
    } finally {
      if (revision == _loadRevision) {
        loading = false;
        _notify();
      }
    }
  }

  Future<R?> act<R>(
    Future<R> Function() action, {
    required VoidCallback retry,
  }) async {
    if (busy || _disposed) return null;
    busy = true;
    actionError = null;
    retryAction = null;
    _notify();
    try {
      return await action();
    } catch (failure) {
      actionError = failure;
      retryAction = retry;
      return null;
    } finally {
      busy = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class StudentResourceBody<T extends Object> extends StatelessWidget {
  const StudentResourceBody({
    super.key,
    required this.resource,
    required this.builder,
    required this.emptyTitle,
  });

  final StudentResource<T> resource;
  final Widget Function(T value) builder;
  final String emptyTitle;

  @override
  Widget build(BuildContext context) {
    if (resource.loading) return const StudentSkeleton();
    if (resource.error case final error?) {
      return StudentProblem(error, retry: resource.load);
    }
    if (resource.value case final value?) return builder(value);
    return Center(
      child: SingleChildScrollView(child: EmptyState(title: emptyTitle)),
    );
  }
}

class StudentActionError extends StatelessWidget {
  const StudentActionError(this.error, {super.key, this.retry});
  final Object error;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          isOffline(error) ? 'Sin conexión' : 'No se pudo completar la acción.',
        ),
        if (retry != null)
          TextButton(onPressed: retry, child: const Text('Reintentar')),
      ],
    ),
  );
}
