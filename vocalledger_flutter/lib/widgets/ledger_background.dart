import 'package:flutter/material.dart';

import '../theme.dart';

class LedgerBackground extends StatelessWidget {
  const LedgerBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const ColoredBox(color: AppColors.canvas),
        const Positioned.fill(child: _Motifs()),
        child,
      ],
    );
  }
}

class _Motifs extends StatelessWidget {
  const _Motifs();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          Widget motif(double x, double y, IconData icon, Color color) {
            return Positioned(
              left: w * x,
              top: h * y,
              child: Icon(icon, size: 34, color: color.withValues(alpha: 0.16)),
            );
          }

          return Stack(
            children: [
              motif(0.06, 0.08, Icons.eco_outlined, AppColors.micGreen),
              motif(0.62, 0.05, Icons.menu_book_outlined, const Color(0xFF8D6E63)),
              motif(0.82, 0.18, Icons.monetization_on_outlined, const Color(0xFFC6A15B)),
              motif(0.12, 0.34, Icons.payments_outlined, const Color(0xFFC6A15B)),
              motif(0.74, 0.4, Icons.spa_outlined, AppColors.micGreen),
              motif(0.28, 0.58, Icons.account_balance_wallet_outlined, const Color(0xFF8D6E63)),
              motif(0.84, 0.62, Icons.eco_outlined, AppColors.micGreen),
              motif(0.46, 0.22, Icons.menu_book_outlined, const Color(0xFF8D6E63)),
              motif(0.18, 0.78, Icons.monetization_on_outlined, const Color(0xFFC6A15B)),
            ],
          );
        },
      ),
    );
  }
}
