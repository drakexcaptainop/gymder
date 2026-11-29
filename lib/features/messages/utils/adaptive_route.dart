import 'package:flutter/material.dart';

/// Construye una ruta que respeta la preferencia "reducir movimiento"
/// (`MediaQuery.disableAnimationsOf(context)`), equivalente a la política
/// del router principal.
Route<T> adaptivePageRoute<T>(
  BuildContext context,
  WidgetBuilder builder,
) {
  if (MediaQuery.disableAnimationsOf(context)) {
    return PageRouteBuilder<T>(
      pageBuilder: (ctx, _, _) => builder(ctx),
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
    );
  }
  return MaterialPageRoute<T>(builder: builder);
}
