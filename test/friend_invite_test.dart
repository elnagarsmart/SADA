import 'package:flutter_test/flutter_test.dart';
import 'package:sada/friend_invite.dart';

void main() {
  test('accepts usernames and SADA invitation links', () {
    expect(friendQuery('@Sada_User'), 'sada_user');
    expect(friendQuery(friendInvite('Sada_User')), 'sada_user');
    expect(friendQuery('  sada_user  '), 'sada_user');
  });

  test('rejects unrelated links and wildcard searches', () {
    expect(friendQuery('https://example.com/user'), isNull);
    expect(friendQuery('%'), isNull);
    expect(friendQuery('sada://friend/a/b'), isNull);
  });
}
