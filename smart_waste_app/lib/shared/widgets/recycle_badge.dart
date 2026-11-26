import 'package:flutter/material.dart';

class RecycleBadge extends StatelessWidget {
  final double size;
  final double rotation; // radians, rotates only the recycle sign
  final bool shadow;

  const RecycleBadge({
    super.key,
    required this.size,
    this.rotation = 0,
    this.shadow = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2F7D5C), Color(0xFF1B4D3E)],
        ),
        boxShadow: shadow
            ? [
          BoxShadow(
            color: const Color(0xFF1B4D3E).withValues(alpha: 0.28),
            blurRadius: size * 0.22,
            offset: Offset(0, size * 0.08),
          ),
        ]
            : null,
      ),
      child: Center(
        child: Transform.rotate(
          angle: rotation,
          child: Image.asset(
            'assets/branding/recycle_glyph.png',
            width: size * 0.64,
            filterQuality: FilterQuality.high,
          ),
        ),
      ),
    );
  }
}