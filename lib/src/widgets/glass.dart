import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme.dart';

/// The one glass surface used across SADA: blur, translucency, a thin edge
/// light and a soft shadow.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 26,
    this.blur = 22,
    this.tint,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double blur;
  final Color? tint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    final dark = SadaThemes.current.isDark;
    // Light themes: a clean card — solid surface, 24px corners, a shadow you
    // can barely see. No blur, no border, no sheen. The dark theme keeps a
    // touch of blur so it still feels like glass at night.
    final Widget surface = Container(
      decoration: BoxDecoration(
        color: tint ?? SadaColors.surface,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: SadaColors.shadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: dark
          ? ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: (tint ?? SadaColors.surface).withValues(alpha: 0.86),
                    borderRadius: BorderRadius.circular(radius),
                  ),
                  child: content,
                ),
              ),
            )
          : content,
    );
    if (onTap == null) return surface;
    // The tap target lives outside the blurred surface: an InkWell placed
    // inside this Stack never received the press on the real build, so the
    // whole card is one opaque target instead. Anything inside the card that
    // handles its own tap still wins over this one.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: surface,
    );
  }
}

/// A small pill used for counts and permissions.
class GlassPill extends StatelessWidget {
  GlassPill({super.key, required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? SadaColors.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: tint.withValues(alpha: 0.35)),
      ),
      child: Text(label, style: SadaText.style(size: 11.5, weight: 600, color: tint)),
    );
  }
}
