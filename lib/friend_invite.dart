String friendInvite(String username) => Uri(
  scheme: 'sada', host: 'friend', pathSegments: [username.toLowerCase()],
).toString();

String? friendQuery(String input) {
  var value = input.trim().toLowerCase();
  final uri = Uri.tryParse(value);
  if (uri != null && uri.scheme == 'sada' && uri.host == 'friend' &&
      uri.pathSegments.length == 1) {
    value = uri.pathSegments.single;
  }
  if (value.startsWith('@')) value = value.substring(1);
  if (!RegExp(r'^[a-z0-9._]{1,36}$').hasMatch(value)) return null;
  return value;
}
