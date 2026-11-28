import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Indicador del kit que permanece estático con movimiento reducido.
class BusyIndicator extends StatelessWidget {
  const BusyIndicator({super.key, this.color = AppColors.navy, this.size = 18});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CircularProgressIndicator(
        color: color,
        strokeWidth: 2,
        semanticsLabel: 'Cargando',
        value: MediaQuery.disableAnimationsOf(context) ? .75 : null,
      ),
    );
  }
}
