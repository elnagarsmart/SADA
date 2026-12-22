# SADA | صدى

تطبيق تسجيل صوتي ومشاركة، مبني بـ Flutter لأربع منصات: أندرويد، ويندوز، ماك، وiOS.
الخلفية على Supabase (مصادقة بكود البريد، تخزين خاص، مشاركة بصلاحيات).

## البنية

- `lib/` — تطبيق Flutter (RTL، واجهة عربية).
- `supabase/migrations/` — مخطط قاعدة البيانات وسياسات RLS. يُنفّذ في مشروع SADA فقط.
- `.github/workflows/native-builds.yml` — تحليل الكود وبناء المنصات ونشر الإصدارات.
- `index.html` — صفحة تنزيل تقرأ ملفات الإصدار من GitHub.

## الإعداد

المفاتيح لا تُخزَّن في المستودع. البناء يستقبلها عبر `--dart-define`:

```
flutter build apk --release \
  --dart-define=SUPABASE_URL=... \
  --dart-define=SUPABASE_ANON_KEY=...
```

في GitHub Actions تُقرأ من متغيرات المستودع `SADA_SUPABASE_URL` و`SADA_SUPABASE_ANON_KEY`.
لا يوضع `service_role` ولا أي مفتاح سري في التطبيق.

## قاعدة البيانات

نفّذ `supabase/migrations/20261222000100_init.sql` داخل SQL Editor في مشروع SADA.
الملف قابل للتشغيل أكثر من مرة، وينشئ الجداول والسياسات ودلو التخزين الخاص.

## حالة البناء

- أندرويد APK: يُبنى على CI.
- ويندوز: مثبّت Inno Setup على CI.
- ماك: حزمة DMG على CI (بدون توقيع Apple).
- iOS: بناء غير موقّع؛ التثبيت الفعلي يحتاج توقيع Apple وحساب مطوّر.
