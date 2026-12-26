import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// The night sky behind every screen: the base gradient plus two soft colour
/// clouds drifting slowly, so the app feels alive without moving anything the
/// person is reading.
class SadaBackground extends StatefulWidget {
  const SadaBackground({super.key, required this.child});

  final Widget child;

  @override
  State<SadaBackground> createState() => _SadaBackgroundState();
}

class _SadaBackgroundState extends State<SadaBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 28),
  )..repeat();

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: SadaTheme.gradient,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _drift,
                builder: (context, _) {
                  final t = _drift.value * 2 * math.pi;
                  return LayoutBuilder(
                    builder: (context, box) {
                      final w = box.maxWidth;
                      final h = box.maxHeight;
                      return Stack(
                        children: [
                          _cloud(
                            size: w * 0.95,
                            color: SadaColors.primary.withValues(alpha: 0.30),
                            left: w * (-0.15 + 0.08 * math.sin(t)),
                            top: h * (-0.20 + 0.05 * math.cos(t * 0.7)),
                          ),
                          _cloud(
                            size: w * 0.80,
                            color: SadaColors.accent.withValues(alpha: 0.18),
                            left: w * (0.55 + 0.06 * math.cos(t * 0.9)),
                            top: h * (0.45 + 0.06 * math.sin(t * 0.6)),
                          ),
                          _cloud(
                            size: w * 0.55,
                            color: const Color(0xFF7A5CFF).withValues(alpha: 0.22),
                            left: w * (0.20 + 0.10 * math.sin(t * 0.5 + 1.2)),
                            top: h * (0.62 + 0.05 * math.cos(t * 0.8 + 0.4)),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }

  Widget _cloud({
    required double size,
    required Color color,
    required double left,
    required double top,
  }) {
    return Positioned(
      left: left,
      top: top,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
            stops: const [0.0, 1.0],
          ),
        ),
      ),
    );
  }
}
