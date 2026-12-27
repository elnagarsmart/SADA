import 'package:flutter/material.dart';

import '../theme.dart';

/// The ground every screen sits on: the theme's own paper, with one very soft
/// warm glow at the top so a full page never looks flat. Nothing moves — a
/// page you read should hold still.
class SadaBackground extends StatelessWidget {
  const SadaBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final set = SadaThemes.current;
    final glow = set.isDark
        ? set.palette.primary.withValues(alpha: 0.22)
        : set.palette.accent.withValues(alpha: 0.10);
    return DecoratedBox(
      decoration: SadaTheme.gradient,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -1.05),
                    radius: 1.15,
                    colors: [glow, glow.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
