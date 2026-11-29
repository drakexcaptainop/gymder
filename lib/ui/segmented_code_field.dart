import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_theme.dart';
import 'busy_indicator.dart';

/// Una entrada numérica de seis dígitos con celdas visuales y soporte de pegado.
class SegmentedCodeField extends StatefulWidget {
  const SegmentedCodeField({
    super.key,
    this.controller,
    this.label = 'Código de verificación',
    this.errorText,
    this.onChanged,
    this.onCompleted,
    this.onSubmitted,
    this.autofocus = false,
    this.enabled = true,
    this.isLoading = false,
  });

  final TextEditingController? controller;
  final String label;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onCompleted;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final bool enabled;
  final bool isLoading;

  @override
  State<SegmentedCodeField> createState() => _SegmentedCodeFieldState();
}

class _SegmentedCodeFieldState extends State<SegmentedCodeField> {
  final _focus = FocusNode();
  TextEditingController? _local;
  TextEditingController get _controller =>
      widget.controller ?? (_local ??= TextEditingController());

  @override
  void dispose() {
    _focus.dispose();
    _local?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final interactive = widget.enabled && !widget.isLoading;
    final style = AppTypography.title.copyWith(
      fontSize: 22,
      color: interactive ? AppColors.navy : AppColors.blueGray,
    );
    final height = (MediaQuery.textScalerOf(context).scale(22) + 24).clamp(
      56.0,
      double.infinity,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 328),
          child: SizedBox(
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ExcludeSemantics(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([_controller, _focus]),
                    builder: (context, _) {
                      final code = _controller.text;
                      final selection = _controller.selection.extentOffset;
                      final active = (selection < 0 ? code.length : selection)
                          .clamp(0, 5);
                      return Row(
                        children: [
                          for (var i = 0; i < 6; i++) ...[
                            if (i > 0) const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppColors.white,
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.control,
                                  ),
                                  border: Border.all(
                                    color:
                                        _focus.hasFocus &&
                                            i == active &&
                                            interactive
                                        ? AppColors.cyan
                                        : widget.errorText != null
                                        ? AppColors.error
                                        : AppColors.lightGray,
                                    width:
                                        _focus.hasFocus &&
                                            i == active &&
                                            interactive
                                        ? 2
                                        : 1,
                                  ),
                                ),
                                child: i < code.length
                                    ? FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(code[i], style: style),
                                      )
                                    : null,
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
                Semantics(
                  label: widget.label,
                  child: TextField(
                    controller: _controller,
                    focusNode: _focus,
                    autofocus: widget.autofocus,
                    enabled: interactive,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    style: const TextStyle(color: Colors.transparent),
                    showCursor: false,
                    decoration: const InputDecoration.collapsed(hintText: '')
                        .copyWith(
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                    onChanged: (value) {
                      widget.onChanged?.call(value);
                      if (value.length == 6) widget.onCompleted?.call(value);
                    },
                    onSubmitted: widget.onSubmitted,
                  ),
                ),
                if (widget.isLoading)
                  const Align(
                    alignment: Alignment.center,
                    child: BusyIndicator(),
                  ),
              ],
            ),
          ),
        ),
        if (widget.errorText case final error?) ...[
          const SizedBox(height: 6),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: AppTypography.secondary.copyWith(
                color: AppColors.errorText,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
