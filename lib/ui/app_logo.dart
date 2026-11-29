import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Logo de Its Gymtastic: una «G» lima con la barra de una mancuerna y una
/// chispa cian, sobre un cuadrado redondeado.
///
/// Con [animated] la «G» se traza una sola vez al aparecer. Si el sistema
/// pide reducir el movimiento, se dibuja completa desde el primer cuadro.
/// La misma geometría genera los íconos de la app (`tool/app_icon.svg`).
class AppLogo extends StatefulWidget {
  const AppLogo({
    super.key,
    this.size = 32,
    this.inverted = false,
    this.animated = false,
    this.semanticLabel,
  });

  final double size;

  /// Fondo lima y trazo navy, para usar sobre superficies navy.
  final bool inverted;

  /// Traza la «G» al aparecer.
  final bool animated;

  final String? semanticLabel;

  @override
  State<AppLogo> createState() => _AppLogoState();
}

class _AppLogoState extends State<AppLogo> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    value: widget.animated ? 0 : 1,
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !widget.animated) return;
    _started = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logo = AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => CustomPaint(
        size: Size.square(widget.size),
        painter: AppLogoPainter(
          progress: Curves.easeOutCubic.transform(_controller.value),
          inverted: widget.inverted,
        ),
      ),
    );
    final label = widget.semanticLabel;
    return label == null
        ? ExcludeSemantics(child: logo)
        : Semantics(image: true, label: label, child: logo);
  }
}

/// Pinta el logo en un cuadrado de cualquier tamaño.
class AppLogoPainter extends CustomPainter {
  const AppLogoPainter({this.progress = 1, this.inverted = false});

  /// Fracción trazada de la «G», de 0 a 1.
  final double progress;
  final bool inverted;

  static const _arcStart = -50 * math.pi / 180;
  static const _arcSweep = -310 * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final background = inverted ? AppColors.lime : AppColors.navy;
    final stroke = inverted ? AppColors.navy : AppColors.lime;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & Size.square(s),
        Radius.circular(s * .28),
      ),
      Paint()..color = background,
    );

    final center = Offset(s / 2, s / 2);
    final radius = s * .264;
    final paint = Paint()
      ..color = stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * .117
      ..strokeCap = StrokeCap.round;

    // El arco ocupa el 80 % del trazo y la barra el 20 % restante.
    final arc = (progress / .8).clamp(0.0, 1.0);
    final bar = ((progress - .8) / .2).clamp(0.0, 1.0);
    if (arc > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        _arcStart,
        _arcSweep * arc,
        false,
        paint,
      );
    }
    if (bar > 0) {
      final from = Offset(center.dx + radius, center.dy);
      final to = Offset(center.dx + s * .03, center.dy);
      canvas.drawLine(from, Offset.lerp(from, to, bar)!, paint);
    }
    if (progress >= 1) {
      // La chispa queda centrada en el hueco de la «G».
      const angle = -25 * math.pi / 180;
      canvas.drawCircle(
        center + Offset(math.cos(angle), math.sin(angle)) * radius,
        s * .04,
        Paint()..color = inverted ? AppColors.navy : AppColors.cyan,
      );
    }
  }

  @override
  bool shouldRepaint(AppLogoPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.inverted != inverted;
}
