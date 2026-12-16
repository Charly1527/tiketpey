import 'package:flutter/material.dart';
import 'package:tikepay/core/theme.dart';
import 'package:tikepay/core/utils/money.dart';
import 'package:tikepay/models/dashboard.dart';

class SalesEvolutionChart extends StatelessWidget {
  final List<EvolutionPoint> points;

  const SalesEvolutionChart({super.key, required this.points});

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return const SizedBox(
        height: 80,
        child: Center(
          child: Text(
            'Aún no hay datos de ventas para graficar.',
            style: TextStyle(fontSize: 12, color: TikeColors.slate),
          ),
        ),
      );
    }
    final maxRevenue = points.fold<int>(
      0,
      (max, point) => point.revenueCents > max ? point.revenueCents : max,
    );
    return SizedBox(
      height: 120,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final point in points)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Tooltip(
                      message:
                          '${point.date}: ${formatCents(point.revenueCents)} (${point.salesCount} ventas)',
                      child: Container(
                        height: maxRevenue == 0
                            ? 4
                            : (4 + (76 * point.revenueCents / maxRevenue)).clamp(4, 80),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: point.revenueCents > 0
                                ? [TikeColors.darkEmerald, TikeColors.emerald]
                                : [const Color(0xFFE2E8F0), const Color(0xFFE2E8F0)],
                          ),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      formatDayLabel(point.date),
                      maxLines: 1,
                      style: const TextStyle(fontSize: 9, color: TikeColors.slate),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
