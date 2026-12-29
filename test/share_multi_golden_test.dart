import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sada/src/models.dart';
import 'package:sada/src/theme.dart';
import 'package:sada/src/widgets/share_sheet.dart';

/// A picture of the share window after picking two people, so the change from
/// "one friend per trip" to "pick several" is visible before anything ships.
/// Run with:
///   flutter test --update-goldens test/share_multi_golden_test.dart
Future<void> _loadFonts() async {
  final loader = FontLoader('Tajawal');
  for (final path in const [
    'assets/fonts/Tajawal-Regular.ttf',
    'assets/fonts/Tajawal-Medium.ttf',
    'assets/fonts/Tajawal-Bold.ttf',
    'assets/fonts/Tajawal-ExtraBold.ttf',
  ]) {
    final bytes = await rootBundle.load(path);
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

Future<bool> _loadIcons() async {
  final file = File(
      '/home/sandbox/flutter/bin/cache/dart-sdk/bin/resources/devtools/assets/fonts/MaterialIcons-Regular.otf');
  if (!file.existsSync()) return false;
  final bytes = await file.readAsBytes();
  final loader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
  return true;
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

Widget _page(SadaThemeSet set) {
  final palette = set.palette;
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
                child: Text('سورة الفاتحة — تجربة',
                    style: SadaText.style(size: 16, weight: 600)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  var iconsLoaded = false;
  setUpAll(() async {
    await _loadFonts();
    iconsLoaded = await _loadIcons();
  });

  for (final set in SadaThemes.all) {
    testWidgets('${set.label}: the share window with two people picked',
        (tester) async {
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
                    onPressed: () => showModalBottomSheet<Object?>(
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
      await tester.tap(find.text('شات'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('سلمى'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/share_multi_${set.id.name}.png'),
      );
    });
  }
}
