# SADA | صدى
تطبيق ويب تقدمي لتسجيل الصوت واستيراده ومشاركته بصلاحيات يحددها المالك.

## المتطلبات
- Node.js 20+
- مشروع Supabase مستقل
- متغيرا البيئة NEXT_PUBLIC_SUPABASE_URL و NEXT_PUBLIC_SUPABASE_ANON_KEY

## التشغيل
```bash
npm install
cp .env.example .env.local
npm run dev
```

## إعداد Supabase
نفّذ محتوى supabase/schema.sql في SQL Editor داخل مشروع SADA. اضبط البريد وOTP من إعدادات Auth. لا تضع service_role أو أي secret في الواجهة.

## الإصدارات
- Android: تجهيز بناء APK عبر GitHub Actions (يلزم إكمال تهيئة Capacitor Android).
- Windows: Electron installer.
- iPhone/iPad: PWA عبر Safari وإضافة إلى الشاشة الرئيسية.
- Mac: تطبيق الويب؛ نسخة سطح مكتب يمكن بناؤها لاحقًا.
- تثبيت iOS الأصلي على جهاز حقيقي أو النشر في App Store يتطلب توقيع Apple وحساب المطور المناسب.

ملاحظة: هذا مستودع تأسيسي، وليس إصدارًا جاهزًا للإنتاج. يجب استكمال المشاركة الآمنة واختبار البناء قبل التوزيع.