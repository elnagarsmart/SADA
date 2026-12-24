import 'package:flutter_test/flutter_test.dart';
import 'package:sada/src/services/notifications.dart';

void main() {
  test('a share names the person and the recording', () {
    final n = shareNotification(id: 's1', sharer: 'سارة', title: 'مكالمة');
    expect(n.key, 's1');
    expect(n.title, 'مشاركة جديدة');
    expect(n.body, 'سارة شاركك «مكالمة»');
  });

  test('a missing name still says something true', () {
    final n = shareNotification(id: 's2');
    expect(n.body, 'حد شاركك تسجيل');
  });

  test('blank values fall back instead of showing empty quotes', () {
    final n = shareNotification(id: 's3', sharer: '   ', title: '  ');
    expect(n.body, 'حد شاركك تسجيل');
  });

  test('the id is the identity, so one share notifies once', () {
    final a = shareNotification(id: 's4', sharer: 'علي');
    final b = shareNotification(id: 's4', sharer: 'علي');
    expect(a.key, b.key);
  });
}
