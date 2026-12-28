import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sada/src/theme.dart';
import 'package:sada/src/widgets/share_sheet.dart';

/// The user's complaint, in one line: a light page opened a dark share window.
/// These tests hold the rule that made it possible to miss — every colour a
/// person sees comes from the theme they chose.
void main() {
  test('no screen keeps a colour of its own', () {
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.path.endsWith('theme.dart')) continue;
      final text = entity.readAsStringSync();
      for (final match in RegExp(r'Color\(0x[0-9A-Fa-f]{8}\)|Colors\.(white|black)\b')
          .allMatches(text)) {
        offenders.add('${entity.path}: ${match.group(0)}');
      }
    }
    expect(offenders, isEmpty,
        reason: 'colours belong in theme.dart, not in a screen:\n${offenders.join('\n')}');
  });

  for (final set in SadaThemes.all) {
    test('${set.label}: every surface follows the chosen theme', () {
      SadaThemes.activate(set);
      final theme = SadaTheme.forId(set.id);
      final palette = set.palette;

      expect(theme.scaffoldBackgroundColor, palette.background);
      expect(theme.colorScheme.surface, palette.surface);
      expect(theme.colorScheme.onSurface, palette.text);
      expect(theme.colorScheme.primary, palette.primary);

      // The Material 3 containers are what a sheet, a menu and a dialog are
      // painted with when nothing overrides them.
      expect(theme.colorScheme.surfaceContainerLow, palette.surfaceSoft);
      expect(theme.colorScheme.surfaceContainer, palette.surface);
      expect(theme.colorScheme.surfaceContainerHigh, palette.surfaceSoft);

      expect(theme.bottomSheetTheme.modalBackgroundColor, palette.surface);
      expect(theme.bottomSheetTheme.backgroundColor, palette.surface);
      expect(theme.dialogTheme.backgroundColor, palette.surface);
      expect(theme.cardTheme.color, palette.surface);
    });
  }

  for (final set in SadaThemes.all) {
    testWidgets('${set.label}: the share window is drawn in the theme colour',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: SadaTheme.forId(set.id),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => const ShareSheet(friends: []),
                ),
                child: const Text('مشاركة'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('مشاركة'));
      await tester.pumpAndSettle();

      final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
      final painted = sheet.backgroundColor ??
          Theme.of(tester.element(find.byType(BottomSheet)))
              .bottomSheetTheme
              .modalBackgroundColor;
      expect(painted, set.palette.surface,
          reason: 'the share window must sit on ${set.label}\'s own surface, '
              'not a colour of its own');

      // And nothing in the window paints the ground of another theme.
      final foreign = tester
          .widgetList<Material>(find.descendant(
              of: find.byType(BottomSheet), matching: find.byType(Material)))
          .map((material) => material.color)
          .whereType<Color>()
          .where((color) => color == SadaPalettes.night.surface && set.palette != SadaPalettes.night)
          .toList();
      expect(foreign, isEmpty);
    });
  }
}
