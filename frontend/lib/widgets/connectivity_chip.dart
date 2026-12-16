import 'package:flutter/material.dart';
import 'package:tikepay/core/theme.dart';

class ConnectivityChip extends StatelessWidget {
  final bool online;
  final bool cached;

  const ConnectivityChip({super.key, required this.online, this.cached = false});

  @override
  Widget build(BuildContext context) {
    final color = online ? TikeColors.darkEmerald : TikeColors.warning;
    final label = online
        ? 'En línea'
        : (cached ? 'Sin conexión · caché' : 'Sin conexión');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
