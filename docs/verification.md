# خطة التحقق — SADA

المخطط الحقيقي في مشروع Supabase (ref `egdzitjhjtbloovqhxta`)، والمرجع في `docs/live-schema.sql`.
حالة اليوم: ٢٣ ديسمبر ٢٠٢٦. «تم» هنا يعني نُفّذ على قاعدة البيانات الحية أو على الرابط المنشور، لا على الكود فقط.

| # | البند | الحالة | ما لوحظ فعلًا |
|---|-------|--------|----------------|
| 1 | إنشاء حساب ودخول بكود البريد | تم | على https://elnagarsmart.github.io/SADA/ : كود ٨ أرقام وصل من SMTP المشروع، الدخول نجح |
| 2 | كود خطأ يُرفض | تم | 400 validation_failed عند إرسال الكود بدون نص |
| 3 | إكمال الملف الشخصي | تم | حُفظ `sadatestc` في profiles وظهرت الشاشة الرئيسية |
| 4 | اسم مستخدم فريد | تم | حساب ثانٍ حاول أخذ اسم الأول: 409 duplicate key |
| 5 | أحرف كبيرة في اسم المستخدم | تم | مرفوضة بقيد `profiles_username_check`، والتطبيق يحوّل للحروف الصغيرة |
| 6 | طلب صداقة | تم | أرسل A إلى B، ورآه B بحالة pending |
| 7 | قبول الطلب | تم | B قبله فصار accepted |
| 8 | تسجيل صوتي | لم يُختبر على جهاز | الميكروفون غير متاح في المتصفح الآلي |
| 9 | استيراد ملف | لم يُختبر على جهاز | — |
| 10 | حفظ النسخة الأصلية | تم | الملف المرفوع نُزّل بنفس البايتات (4012 بايت) من رابط موقّع |
| 11 | مشاركة (إنشاء) | **معطّل** | كل إدخال في recording_shares يفشل: 42P17 infinite recursion in policy |
| 12 | مشاركة: قبول المستلم | محجوب | ينتظر إصلاح السياسة |
| 13 | صلاحية التنزيل | محجوب | — |
| 14 | صلاحية النص | جزئي | النص مخفي بدون صلاحية (تم)، والظهور بالصلاحية ينتظر المشاركة |
| 15 | إعادة المشاركة | محجوب | — |
| 16 | إلغاء المشاركة | محجوب | — |
| 17 | عزل RLS بين المستخدمين | تم | B لا يرى تسجيلات A غير المشاركة، ولا يوقّع ملفها الصوتي (404) |
| 18 | منع الغير من الكتابة باسم مالك آخر | تم | إدخال تسجيل بمالك مختلف: 403 |
| 19 | بناء المنصات | جزئي | أندرويد وويندوز والويب تبنى بنجاح؛ ماك وiOS ينتظران runner من GitHub |

## فجوات معروفة

- **ضغط الملفات المستوردة:** يُحفظ الأصل كما هو ويُشغّل مباشرة. عمل نسخة مضغوطة للأصل يحتاج تحويلًا على الجهاز (ffmpeg-kit) ولم يُضف بعد. يُراجع لو بدأ يستورد ملفات كبيرة.
- **إضافة الأصدقاء بكل الطرق:** البحث باسم المستخدم والاسم الظاهر فقط. ينقص رقم الهاتف، جهات الاتصال، رابط دعوة، QR.
- **التفريغ التلقائي:** النص يُخزّن ويُشارك بصلاحيات، ولا يوجد محرّك صوت إلى نص بعد.
- **iOS وماك:** البناء يحتاج runner من GitHub؛ حساب هذا المستودع لا يحصل عليه غالبًا.
- **مشاركة الصوت من التخزين:** تعتمد على سياسات دلو `sada-audio`، ومسار الملف `<uid>/<recording id>/<file>`.

## Storage move to Backblaze B2 (23 Dec 2026)

Recordings now live in the private B2 bucket `sada-audio`, reached only through
the `sada-upload-url` function. The app never holds a bucket credential: it asks
for a short-lived presigned URL, uploads the original untouched, and asks again
for a listen or download URL so the server checks permission every time.

Run against the live function with two fresh accounts:

| Step | Result |
| --- | --- |
| upload ticket + PUT to B2 | 200, returned `storage_path` matches the row |
| listen URL fetch | 200, 2012 bytes, byte-identical to the upload |
| download URL fetch | 200, byte-identical |
| recipient with no share | 403 forbidden |
| share pending | 403 forbidden |
| share accepted, listen allowed | 200 |
| download without permission | 403 download_not_allowed |
| owner grants download | 200 |
| owner revokes | 403 again |
| owner listen / download | 200 / 200 |

Every one of those codes reaches the UI as an Arabic sentence, never as a raw
code (see `lib/src/storage/storage_failure.dart`).
