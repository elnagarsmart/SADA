import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sada/src/models.dart';
import 'package:sada/src/theme.dart';
import 'package:sada/src/widgets/share_sheet.dart';

/// Screenshots of one screen with the share window open, once per theme, so the
/// mismatch the user saw (a light page under a dark window) is visible before
/// anyone installs anything. Run with:
///   flutter test --update-goldens test/theme_screens_test.dart
Future<void> _loadFonts() async {
  final families = {
    'IBMPlexSansArabic': [
      'assets/fonts/IBMPlexSansArabic-Regular.ttf',
      'assets/fonts/IBMPlexSansArabic-Medium.ttf',
      'assets/fonts/IBMPlexSansArabic-SemiBold.ttf',
      'assets/fonts/IBMPlexSansArabic-Bold.ttf',
    ],
    'Amiri': ['assets/fonts/Amiri-Regular.ttf', 'assets/fonts/Amiri-Bold.ttf'],
  };
  for (final entry in families.entries) {
    final loader = FontLoader(entry.key);
    for (final path in entry.value) {
      final bytes = await rootBundle.load(path);
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }
}

const List<FriendEntry> _friends = [
  FriendEntry(
    friendshipId: 'f1',
    status: 'accepted',
    incoming: false,
    profile: Profile(id: '1', username: 'marwan', displayName: 'مروان هاني'),
  ),
  FriendEntry(
    friendshipId: 'f2',
    status: 'accepted',
    incoming: false,
    profile: Profile(id: '2', username: 'chat', displayName: 'شات'),
  ),
  FriendEntry(
    friendshipId: 'f3',
    status: 'accepted',
    incoming: false,
    profile: Profile(id: '3', username: 'salma', displayName: 'سلمى'),
  ),
];

/// The recording screen as it looks behind the window: the same palette, the
/// same type, the same corner radius the real screen uses.
Widget _page(SadaThemeSet set) {
  final palette = set.palette;
  Widget chip(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: palette.surfaceSoft,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: palette.border),
        ),
        child: Text(text, style: SadaText.style(size: 11.5, color: palette.text)),
      );
  return Directionality(
    textDirection: TextDirection.rtl,
    child: Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [palette.background, palette.backgroundSoft],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(set.pagePadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('تفاصيل التسجيل', style: SadaText.display(size: 24)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(set.radius),
                  boxShadow: [
                    BoxShadow(
                      color: palette.text.withValues(alpha: 0.06),
                      blurRadius: 22,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('سورة الفاتحة — تجربة',
                        style: SadaText.style(size: 16, weight: 600)),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      chip('الجامع: مروان'),
                      chip('القارئ: شات'),
                      chip('التاريخ: 28/12/2026'),
                    ]),
                    const SizedBox(height: 14),
                    Text('00:42', style: SadaText.style(size: 12, color: palette.muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The Material icons are a font too; without it every icon renders as a box.
Future<bool> _loadIcons() async {
  const path = r'/home/sandbox/flutter/bin/cache/dart-sdk/bin/resources/devtools/assets/fonts/MaterialIcons-Regular.otf';
  if (path.isEmpty) return false;
  final file = File(path);
  if (!file.existsSync()) return false;
  final bytes = await file.readAsBytes();
  final loader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
  return true;
}

void main() {
  var iconsLoaded = false;
  setUpAll(() async {
    await _loadFonts();
    iconsLoaded = await _loadIcons();
  });

  for (final set in SadaThemes.all) {
    testWidgets('${set.label}: the page and the share window match', (tester) async {
      // These goldens are a screenshot tool for the agent, not a CI gate: they
      // compare pixel for pixel and the icon font lives outside the checkout,
      // so on a runner without it the picture would differ by a few thousand
      // pixels of icon shapes and fail a build that is perfectly fine.
      if (!iconsLoaded) {
        markTestSkipped('Material icon font not available here');
        return;
      }
      tester.view.physicalSize = const Size(1080, 2160);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: SadaTheme.forId(set.id),
        home: Scaffold(
          body: Builder(
            builder: (context) => Stack(
              children: [
                Positioned.fill(child: _page(set)),
                Positioned(
                  bottom: 24,
                  left: 24,
                  right: 24,
                  child: FilledButton(
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => const ShareSheet(friends: _friends),
                    ),
                    child: const Text('مشاركة'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ));
      await tester.tap(find.text('مشاركة'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/theme_${set.id.name}.png'),
      );
    });
  }
}
