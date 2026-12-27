import 'package:flutter/material.dart';

import '../theme.dart';

/// A quiet placeholder that breathes while something loads: a soft block in the
/// theme's own colours with a light sweeping across it. It says "we're fetching
/// this" without a spinner in the middle of an otherwise empty page.
class Skeleton extends StatefulWidget {
  const Skeleton({
    super.key,
    required this.height,
    this.width,
    this.radius,
  });

  final double height;
  final double? width;
  final double? radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat();

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = SadaColors.backgroundSoft;
    final light = Color.alphaBlend(
      SadaColors.surface.withValues(alpha: SadaThemes.current.isDark ? 0.10 : 0.75),
      base,
    );
    return AnimatedBuilder(
      animation: _sweep,
      builder: (context, _) {
        final t = _sweep.value;
        return Container(
          height: widget.height,
          width: widget.width,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius ?? 14),
            gradient: LinearGradient(
              begin: Alignment(-1.6 + 3.2 * t, 0),
              end: Alignment(-0.6 + 3.2 * t, 0),
              colors: [base, light, base],
              stops: const [0.0, 0.5, 1.0],
            ),
          ),
        );
      },
    );
  }
}

/// One recording card while the list is still on its way.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, this.lines = 2});

  final int lines;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SadaColors.surface,
        borderRadius: BorderRadius.circular(SadaTheme.radius - 4),
        boxShadow: SadaColors.shadow,
      ),
      child: Row(
        children: [
          const Skeleton(height: 46, width: 46, radius: 16),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Skeleton(height: 13, radius: 7),
                if (lines > 1) ...[
                  const SizedBox(height: 8),
                  FractionallySizedBox(
                    widthFactor: 0.55,
                    child: const Skeleton(height: 11, radius: 6),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The block of cards shown in place of a list that is still loading.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 3});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < count; i++) const SkeletonCard(),
      ],
    );
  }
}
