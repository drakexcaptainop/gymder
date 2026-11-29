import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Selector segmentado con el estilo del prototipo (fondo gris claro,
/// opción activa blanca con texto navy y anillo cian al enfocar).
class CoachSegmentedSelector<T> extends StatelessWidget {
  const CoachSegmentedSelector({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });

  final List<({T value, String label})> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.lightGray,
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: _SegmentButton(
                label: options[i].label,
                selected: options[i].value == selected,
                enabled: enabled,
                onTap: () => onSelected(options[i].value),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: TextButton(
        onPressed: enabled ? onTap : null,
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(
            Size(AppSpacing.minTouch, AppSpacing.minTouch),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          ),
          backgroundColor: WidgetStatePropertyAll(
            selected ? AppColors.white : Colors.transparent,
          ),
          foregroundColor: WidgetStatePropertyAll(
            !enabled
                ? AppColors.blueGray
                : selected
                ? AppColors.navy
                : AppColors.blueGray,
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.control),
            ),
          ),
          side: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? const BorderSide(color: AppColors.cyan, width: 2)
                : BorderSide.none,
          ),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.label.copyWith(
            fontSize: 13,
            color: !enabled
                ? AppColors.blueGray
                : selected
                ? AppColors.navy
                : AppColors.blueGray,
          ),
        ),
      ),
    );
  }
}
