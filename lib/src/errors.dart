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
  if (has(['email not confirmed'])) return 'لسه محتاج تأكد بريدك الأول — ابعت الكود واكتبه.';
  // Supabase refuses the request before any mail is sent: «over_email_send_rate_limit
  // — you can only request this after 54 seconds». That is not a broken button
  // and it is not a broken inbox, so say exactly that.
  if (has([
    'rate limit',
    'too many',
    'over_email_send_rate_limit',
    'email rate limit',
    'for security purposes',
    'you can only request this',
    '429',
  ])) {
    return 'الإرسال محدود دلوقتي: السيرفر مش هيبعت إيميل تاني غير بعد شوية. '
        'استنى دقيقة على الأقل وجرب مرة واحدة، ومتحاولش كذا مرة ورا بعض.';
  }
  if (has(['socketexception', 'failed host lookup', 'clientexception', 'xmlhttprequest', 'network', 'connection'])) {
    return 'مفيش اتصال بالسيرفر. اتأكد من النت وجرب تاني.';
  }
  if (has(['timeout', 'timed out'])) return 'السيرفر اتأخر في الرد. جرب تاني.';
  if (has(['jwt', 'not authenticated', '401'])) return 'الجلسة انتهت. سجّل الدخول تاني.';
  if (has(['permission denied', 'row-level security', 'not authorized', '403'])) {
    return 'مش مسموح تعمل العملية دي على الحساب ده.';
  }
  if (has(['user already registered', 'already registered'])) {
    return 'البريد ده عليه حساب بالفعل. سجّل الدخول بدل ما تعمل حساب جديد.';
  }
  if (has(['password should be at least', 'password is too short'])) {
    return 'كلمة السر قصيرة. خليها ٨ حروف على الأقل.';
  }
  if (has(['duplicate key', 'unique', 'already'])) {
    return 'الحاجة دي موجودة بالفعل — جرّب اسم تاني.';
  }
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
