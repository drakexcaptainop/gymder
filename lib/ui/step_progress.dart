import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'skeleton_box.dart';

/// Progreso lineal con pasos numerados desde uno.
class StepProgress extends StatelessWidget {
  const StepProgress({
    super.key,
    required this.step,
    required this.totalSteps,
    this.showLabel = true,
    this.enabled = true,
    this.isLoading = false,
  }) : assert(totalSteps > 0),
       assert(step > 0 && step <= totalSteps);

  final int step;
  final int totalSteps;
  final bool showLabel;
  final bool enabled;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final label = 'Paso $step de $totalSteps';
    return Semantics(
      label: isLoading ? null : label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showLabel) ...[
            ExcludeSemantics(
              child: Text(label, style: AppTypography.secondary),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (isLoading)
            SkeletonBox(height: 4, radius: 2, enabled: enabled)
          else
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: step / totalSteps,
                minHeight: 4,
                borderRadius: BorderRadius.circular(2),
                backgroundColor: AppColors.lightGray,
                color: enabled ? AppColors.lime : AppColors.blueGray,
                trackGap: 0,
              ),
            ),
        ],
      ),
    );
  }
}
