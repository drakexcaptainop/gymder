import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import '../core/theme/app_theme.dart';
import 'busy_indicator.dart';

/// Campo con etiqueta persistente, validación y visibilidad de contraseña.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.hint,
    this.errorText,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.inputFormatters,
    this.maxLength,
    this.maxLines = 1,
    this.isPassword = false,
    this.isLoading = false,
    this.enabled = true,
  }) : assert(!isPassword || maxLines == 1);

  final String label;
  final String? hint;
  final String? errorText;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;
  final int maxLines;
  final bool isPassword;
  final bool isLoading;
  final bool enabled;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final interactive = widget.enabled && !widget.isLoading;
    final visibilityLabel = _visible
        ? 'Ocultar contraseña'
        : 'Mostrar contraseña';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Text(
            widget.label,
            style: AppTypography.label.copyWith(fontSize: 13),
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          label: widget.label,
          child: TextField(
            controller: widget.controller,
            focusNode: widget.focusNode,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            autofillHints: widget.autofillHints,
            inputFormatters: widget.inputFormatters,
            maxLength: widget.maxLength,
            maxLines: widget.maxLines,
            enabled: interactive,
            obscureText: widget.isPassword && !_visible,
            autocorrect: !widget.isPassword,
            enableSuggestions: !widget.isPassword,
            style: AppTypography.body.copyWith(
              color: interactive ? AppColors.navy : AppColors.blueGray,
            ),
            decoration: InputDecoration(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.controlHeight,
              ),
              hintText: widget.hint,
              errorText: widget.errorText,
              suffixIcon: widget.isLoading
                  ? const Center(
                      widthFactor: 1.8,
                      heightFactor: 1,
                      child: BusyIndicator(),
                    )
                  : widget.isPassword
                  ? IconButton(
                      tooltip: visibilityLabel,
                      onPressed: interactive
                          ? () => setState(() => _visible = !_visible)
                          : null,
                      icon: Icon(
                        _visible ? LucideIcons.eyeOff : LucideIcons.eye,
                        size: 20,
                      ),
                      style: ButtonStyle(
                        foregroundColor: WidgetStateProperty.resolveWith(
                          (states) => states.contains(WidgetState.disabled)
                              ? AppColors.blueGray
                              : AppColors.navy,
                        ),
                        side: WidgetStateProperty.resolveWith(
                          (states) => states.contains(WidgetState.focused)
                              ? const BorderSide(
                                  color: AppColors.cyan,
                                  width: 2,
                                )
                              : BorderSide.none,
                        ),
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}
