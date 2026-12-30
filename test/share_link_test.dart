import 'package:flutter_test/flutter_test.dart';
import 'package:sada/src/services/share_link_service.dart';

void main() {
  test('a token is long, url-safe and never repeats', () {
    final seen = <String>{};
    for (var i = 0; i < 500; i++) {
      final token = ShareLink.newToken();
      expect(token.length, 32);
      expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(token), isTrue);
      seen.add(token);
    }
    expect(seen.length, 500, reason: 'two links must never share a token');
  });

  test('the link points at the page that reads its token', () {
    final token = ShareLink.newToken();
    expect(ShareLink.publicUrlFor(token), endsWith('/s/$token'));
  });

  test('a link is live until it is revoked or expires', () {
    final live = ShareLink.fromMap({
      'id': '1',
      'token': 'abc',
      'expires_at': DateTime.now().add(const Duration(days: 3)).toIso8601String(),
    });
    expect(live.isLive, isTrue);

    final old = ShareLink.fromMap({
      'id': '2',
      'token': 'abc',
      'expires_at': DateTime.now().subtract(const Duration(minutes: 1)).toIso8601String(),
    });
    expect(old.isLive, isFalse);

    final revoked = ShareLink.fromMap({
      'id': '3',
      'token': 'abc',
      'revoked_at': DateTime.now().toIso8601String(),
    });
    expect(revoked.isLive, isFalse);
  });

  test('the message carries the link and how long it lasts', () {
    final text = ShareLinkMessage.text(
      title: 'درس الأحد',
      url: 'https://sada-soot.vercel.app/s/abc',
      days: 7,
    );
    expect(text.contains('درس الأحد'), isTrue);
    expect(text.contains('https://sada-soot.vercel.app/s/abc'), isTrue);
    expect(text.contains('٧'), isFalse, reason: 'the number is written as digits');
    expect(text.contains('7 أيام'), isTrue);
    expect(ShareLinkMessage.whatsappUrl(text).startsWith('https://wa.me/?text='), isTrue);
  });
}
