/// What the device says about biometrics, in terms a person can act on.
///
/// The point is to stop a broken fingerprint from being invisible: the profile
/// screen prints this line under the switch, so "البصمة مش شغالة" becomes a
/// sentence naming the actual reason (no hardware, nothing enrolled, refused by
/// the system) without anyone opening the phone's settings to guess.
class BiometricStatus {
  const BiometricStatus({
    required this.deviceSupported,
    required this.canCheck,
    required this.types,
    this.error = '',
  });

  const BiometricStatus.unknown()
      : deviceSupported = false,
        canCheck = false,
        types = const <String>[],
        error = '';

  final bool deviceSupported;
  final bool canCheck;

  /// Names the platform reports: fingerprint, face, iris, strong, weak…
  final List<String> types;

  /// The raw code the platform threw, empty when nothing was thrown.
  final String error;

  bool get ready => deviceSupported && canCheck && types.isNotEmpty && error.isEmpty;
}

/// Turns a platform error code into one Arabic sentence that says what to do.
/// The raw code stays in brackets so a screenshot is enough to diagnose it.
String biometricsExplain(String raw) {
  if (raw.trim().isEmpty) return '';
  final code = raw.toLowerCase();
  String sentence;
  if (code.contains('no_fragment_activity')) {
    sentence = 'النظام رفض طلب البصمة من التطبيق نفسه (مش مشكلة في جهازك)';
  } else if (code.contains('notenrolled') || code.contains('not_enrolled')) {
    sentence = 'مفيش بصمة متسجّلة على الجهاز. سجّل بصمة أو وش من إعدادات الجهاز الأول';
  } else if (code.contains('notavailable') || code.contains('not_available')) {
    sentence = 'الجهاز مش بيدعم البصمة أو الوش';
  } else if (code.contains('passcodenotset') || code.contains('passcode_not_set')) {
    sentence = 'لازم تحط قفل شاشة (PIN أو نمط أو كلمة سر) على الجهاز الأول';
  } else if (code.contains('lockedout') || code.contains('locked_out')) {
    sentence = 'البصمة مقفولة مؤقتًا بعد محاولات كتير. افتح الجهاز بقفل الشاشة وبعدين جرب';
  } else if (code.contains('permanentlylockedout')) {
    sentence = 'البصمة مقفولة لحد ما تفتح الجهاز بقفل الشاشة';
  } else if (code.contains('cancel')) {
    sentence = 'المحاولة اتلغت قبل ما تخلص';
  } else if (code.contains('no_biometrics')) {
    sentence = 'مفيش بصمة متاحة على الجهاز';
  } else {
    sentence = 'الجهاز رفض البصمة';
  }
  return '$sentence (${raw.trim()})';
}

/// The line shown under the switch: what this device can actually do.
String biometricsStatusLine(BiometricStatus status) {
  if (status.error.isNotEmpty) return biometricsExplain(status.error);
  if (!status.deviceSupported) return 'الجهاز ده مش بيدعم البصمة أو الوش';
  if (status.types.isEmpty) {
    return 'مفيش بصمة متسجّلة على الجهاز. سجّلها من إعدادات الجهاز، وبعدين فعّل المفتاح ده';
  }
  final names = status.types
      .map((t) => switch (t.toLowerCase()) {
            'fingerprint' => 'بصمة',
            'face' => 'وش',
            'iris' => 'قزحية',
            'strong' => 'بصمة قوية',
            'weak' => 'بصمة بسيطة',
            _ => t,
          })
      .toSet()
      .join(' و');
  return 'الجهاز جاهز: $names متسجّلة';
}
