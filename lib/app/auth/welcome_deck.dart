import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../ui/ui.dart';

/// Mazo de ejemplo de la bienvenida: muestra el gesto central de la app.
///
/// Las tarjetas entran en abanico y pasan solas en un ciclo continuo; se
/// pueden arrastrar y mantener pulsadas para detenerlas. Si se pide reducir
/// el movimiento, no avanzan solas.
class WelcomeDeck extends StatefulWidget {
  const WelcomeDeck({super.key});

  @override
  State<WelcomeDeck> createState() => _WelcomeDeckState();
}

typedef _Sample = ({
  String title,
  String detail,
  IconData icon,
  Color surface,
  Color ink,
  Color accent,
  int match,
});

const _samples = <_Sample>[
  (
    title: 'Fuerza',
    detail: 'Presencial u online',
    icon: LucideIcons.dumbbell,
    surface: AppColors.navy,
    ink: AppColors.white,
    accent: AppColors.lime,
    match: 92,
  ),
  (
    title: 'Running',
    detail: 'Al aire libre',
    icon: LucideIcons.footprints,
    surface: AppColors.lime,
    ink: AppColors.navy,
    accent: AppColors.white,
    match: 87,
  ),
  (
    title: 'Yoga y movilidad',
    detail: 'Online o híbrido',
    icon: LucideIcons.flower2,
    surface: AppColors.cyan,
    ink: AppColors.navy,
    accent: AppColors.white,
    match: 81,
  ),
  (
    title: 'Funcional',
    detail: 'En grupo o a solas',
    icon: LucideIcons.zap,
    surface: AppColors.photoPlaceholder,
    ink: AppColors.white,
    accent: AppColors.cyan,
    match: 78,
  ),
];

/// Tiempo que cada tarjeta permanece quieta antes de pasar sola.
const _rest = Duration(milliseconds: 1800);

class _WelcomeDeckState extends State<WelcomeDeck>
    with TickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  late final AnimationController _swipe = AnimationController(vsync: this);

  int _top = 0;
  double _drag = 0;
  double _from = 0;
  double _to = 0;
  Curve _curve = Curves.linear;
  Timer? _next;
  bool _held = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _next?.cancel();
      _enter.value = 1;
    } else if (!_started || !(_next?.isActive ?? false)) {
      _play();
    }
    _started = true;
  }

  Future<void> _play() async {
    if (!_enter.isCompleted) {
      try {
        await _enter.forward().orCancel;
      } on TickerCanceled {
        return;
      }
    }
    _schedule();
  }

  /// Programa el siguiente paso automático, salvo que se esté tocando el mazo.
  void _schedule() {
    _next?.cancel();
    if (!mounted || _held || _swipe.isAnimating || reduceMotion(context)) {
      return;
    }
    _next = Timer(_rest, () async {
      final done = await _move(
        to: 1.5,
        duration: const Duration(milliseconds: 750),
        curve: Curves.easeInOutCubic,
      );
      if (done) _schedule();
    });
  }

  /// Desplaza la tarjeta superior hasta [to], medido en anchos de tarjeta.
  /// Devuelve `false` si un gesto interrumpe el movimiento.
  Future<bool> _move({
    required double to,
    required Duration duration,
    required Curve curve,
  }) async {
    _from = _drag;
    _to = to;
    _curve = curve;
    _swipe.duration = duration;
    try {
      await _swipe.forward(from: 0).orCancel;
    } on TickerCanceled {
      return false;
    }
    if (!mounted) return false;
    setState(() {
      if (to != 0) _top = (_top + 1) % _samples.length;
      _drag = 0;
      _swipe.value = 0;
    });
    return true;
  }

  double get _offset => _swipe.value > 0
      ? _from + (_to - _from) * _curve.transform(_swipe.value)
      : _drag;

  void _hold() {
    _held = true;
    _next?.cancel();
  }

  void _letGo() {
    _held = false;
    _schedule();
  }

  void _grab(DragStartDetails _) {
    final current = _offset;
    _hold();
    _swipe.stop();
    _enter.value = 1;
    setState(() {
      _drag = current;
      _swipe.value = 0;
    });
  }

  Future<void> _release(double velocity) async {
    _held = false;
    final away = _drag.abs() > .3 || velocity.abs() > 700;
    final direction = (_drag == 0 ? velocity : _drag).sign;
    if (reduceMotion(context)) {
      setState(() {
        if (away) _top = (_top + 1) % _samples.length;
        _drag = 0;
      });
      return;
    }
    final done = await _move(
      to: away ? 1.5 * direction : 0,
      duration: Duration(milliseconds: away ? 280 : 420),
      curve: away ? Curves.easeOut : Curves.easeOutBack,
    );
    if (done) _schedule();
  }

  @override
  void dispose() {
    _next?.cancel();
    _enter.dispose();
    _swipe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Ejemplo de tarjetas de coaches que puedes deslizar',
    child: ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          final height = box.maxHeight;
          final width = math.min(box.maxWidth * .78, height * .78);
          return GestureDetector(
            onTapDown: (_) => _hold(),
            onTapUp: (_) => _letGo(),
            onTapCancel: _letGo,
            onHorizontalDragStart: _grab,
            onHorizontalDragUpdate: (d) =>
                setState(() => _drag += d.delta.dx / width),
            onHorizontalDragEnd: (d) => _release(d.primaryVelocity ?? 0),
            child: AnimatedBuilder(
              animation: Listenable.merge([_enter, _swipe]),
              builder: (context, _) {
                final spread = Curves.easeOutBack.transform(_enter.value);
                final offset = _offset;
                final lift = offset.abs().clamp(0.0, 1.0);
                return Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    for (var depth = 3; depth >= 0; depth--)
                      _place(depth, width, height, spread, offset, lift),
                  ],
                );
              },
            ),
          );
        },
      ),
    ),
  );

  Widget _place(
    int depth,
    double width,
    double height,
    double spread,
    double offset,
    double lift,
  ) {
    final index = (_top + depth) % _samples.length;
    // Las tarjetas de atrás avanzan a medida que se va la de delante. La
    // cuarta espera oculta en el centro y entra con fundido por la izquierda,
    // así la que sale no reaparece de golpe al fondo del mazo.
    final level = switch (depth) {
      0 => 0.0,
      3 => 2.0,
      _ => depth - lift,
    };
    // Posición lateral: -2 es el fondo a la izquierda, 1 el medio a la derecha.
    final fan = switch (depth) {
      1 => 1 - lift,
      2 => -2 + 3 * lift,
      3 => -2 * lift,
      _ => 0.0,
    };
    final x = depth == 0 ? offset * width : fan * 22 * spread;
    final angle = depth == 0 ? offset * .22 : fan * .06 * spread;
    final opacity = switch (depth) {
      0 => (1.5 - offset.abs()).clamp(0.0, 1.0),
      3 => lift,
      _ => 1.0,
    };
    return Transform.translate(
      key: ValueKey(index),
      offset: Offset(x, level * 6),
      child: Transform.rotate(
        angle: angle,
        alignment: Alignment.bottomCenter,
        child: Transform.scale(
          scale: 1 - level * .06,
          child: Opacity(
            opacity: opacity,
            child: SizedBox(
              width: width,
              height: height * .9,
              child: _Card(
                sample: _samples[index],
                favorite: depth == 0 ? (offset * 3).clamp(0.0, 1.0) : 0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.sample, required this.favorite});

  final _Sample sample;

  /// Opacidad de la marca de favorito mientras se desliza a la derecha.
  final double favorite;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: sample.surface,
      borderRadius: BorderRadius.circular(AppRadii.swipe),
      boxShadow: const [
        BoxShadow(
          color: Color(0x260B1F3A),
          blurRadius: 24,
          offset: Offset(0, 12),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.swipe),
      child: Stack(
        children: [
          Positioned(
            right: -28,
            top: -18,
            child: Transform.rotate(
              angle: -.35,
              child: Icon(
                sample.icon,
                size: 210,
                color: sample.accent.withValues(alpha: .28),
              ),
            ),
          ),
          Positioned(
            left: 20,
            top: 20,
            child: Opacity(
              opacity: favorite,
              child: const CircleAvatar(
                radius: 26,
                backgroundColor: AppColors.white,
                child: Icon(LucideIcons.heart, color: AppColors.navy),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 20,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(sample.icon, size: 40, color: sample.ink),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    sample.title,
                    style: AppTypography.title.copyWith(
                      fontWeight: FontWeight.w700,
                      color: sample.ink,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    sample.detail,
                    style: AppTypography.body.copyWith(color: sample.ink),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      child: Text(
                        '${sample.match}% compatible',
                        style: AppTypography.label,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
