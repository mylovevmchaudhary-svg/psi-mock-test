import 'package:flutter/material.dart';

/// Official PSI Mock Test Admin Brand Logo Widget
class PsiMockTestLogo extends StatelessWidget {
  final double size;
  final bool showGlow;

  const PsiMockTestLogo({
    super.key,
    this.size = 120,
    this.showGlow = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.22),
        boxShadow: showGlow
            ? [
                BoxShadow(
                  color: const Color(0xFFFFC107).withOpacity(0.28),
                  blurRadius: size * 0.2,
                  spreadRadius: size * 0.03,
                ),
                BoxShadow(
                  color: const Color(0xFF0A192F).withOpacity(0.45),
                  blurRadius: size * 0.14,
                  offset: Offset(0, size * 0.06),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.22),
        child: Image.asset(
          'assets/images/app_logo.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}
