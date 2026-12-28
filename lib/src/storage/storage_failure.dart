/// A storage failure the user should read as a plain Arabic sentence, never as
/// a raw error code.
class StorageFailure implements Exception {
  StorageFailure(this.code, {this.status});

  /// The machine code returned by the storage service, e.g. `no_file`.
  final String code;
  final int? status;

  /// Arabic text for the UI.
  String get message {
    switch (code) {
      case 'unauthorized':
        return 'انتهت الجلسة، سجّل دخول تاني وجرب.';
      case 'forbidden':
        return 'مش مسموح لك بالوصول للتسجيل ده.';
      case 'download_not_allowed':
        return 'صاحب التسجيل مش سامح بالتنزيل.';
      case 'listen_not_allowed':
        return 'صاحب التسجيل مش سامح بالاستماع.';
      case 'no_file':
        return 'ملف التسجيل مش موجود على السيرفر.';
      case 'network':
        return 'مفيش اتصال بالسيرفر، جرب تاني.';
      case 'upload_not_stored':
        return 'التسجيل ماتحفظش على السيرفر. جرّب تاني — ومتسيبش الشاشة غير لما يقولك اتحفظ.';
    }
    switch (status) {
      case 401:
        return 'انتهت الجلسة، سجّل دخول تاني وجرب.';
      case 403:
        return 'مش مسموح لك بالوصول للتسجيل ده.';
      case 404:
        return 'ملف التسجيل مش موجود على السيرفر.';
    }
    return 'حصلت مشكلة في التخزين، جرب تاني.';
  }

  @override
  String toString() => message;
}
