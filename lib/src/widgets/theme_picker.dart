import 'package:flutter/material.dart';

import '../theme.dart';

/// Three looks, one tap apart. The warm reading theme is the default a new
/// person lands on; the choice is remembered on the device.
class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final selected = SadaThemeMode.id.value;
    return ValueListenableBuilder<SadaThemeId>(
      valueListenable: SadaThemeMode.id,
      builder: (context, value, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('الشكل', style: SadaText.display(size: 20)),
            const SizedBox(height: 4),
            Text('اختار الشكل اللي يريحك، وهيفضل محفوظ على جهازك.',
                style: SadaText.style(size: 12, color: SadaColors.muted)),
            const SizedBox(height: 12),
            for (final set in SadaThemes.all) ...[
              _ThemeRow(
                set: set,
                selected: set.id == value,
                onTap: () => SadaThemeMode.set(set.id),
              ),
              if (set != SadaThemes.all.last) const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }
}

class _ThemeRow extends StatelessWidget {
  const _ThemeRow({required this.set, required this.selected, required this.onTap});

  final SadaThemeSet set;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = set.palette;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: SadaColors.surface,
          borderRadius: BorderRadius.circular(SadaTheme.radius - 6),
          boxShadow: SadaColors.shadow,
          border: Border.all(
            color: selected ? SadaColors.primary : Colors.transparent,
            width: 1.6,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: p.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.border),
              ),
              child: Center(
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(set.label,
                      style: SadaText.style(size: 15, weight: 700, color: SadaColors.text)),
                  const SizedBox(height: 2),
                  Text(set.hint, style: SadaText.style(size: 11.5, color: SadaColors.muted)),
                ],
              ),
            ),
            Icon(
              selected ? Icons.check_circle_rounded : Icons.circle_outlined,
              size: 22,
              color: selected ? SadaColors.primary : SadaColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}
