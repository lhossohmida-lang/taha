# متجر «محل طه للألبسة النسائية»

متجر إلكتروني (React + Vite + Tailwind) متصل بنفس مشروع Firebase الخاص بتطبيق المحل.

## كيف يعمل

```
تطبيق المحل (Flutter)                     المتجر (هذا المشروع)
──────────────────────                    ────────────────────
stores/{storeId}/products     ──نسخ──►    publicCatalog/{storeId}/products
  (خاص: سعر الشراء، المورّد)               (عام: اسم، سعر بيع، صور، مقاسات)
                                                    │
publicOrders/{storeId}/orders  ◄──────────── الطلبيات
  (تظهر في خانة «الطلبات»)
```

المرآة `publicCatalog` تُكتب تلقائياً في **نفس عملية حفظ المنتج**، فأي إضافة في
المخزون تظهر في المتجر فوراً. لا إدخال مزدوج.

**سعر الشراء والمورّد والباركود لا تغادر التطبيق أبداً** — غير موجودة في المرآة.

## التشغيل

```bash
npm install
npm run dev      # http://127.0.0.1:5180
npm run build    # الإنتاج → dist/
```

## الإعداد

انسخ `.env.example` إلى `.env` واملأ:

| المتغيّر | الوصف |
|---|---|
| `VITE_STORE_ID` | uid حساب الأدمن (= storeId) |
| `VITE_WHATSAPP` | رقم واتساب بصيغة دولية بلا `+` مثل `213xxxxxxxxx` |
| `VITE_INSTAGRAM` | معرّف إنستغرام (اختياري) |
| `VITE_FIREBASE_*` | إعدادات مشروع Firebase نفسه المستعمل في التطبيق |

`.env` مستثنى من git.

## الفيديوهات

ضع الملفات في `public/videos` بهذه الأسماء بالضبط — لا حاجة لتعديل أي كود:

```
01-hero.mp4 + 01-hero.webp
02-collections.mp4 + 02-collections.webp
03-craft.mp4 + 03-craft.webp
04-products.mp4 + 04-products.webp
05-cta.mp4 + 05-cta.webp
```

**إن لم توجد الفيديوهات**، تعرض الصفحة الـposter، وإن لم يوجد تعرض تدرّجاً لونياً
أنيقاً — الصفحة تعمل في كل الحالات.

### ضغط الفيديو

`ffmpeg` متاح في `../../nora/NORA/node_modules/ffmpeg-static/ffmpeg.exe`:

```bash
ffmpeg -i input.mp4 -vf scale=-2:720 -c:v libx264 -crf 25 -an -movflags +faststart public/videos/01-hero.mp4
ffmpeg -i public/videos/01-hero.mp4 -vframes 1 -c:v libwebp -q:v 80 public/videos/01-hero.webp
```

المواصفات: ≤720p، بلا صوت، حلقة 8–15 ثانية، أقل من 4 ميغابايت.

## تعديل المشاهد

كل شيء في [`src/landing/scenes.config.js`](src/landing/scenes.config.js) — العنوان،
الوصف، الفيديو، الزر، نوع التخطيط. مصدر الحقيقة الوحيد.

## النشر

`npm run build` ثم ارفع مجلد `dist/`. يعمل على أي استضافة ثابتة
(Vercel / Netlify / Firebase Hosting).

مهم: التطبيق يستعمل توجيهاً من طرف العميل، فاضبط إعادة التوجيه لكل المسارات إلى
`index.html`.

## الأمان

- لا نجمع ولا نخزّن أي بيانات دفع أو بطاقات بنكية إطلاقاً.
- العربون يُنسَّق هاتفياً/واتساب ويُسجَّل يدوياً من لوحة الطلبات في التطبيق.
- الطلبيات غير مقروءة إلا لأصحاب المتجر المسجّلين (تحقّقنا: قراءة عامة = 403).
