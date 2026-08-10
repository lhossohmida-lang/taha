# برومتات فيديوهات صفحة الهبوط — محل طه

المحل يبيع **صنفين فقط**: **الحجاب** و**روب الحجاب**.
كل برومت هنا مكتوب على هذا الأساس — لا عبايات ولا قنادر ولا فساتين سهرة.

جاهزة للصق في أي مولّد فيديو (Kling · Runway · Veo · Sora · Pika).
مكتوبة بالإنجليزية لأن كل المولّدات تفهمها أفضل، مع شرح عربي لكل مشهد.

## إعدادات موحّدة لكل المقاطع

| الإعداد | القيمة | السبب |
|---|---|---|
| Aspect ratio | **16:9** | الخلفية ملء الشاشة على الحاسوب |
| Duration | **5–8 ثوانٍ** | تُكرَّر بحلقة، فالأقصر أنظف |
| Audio / Sound | **off** | الفيديو صامت في المتصفّح |
| Resolution | **720p** | كافٍ لخلفية معتمة، وأخفّ بكثير |
| Camera | حركة بطيئة جداً | النص يُقرأ فوقه |

> ⚠️ **مهم:** في المرة السابقة ولّدتَها **عمودية 9:16**، فاضطررت لتحويلها إلى 16:9
> بحشو ضبابي على الجانبين. اختر **16:9 صراحةً** هذه المرة لتخرج بجودة أعلى.

**قاعدة ذهبية:** الثلث السفلي يبقى داكناً وهادئاً — النص الأبيض يوضع هناك.
لا تكتب أي نص أو شعار داخل الفيديو؛ النصوص تُضاف برمجياً بالعربية.

**الحلقة السلسة:** اطلب `seamless loop` أو اجعل اللقطة تبدأ وتنتهي بنفس الإطار.

---

## ① `01-hero.mp4` — الافتتاحية

> امرأة ترتدي حجاباً أنيقاً وروب حجاب، تستدير ببطء نحو الكاميرا.

```text
Cinematic slow-motion portrait of a woman wearing an elegant plain hijab and a
long loose modest robe (abaya-style overcoat) in soft muted tones. She stands in
a minimal warm-lit studio with a deep plum backdrop. She turns her head slowly
and gracefully toward the camera; the light chiffon hijab fabric settles softly
with the movement. Single soft key light from the left, deep shadows, shallow
depth of field, subtle film grain. Camera: extremely slow push-in, almost
imperceptible. Colour grade: deep plum, warm beige and soft gold, rich blacks.
Editorial modest-fashion film, 35mm anamorphic look. Lower third stays dark and
uncluttered. No text, no logos, no captions. Seamless loop.
```

**Negative:** `text, watermark, logo, fast motion, camera shake, distorted hands, extra fingers, harsh lighting, blown highlights, uncovered hair`

---

## ② `02-collections.mp4` — الصنفان

> عرض هادئ لحجابات مطويّة وروبات معلّقة — الصنفان اللذان نبيعهما فقط.

```text
Slow cinematic tracking shot inside a warm minimal boutique: on the right a neat
stack of folded chiffon hijabs in beige, black, navy, dusty rose and olive; on
the left two long loose modest robes hanging on a simple rail, fabric falling
straight and clean. Warm golden lamp light, gentle bokeh, fabric edges catching
the light as the camera passes. Camera: smooth slow lateral dolly from right to
left. Colour grade: warm gold and soft mauve, gentle contrast. Luxury retail
film, shallow depth of field, subtle film grain. No people, no text, no logos.
Seamless loop.
```

**Negative:** `text, watermark, logo, dresses, gowns, evening wear, cluttered rails, harsh fluorescent light, fast camera`

---

## ③ `03-craft.mp4` — الخامة

> ماكرو للقماش نفسه: نعومة الشيفون وحافّة الخياطة النظيفة.

```text
Extreme macro shot of fine chiffon hijab fabric moving in very slow motion, light
passing through the weave and revealing individual threads, then drifting to a
perfectly clean stitched hem of a modest robe. Razor-thin depth of field,
background falls into soft darkness. Camera: very slow drift across the fabric.
Colour grade: warm beige and deep plum, soft gold highlights. Fine-art textile
cinematography, macro lens, subtle film grain. No people, no text, no logos.
Seamless loop.
```

**Negative:** `text, watermark, logo, embroidery patterns, sequins, fast motion, flat lighting, plastic-looking fabric, wide shot`

---

## ④ `04-products.mp4` — الجديد

> حجاب وروب على مانيكان خفي، القماش يتموّج بنسيم خفيف.

```text
A long loose modest robe on an invisible mannequin with a soft chiffon hijab
draped beside it, both rippling gently in a soft breeze. Very dark plum studio
background with dramatic rim lighting outlining the silhouettes. The fabric folds
catch and lose the light as they move. Camera: locked off, only the fabric moves.
Colour grade: near-black background, warm gold rim light, rich shadows. Luxury
textile cinematography, slow motion, subtle film grain. No people, no text,
no logos. Seamless loop.
```

**Negative:** `text, watermark, logo, visible mannequin head, bright background, fast wind, fabric tearing, dresses, gowns`

---

## ⑤ `05-cta.mp4` — الختام

> امرأة بحجاب وروب تمشي في مكان هادئ وتلتفت بثقة.

```text
Cinematic closing shot of a woman wearing a plain hijab and a long loose modest
robe, walking slowly away from camera through a calm dimly lit interior with warm
pools of golden light. She pauses and turns her head back toward the camera with
quiet confidence, then continues. Deep plum and warm beige tones, gold highlights,
cinematic bokeh, shallow depth of field. Camera: slow follow from behind at
walking pace. Editorial modest-fashion film, 35mm look, subtle film grain. Lower
third stays dark. No text, no logos. Seamless loop.
```

**Negative:** `text, watermark, logo, bright daylight, crowded scene, camera shake, distorted face, uncovered hair`

---

## طريقة أسرع وأدق: image-to-video

الصور السابقة من Canva محفوظة في هذا المجلد بلاحقة `-src.png`. معظم المولّدات
تقبل صورة كإطار بداية (`start_image`)، وهذا يعطي ثباتاً بصرياً أعلى بكثير من
النص وحده. **لكن انتبه:** تلك الصور كانت لعبايات لا لحجاب وروب — استعملها فقط
إن كانت مناسبة، وإلا ولّد من النص مباشرة.

---

## بعد الحصول على المقاطع

سمّ الملفات النازلة `01-hero-raw.mp4` ... `05-cta-raw.mp4` وضعها في
`store-web/public/videos`، ثم شغّل هذا من نفس المجلد:

```bash
FF="/c/anis broger/nora/NORA/node_modules/ffmpeg-static/ffmpeg.exe"
for n in 01-hero 02-collections 03-craft 04-products 05-cta; do
  "$FF" -nostdin -y -i "$n-raw.mp4" -vf "scale=-2:720" -c:v libx264 -crf 25 -an -movflags +faststart "$n.mp4"
  "$FF" -nostdin -y -i "$n.mp4" -vframes 1 -c:v libwebp -q:v 80 "$n.webp"
  rm -f "$n-raw.mp4"
done
ls -la *.mp4 *.webp
```

**إن كان المقطع عمودياً رغم كل شيء**، استعمل هذا الأمر بدل السابق ليحوّله إلى
16:9 بحشو ضبابي (وهو ما فعلته في المرة الماضية)، ويزيل العلامة المائية بقصّ
110 بكسل من الأسفل:

```bash
"$FF" -nostdin -y -i "$n-raw.mp4" -filter_complex \
"[0:v]crop=iw:ih-110:0:0,split=2[bg][fg];\
[bg]scale=1280:720:force_original_aspect_ratio=increase,crop=1280:720,gblur=sigma=42,eq=brightness=-0.14:saturation=0.85[bgb];\
[fg]scale=-2:720[fgs];\
[bgb][fgs]overlay=(W-w)/2:0,format=yuv420p" \
  -c:v libx264 -crf 25 -preset slow -an -movflags +faststart "$n.mp4"
```

المستهدف: أقل من 4 ميغابايت للمقطع، بلا صوت، 720p.

### التحقّق

```bash
npm run dev
```

افتح `http://127.0.0.1:5180` ومرّر بالعجلة: يجب أن يتحرّك كل مشهد بفيديوه.
المشهد الخامس (آراء الزبونات) بلا فيديو عمداً — صورة `05-testimonials.webp` فقط.
