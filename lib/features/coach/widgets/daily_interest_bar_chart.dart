import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/models/coach_dashboard.dart';

/// Gráfica simple de barras de interés por día dibujada sin librerías externas (§8.1).
class DailyInterestBarChart extends StatelessWidget {
  const DailyInterestBarChart({
    super.key,
    required this.points,
    required this.range,
  });

  final List<DailyInterestPoint> points;
  final DashboardRange range;

  static const _weekdayLabels = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

  List<({String label, int value})> _buildBuckets() {
    if (points.isEmpty) return const [];
    if (points.length <= 7) {
      return [
        for (final p in points)
          (label: _weekdayLabels[(p.date.weekday - 1) % 7], value: p.count),
      ];
    }
    // Para rangos de 30 o 90 días agrupamos en 7 bloques uniformes legibles en móvil.
    const bucketCount = 7;
    final bucketSize = (points.length / bucketCount).ceil();
    final buckets = <({String label, int value})>[];
    for (var i = 0; i < points.length; i += bucketSize) {
      final end = math.min(i + bucketSize, points.length);
      final slice = points.sublist(i, end);
      final total = slice.fold<int>(0, (acc, p) => acc + p.count);
      final d = slice.last.date;
      buckets.add((label: '${d.day}/${d.month}', value: total));
    }
    return buckets;
  }

  @override
  Widget build(BuildContext context) {
    final buckets = _buildBuckets();
    if (buckets.isEmpty) {
      return const SizedBox(
        height: 120,
        child: Center(
          child: Text(
            'Sin datos en este periodo',
            style: AppTypography.secondary,
          ),
        ),
      );
    }
    final maxValue = buckets.fold<int>(
      1,
      (prev, item) => item.value > prev ? item.value : prev,
    );
    var peakIndex = 0;
    for (var i = 1; i < buckets.length; i++) {
      if (buckets[i].value >= buckets[peakIndex].value) {
        peakIndex = i;
      }
    }
    final total = buckets.fold<int>(0, (acc, item) => acc + item.value);

    return Semantics(
      label:
          'Gráfica de favoritos recibidos en los últimos ${range.days} días. Total $total.',
      child: ExcludeSemantics(
        child: SizedBox(
          height: 148,
          child: Column(
            children: [
              Expanded(
                child: CustomPaint(
                  size: const Size(double.infinity, 118),
                  painter: _BarsPainter(
                    values: [for (final b in buckets) b.value],
                    maxValue: maxValue,
                    peakIndex: peakIndex,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  for (final b in buckets)
                    Expanded(
                      child: Text(
                        b.label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.secondary.copyWith(fontSize: 11),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.values,
    required this.maxValue,
    required this.peakIndex,
  });

  final List<int> values;
  final int maxValue;
  final int peakIndex;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const topLabelHeight = 20.0;
    const minBarHeight = 6.0;
    final usableHeight = math.max(12.0, size.height - topLabelHeight);
    final slotWidth = size.width / values.length;
    final barWidth = math.min(34.0, slotWidth * 0.62);

    final basePaint = Paint()
      ..color = AppColors.navy
      ..style = PaintingStyle.fill;
    final peakPaint = Paint()
      ..color = AppColors.lime
      ..style = PaintingStyle.fill;
    final zeroPaint = Paint()
      ..color = AppColors.lightGray
      ..style = PaintingStyle.fill;

    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      final ratio = maxValue <= 0 ? 0.0 : value / maxValue;
      final barHeight = value == 0
          ? minBarHeight
          : math.max(minBarHeight, usableHeight * ratio);
      final left = i * slotWidth + (slotWidth - barWidth) / 2;
      final top = size.height - barHeight;
      final rrect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, top, barWidth, barHeight),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
        bottomLeft: const Radius.circular(2),
        bottomRight: const Radius.circular(2),
      );

      final paint = value == 0
          ? zeroPaint
          : (i == peakIndex ? peakPaint : basePaint);
      canvas.drawRRect(rrect, paint);

      final textPainter = TextPainter(
        text: TextSpan(
          text: '$value',
          style: AppTypography.secondary.copyWith(
            fontSize: 11,
            fontWeight: i == peakIndex && value > 0
                ? FontWeight.w700
                : FontWeight.w500,
            color: i == peakIndex && value > 0
                ? AppColors.navy
                : AppColors.blueGray,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: slotWidth);

      textPainter.paint(
        canvas,
        Offset(
          left + (barWidth - textPainter.width) / 2,
          math.max(0, top - textPainter.height - 4),
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter oldDelegate) {
    return oldDelegate.maxValue != maxValue ||
        oldDelegate.peakIndex != peakIndex ||
        oldDelegate.values.length != values.length ||
        !listEquals(oldDelegate.values, values);
  }

  bool listEquals(List<int> a, List<int> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
