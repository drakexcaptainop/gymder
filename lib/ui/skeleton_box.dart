import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Rectángulo de carga con shimmer local y versión estática accesible.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = AppRadii.card,
    this.enabled = true,
    this.isLoading = true,
  });

  final double? width;
  final double height;
  final double radius;
  final bool enabled;
  final bool isLoading;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  void _syncAnimation() {
    final animate =
        widget.enabled &&
        widget.isLoading &&
        !MediaQuery.disableAnimationsOf(context);
    if (animate && !_controller.isAnimating) _controller.repeat();
    if (!animate && _controller.isAnimating) _controller.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant SkeletonBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.isLoading ? 'Cargando' : null,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final position = -2 + 4 * _controller.value;
          return Container(
            width: widget.width ?? double.infinity,
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              color: AppColors.lightGray,
              gradient: _controller.isAnimating
                  ? LinearGradient(
                      begin: Alignment(position - 1, 0),
                      end: Alignment(position + 1, 0),
                      colors: const [
                        AppColors.lightGray,
                        AppColors.shimmerHighlight,
                        AppColors.lightGray,
                      ],
                    )
                  : null,
            ),
          );
        },
      ),
    );
  }
}
