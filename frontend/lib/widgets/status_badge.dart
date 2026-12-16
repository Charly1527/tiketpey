import 'package:flutter/material.dart';
import 'package:tikepay/core/theme.dart';

class StatusBadge extends StatelessWidget {
  final String status;
  const StatusBadge({super.key, required this.status});

  static String labelFor(String status) {
    switch (status) {
      case 'draft':
        return 'Borrador';
      case 'pending':
        return 'Pendiente';
      case 'paid':
        return 'Pagado';
      case 'expired':
        return 'Expirado';
      case 'cancelled':
        return 'Cancelado';
      case 'failed':
        return 'Fallido';
      case 'review':
        return 'En revisión';
      default:
        return status;
    }
  }

  static Color colorFor(String status) {
    switch (status) {
      case 'paid':
        return TikeColors.darkEmerald;
      case 'pending':
        return TikeColors.warning;
      case 'review':
        return const Color(0xFFB45309);
      case 'failed':
        return TikeColors.danger;
      case 'expired':
        return TikeColors.slate;
      case 'cancelled':
        return TikeColors.slate;
      default:
        return TikeColors.slate;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = colorFor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        labelFor(status),
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
