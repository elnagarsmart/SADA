import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sada/src/services/listen_later.dart';

void main() {
  final later = ListenLater.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await later.load();
  });

  test('a fresh device has nothing saved', () {
    expect(later.count, 0);
    expect(later.contains('a'), isFalse);
  });

  test('toggling saves, newest first, and toggling again removes', () async {
    expect(await later.toggle('a'), isTrue);
    expect(await later.toggle('b'), isTrue);
    expect(later.ids, ['b', 'a']);
    expect(await later.toggle('a'), isFalse);
    expect(later.ids, ['b']);
  });

  test('the list survives a reload', () async {
    await later.toggle('a');
    await later.toggle('b');
    await later.load();
    expect(later.ids, ['b', 'a']);
  });

  test('keepOnly drops recordings that no longer exist', () async {
    await later.toggle('a');
    await later.toggle('b');
    await later.toggle('c');
    await later.keepOnly({'a', 'c'});
    expect(later.ids, ['c', 'a']);
  });

  test('clearing leaves no key behind', () async {
    await later.toggle('a');
    await later.clear();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(ListenLater.storageKey), isNull);
    expect(later.count, 0);
  });
}
