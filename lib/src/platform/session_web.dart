import 'dart:html' as html;

/// Reads a refresh token handed over by an email link, then cleans the URL.
/// Supabase redirects back with #access_token=...&refresh_token=... (implicit flow).
String? takeUrlRefreshToken() {
  final raw = html.window.location.href;
  final fragmentIndex = raw.indexOf('#');
  final queryIndex = raw.indexOf('?');
  String? payload;
  if (fragmentIndex != -1) {
    payload = raw.substring(fragmentIndex + 1);
  } else if (queryIndex != -1) {
    payload = raw.substring(queryIndex + 1);
  }
  if (payload == null || payload.isEmpty) return null;

  final params = Uri.splitQueryString(payload);
  final refresh = params['refresh_token'];
  final hasToken = refresh != null && refresh.isNotEmpty;
  if (!hasToken && !params.containsKey('access_token')) return null;

  final clean = raw.substring(0, fragmentIndex != -1 ? fragmentIndex : (queryIndex != -1 ? queryIndex : raw.length));
  html.window.history.replaceState(null, '', clean);
  return hasToken ? refresh : null;
}
