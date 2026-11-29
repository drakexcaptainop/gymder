import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'app_badge.dart';
import 'motion.dart';
import 'skeleton_box.dart';

/// Datos visuales de una pestaña con contador opcional de elementos pendientes.
class AppNavDestination {
  const AppNavDestination({
    required this.label,
    required this.icon,
    this.badgeCount = 0,
    this.enabled = true,
  });

  final String label;
  final IconData icon;
  final int badgeCount;
  final bool enabled;
}

/// Barra fija de cuatro destinos. La cáscara conserva el estado de cada uno.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.destinations,
    required this.currentIndex,
    required this.onSelected,
    this.enabled = true,
    this.isLoading = false,
  }) : assert(destinations.length == 4),
       assert(currentIndex >= 0 && currentIndex < 4);

  final List<AppNavDestination> destinations;
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final bool enabled;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.lightGray)),
        ),
        child: SafeArea(
          top: false,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, destination) in destinations.indexed)
                  Expanded(child: _tab(context, destination, index)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, AppNavDestination destination, int index) {
    final active = index == currentIndex;
    final interactive = enabled && !isLoading && destination.enabled;
    final color = active && interactive ? AppColors.navy : AppColors.blueGray;
    return Semantics(
      selected: active,
      label: destination.label,
      value: destination.badgeCount > 0
          ? '${destination.badgeCount} pendientes'
          : null,
      child: TextButton(
        onPressed: interactive ? () => onSelected(index) : null,
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(
            Size(AppSpacing.minTouch, 71),
          ),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
          foregroundColor: WidgetStatePropertyAll(color),
          animationDuration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 100),
          side: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? const BorderSide(color: AppColors.cyan, width: 2)
                : BorderSide.none,
          ),
        ),
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Center(
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 3,
                  ),
                  child: isLoading
                      ? SkeletonBox(
                          width: 24,
                          height: 24,
                          radius: 6,
                          enabled: enabled,
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              alignment: Alignment.center,
                              children: [
                                // La pestaña que se activa da un salto.
                                PopOnChange(
                                  trigger: active,
                                  enabled: active,
                                  scale: 1.22,
                                  child: Icon(destination.icon, size: 24),
                                ),
                                if (destination.badgeCount > 0)
                                  Positioned(
                                    left: 17,
                                    top: -8,
                                    // El contador rebota cuando cambia.
                                    child: PopOnChange(
                                      trigger: destination.badgeCount,
                                      scale: 1.35,
                                      child: AppBadge(
                                        label: destination.badgeCount > 9
                                            ? '9+'
                                            : '${destination.badgeCount}',
                                        enabled: interactive,
                                        compact: true,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              destination.label,
                              textAlign: TextAlign.center,
                              style: AppTypography.label.copyWith(
                                fontSize: 11,
                                fontWeight: active
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: color,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
            if (active && !isLoading)
              Positioned(
                top: 0,
                // El indicador se despliega desde el centro al activarse.
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: reduceMotion(context) ? 28 : 0, end: 28),
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutBack,
                  builder: (context, width, child) => SizedBox(
                    width: width.clamp(0, 34),
                    height: 3,
                    child: child,
                  ),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.lime,
                      borderRadius: BorderRadius.vertical(
                        bottom: Radius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
