import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'busy_indicator.dart';

/// Abre una hoja blanca con asa. El contenido puede usar un ListView.
Future<T?> showAppBottomSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isDismissible = true,
  bool isLoading = false,
  bool enabled = true,
}) {
  final canDismiss = isDismissible && enabled && !isLoading;
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    isDismissible: canDismiss,
    enableDrag: canDismiss,
    useSafeArea: true,
    showDragHandle: false,
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(duration: Duration(milliseconds: 250)),
    barrierColor: AppColors.navy.withValues(alpha: .45),
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .88,
    ),
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.sheet)),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (sheetContext) => PopScope(
      canPop: canDismiss,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: AppColors.lightGray,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Flexible(
                child: isLoading
                    ? const Padding(
                        padding: EdgeInsets.all(AppSpacing.xl),
                        child: BusyIndicator(),
                      )
                    : ExcludeFocus(
                        excluding: !enabled,
                        child: IgnorePointer(
                          ignoring: !enabled,
                          child: Builder(builder: builder),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
