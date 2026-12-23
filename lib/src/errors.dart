import 'storage/storage_failure.dart';

/// One place that turns a failure into something a person can read.
///
/// Nothing technical reaches a screen: an error we do not recognise becomes
/// [fallback] alone, and a storage failure already carries its Arabic sentence.
String sadaErrorText(Object error, String fallback) {
  if (error is StorageFailure) return error.message;
  final text = error.toString().toLowerCase();
  bool has(List<String> needles) => needles.any(text.contains);

  if (has(['invalid login credentials', 'invalid otp', 'otp expired', 'token has expired'])) {
    return 'الكود غلط أو انتهت صلاحيته. اطلب كود جديد.';
  }
  if (has(['email not confirmed'])) return 'البريد لسه متأكدش.';
  if (has(['rate limit', 'too many', 'over_email_send_rate_limit'])) {
    return 'حاولت كتير في وقت قصير. استنى شوية وجرب تاني.';
  }
  if (has(['socketexception', 'failed host lookup', 'clientexception', 'xmlhttprequest', 'network', 'connection'])) {
    return 'مفيش اتصال بالسيرفر. اتأكد من النت وجرب تاني.';
  }
  if (has(['timeout', 'timed out'])) return 'السيرفر اتأخر في الرد. جرب تاني.';
  if (has(['jwt', 'not authenticated', '401'])) return 'الجلسة انتهت. سجّل الدخول تاني.';
  if (has(['permission denied', 'row-level security', 'not authorized', '403'])) {
    return 'مش مسموح بالعملية دي.';
  }
  if (has(['duplicate key', 'unique', 'already'])) return 'العملية دي متكررة.';
  return fallback;
}

/// True when the failure is the session itself being unusable, so the app should
/// send the person back to sign-in instead of leaving them on a dead screen.
bool sadaIsAuthError(Object error) {
  final text = error.toString().toLowerCase();
  return text.contains('jwt') ||
      text.contains('pgrst301') ||
      text.contains('not authenticated') ||
      text.contains('invalid claim') ||
      text.contains('401');
}
