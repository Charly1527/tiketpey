import 'package:flutter/material.dart';
import 'package:tikepay/core/theme.dart';

class BrandLogo extends StatelessWidget {
  final double size;
  final Color? textColor;
  final bool showSlogan;

  const BrandLogo({
    super.key,
    this.size = 40,
    this.textColor,
    this.showSlogan = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = textColor ?? TikeColors.navy;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [TikeColors.emerald, TikeColors.darkEmerald],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(size * 0.3),
            boxShadow: [
              BoxShadow(
                color: TikeColors.emerald.withValues(alpha: 0.25),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            Icons.payments_rounded,
            color: Colors.white,
            size: size * 0.58,
          ),
        ),
        const SizedBox(width: 10),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'TikePay',
              style: TextStyle(
                fontSize: size * 0.58,
                fontWeight: FontWeight.w800,
                color: color,
                letterSpacing: -0.5,
              ),
            ),
            if (showSlogan)
              Text(
                'Dicta, suma y cobra.',
                style: TextStyle(
                  fontSize: 12,
                  color: color.withValues(alpha: 0.75),
                  fontWeight: FontWeight.w500,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
