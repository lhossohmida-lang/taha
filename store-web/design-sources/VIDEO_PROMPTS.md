# برومتات فيديوهات صفحة الهبوط — محل طه للألبسة النسائية

برومتات جاهزة للصق في أي مولّد فيديو (Kling · Seedance · Runway · Veo · Sora · Pika).
مكتوبة بالإنجليزية لأن كل المولّدات تفهمها أفضل، مع شرح عربي لكل مشهد.

## إعدادات موحّدة لكل المقاطع

| الإعداد | القيمة | السبب |
|---|---|---|
| Aspect ratio | **16:9** | الخلفية ملء الشاشة |
| Duration | **5–8 ثوانٍ** | تُكرَّر بحلقة، فالأقصر أنظف |
| Audio / Sound | **off** | الفيديو صامت (`muted` في المتصفّح) |
| Resolution | **720p** | كافٍ لخلفية معتمة، وأخفّ بكثير |
| Camera | حركة بطيئة جداً | النص يُقرأ فوقه |

**قاعدة ذهبية:** الثلث السفلي يجب أن يبقى داكناً وهادئاً — النص الأبيض يوضع هناك.
لا تكتب أي نص أو شعار داخل الفيديو؛ النصوص تُضاف برمجياً بالعربية.

**الحلقة السلسة:** اطلب `seamless loop` أو اجعل اللقطة تبدأ وتنتهي بنفس الإطار،
وإلا ستظهر قفزة عند التكرار.

---

## ① `01-hero.mp4` — الافتتاحية

> امرأة بعباية سوداء فاخرة وحجاب بتطريز ذهبي، تستدير ببطء نحو الكاميرا.

```text
Cinematic slow-motion portrait of an elegant woman wearing a flowing black abaya
and matching hijab with delicate gold thread embroidery on the shoulder. She stands
in a minimal warm-lit studio with a deep burgundy-plum backdrop. She turns her head
slowly and gracefully toward the camera, fabric shifting softly with the movement.
Single soft key light from the left, deep shadows, shallow depth of field, subtle
film grain. Camera: extremely slow push-in, almost imperceptible. Colour grade:
deep plum and warm gold, rich blacks. Editorial fashion film, 35mm anamorphic look.
Lower third stays dark and uncluttered. No text, no logos, no captions.
Seamless loop.
```

**Negative:** `text, watermark, logo, fast motion, camera shake, distorted hands, extra fingers, harsh lighting, blown highlights`

---

## ② `02-collections.mp4` — التشكيلات

> مونتاج ألبسة نسائية جزائرية فضفاضة على مانيكانات في بوتيك دافئ الإضاءة.

```text
Slow cinematic tracking shot gliding past a row of mannequins dressed in flowing
Algerian modest women's garments — abayas, djellabas, kaftans and long loose dresses
in cream, black, deep plum and sage. Warm boutique interior, soft golden lamp light,
gentle bokeh in the background, fabric edges catching the light as the camera passes.
Camera: smooth slow lateral dolly from right to left. Colour grade: warm gold and
soft mauve, gentle contrast. Luxury retail film, shallow depth of field, subtle
film grain. No people, no text, no logos. Seamless loop.
```

**Negative:** `text, watermark, logo, cluttered background, harsh fluorescent light, fast camera, warped fabric`

---

## ③ `03-craft.mp4` — الخامة والحِرفة

> ماكرو شديد القرب: خيط ذهبي يُطرَّز على قماش فاخر.

```text
Extreme macro shot of a gold metallic thread being embroidered into rich dark fabric,
forming an intricate arabesque pattern. The needle moves slowly, the thread catches
a warm highlight as it is pulled through. Individual fibres of the textile visible,
razor-thin depth of field, background falls into soft darkness. Camera: very slow
drift across the embroidery. Colour grade: deep black-plum fabric, warm gold accents.
Fine-art detail cinematography, macro lens, subtle film grain. No people, no text,
no logos. Seamless loop.
```

**Negative:** `text, watermark, logo, fast motion, flat lighting, plastic-looking fabric, wide shot`

---

## ④ `04-products.mp4` — الجديد

> عباية على مانيكان خفي، القماش يتموّج بنسيم خفيف، خلفية داكنة وإضاءة حافّية.

```text
An elegant black abaya with fine gold trim on an invisible mannequin, the long
fabric rippling and flowing gently in a soft breeze. Very dark plum studio
background with dramatic rim lighting outlining the silhouette of the garment.
The fabric folds catch and lose the light as they move. Camera: locked off, only
the fabric moves. Colour grade: near-black background, warm gold rim light,
rich shadows. Luxury textile cinematography, slow motion, subtle film grain.
No people, no text, no logos. Seamless loop.
```

**Negative:** `text, watermark, logo, visible mannequin head, bright background, fast wind, fabric tearing`

---

## ⑤ `05-cta.mp4` — الختام

> امرأة بلباس محتشم أنيق تمشي في مكان فاخر خافت الإضاءة وتلتفت بثقة.

```text
Cinematic closing shot of an elegant woman in a long modest dress and headscarf
walking slowly away from camera through a dimly lit luxurious interior with warm
pools of golden light. She pauses and turns her head back toward the camera with
quiet confidence, then continues. Deep plum and dark mauve tones, warm gold
highlights, strong cinematic bokeh, shallow depth of field. Camera: slow follow
from behind at walking pace. Editorial fashion film still-in-motion, 35mm look,
subtle film grain. Lower third stays dark. No text, no logos. Seamless loop.
```

**Negative:** `text, watermark, logo, bright daylight, crowded scene, camera shake, distorted face`

---

## طريقة أسرع وأدق: image-to-video

الصور التي ولّدها Canva محفوظة في هذا المجلد بلاحقة `-src.png`. معظم المولّدات
تقبل صورة كإطار بداية (`start_image`)، وهذا يعطي **ثباتاً بصرياً أعلى بكثير** من
النص وحده — نفس الشخصية ونفس الألوان.

الطريقة: ارفع `01-hero-src.png` كـ start frame، وألصق برومت المشهد ①، واطلب
حركة بسيطة فقط (`slow head turn, fabric shifts, camera pushes in very slowly`).

---

## بعد الحصول على المقاطع

ضعها في `store-web/public/videos` بهذه الأسماء بالضبط — **لا تعديل كود إطلاقاً**:

```
01-hero.mp4   02-collections.mp4   03-craft.mp4   04-products.mp4   05-cta.mp4
```

### الضغط وتوليد صور الـposter

سمِّ الملفات النازلة من الموقع `01-hero-raw.mp4` ... `05-cta-raw.mp4` وضعها في
`store-web/public/videos`، ثم شغّل هذا من مجلد `store-web/public/videos`:

```bash
FF="/c/anis broger/nora/NORA/node_modules/ffmpeg-static/ffmpeg.exe"
for n in 01-hero 02-collections 03-craft 04-products 05-cta; do
  "$FF" -y -i "$n-raw.mp4" -vf "scale=-2:720" -c:v libx264 -crf 25 -an -movflags +faststart "$n.mp4"
  "$FF" -y -i "$n.mp4" -vframes 1 -c:v libwebp -q:v 80 "$n.webp"
  rm -f "$n-raw.mp4"
done
ls -la *.mp4 *.webp
```

المستهدف: أقل من 4 ميغابايت للمقطع، بلا صوت، 720p.

**إن كان الملف النازل صغيراً و720p أصلاً**، يكفي إعادة تسميته إلى `01-hero.mp4`
مباشرة دون ضغط — لكن ولّد الـ`.webp` على أي حال:

```bash
"$FF" -y -i 01-hero.mp4 -vframes 1 -c:v libwebp -q:v 80 01-hero.webp
```

### التحقّق بعد الاستبدال

```bash
npm run dev
```

افتح `http://127.0.0.1:5180` ومرّر بالعجلة: يجب أن يتحرّك كل مشهد بفيديوه.
المشهد الخامس (آراء الزبونات) بلا فيديو عمداً — صورة `05-testimonials.webp` فقط.
