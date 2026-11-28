import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Estilos de Inter empaquetados para uso sin conexión.
abstract final class AppTypography {
  static const family = 'Inter';
  static const title = TextStyle(
    fontFamily: family,
    fontSize: 28,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.56,
    color: AppColors.navy,
  );
  static const section = TextStyle(
    fontFamily: family,
    fontSize: 20,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.4,
    color: AppColors.navy,
  );
  static const body = TextStyle(
    fontFamily: family,
    fontSize: 15,
    height: 1.2,
    color: AppColors.navy,
  );
  static const secondary = TextStyle(
    fontFamily: family,
    fontSize: 13,
    height: 1.2,
    color: AppColors.blueGray,
  );
  static const label = TextStyle(
    fontFamily: family,
    fontSize: 12,
    height: 1.2,
    fontWeight: FontWeight.w600,
    color: AppColors.navy,
  );
  static const button = TextStyle(
    fontFamily: family,
    fontSize: 15,
    height: 1.2,
    fontWeight: FontWeight.w600,
  );
}
