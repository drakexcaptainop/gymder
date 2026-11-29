import 'package:flutter/material.dart';

/// Animaciones pequeñas y reutilizables para íconos y botones.
///
/// Todas son de duración finita (no bloquean `pumpAndSettle`) y se apagan
/// cuando el sistema pide reducir el movimiento.
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Hace «saltar» a su hijo con un rebote elástico cada vez que cambia
/// [trigger]. Útil para el ícono activo de la barra, un favorito marcado o
/// un contador que sube.
class PopOnChange extends StatefulWidget {
  const PopOnChange({
    super.key,
    required this.trigger,
    required this.child,
    this.enabled = true,
    this.scale = 1.25,
    this.duration = const Duration(milliseconds: 420),
  });

  final Object? trigger;
  final Widget child;

  /// Si es `false`, el cambio de [trigger] no anima (por ejemplo, al
  /// desactivar una pestaña solo se anima la que se activa).
  final bool enabled;
  final double scale;
  final Duration duration;

  @override
  State<PopOnChange> createState() => _PopOnChangeState();
}

class _PopOnChangeState extends State<PopOnChange>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: widget.scale,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: widget.scale,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.elasticOut)),
      weight: 65,
    ),
  ]).animate(_controller);

  @override
  void didUpdateWidget(PopOnChange oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trigger != widget.trigger &&
        widget.enabled &&
        !reduceMotion(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale, child: widget.child);
}

/// Encoge a su hijo mientras se mantiene pulsado y lo devuelve con un
/// pequeño rebote al soltar. No intercepta el gesto: el botón interno sigue
/// recibiendo el toque.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = .88,
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  void _set(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final animate = widget.enabled && !reduceMotion(context);
    return Listener(
      onPointerDown: animate ? (_) => _set(true) : null,
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: animate && _pressed ? widget.pressedScale : 1,
        duration: Duration(milliseconds: _pressed ? 90 : 320),
        curve: _pressed ? Curves.easeOut : Curves.elasticOut,
        child: widget.child,
      ),
    );
  }
}

/// Entrada única: el hijo aparece desde pequeño con un leve giro.
/// Pensado para los íconos de estados vacíos y diálogos.
class EntranceIcon extends StatelessWidget {
  const EntranceIcon({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 650),
  });

  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Curves.elasticOut,
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.rotate(
          angle: (1 - t) * -.35,
          child: Transform.scale(scale: .4 + .6 * t, child: child),
        ),
      ),
    );
  }
}

/// Cambia de ícono con un giro y fundido, por ejemplo corazón vacío → lleno
/// o un ícono de estado que se actualiza.
class AnimatedIconSwap extends StatelessWidget {
  const AnimatedIconSwap({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 260),
  });

  /// Debe llevar una `key` distinta por estado para que se anime el cambio.
  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: reduceMotion(context) ? Duration.zero : duration,
    switchInCurve: Curves.easeOutBack,
    switchOutCurve: Curves.easeIn,
    transitionBuilder: (child, animation) => RotationTransition(
      turns: Tween(begin: .75, end: 1.0).animate(animation),
      child: ScaleTransition(scale: animation, child: child),
    ),
    child: child,
  );
}
