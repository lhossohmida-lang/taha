/**
 * تجهيز صور التصاميم في المتصفح ثم رفعها.
 *
 * - اتجاه الكاميرا (EXIF) يُطبَّق فعلياً على البكسلات فلا تصل صورة مقلوبة.
 * - القوامات: تُزال الخلفية الفاتحة وتُقطَّع ورقة الوقفات تلقائياً.
 * - الصور المتحركة (GIF / WebP / APNG) تُرفع كما هي: الرسم على canvas يُبقي
 *   الإطار الأول فقط فتضيع الحركة. لا تُزال خلفيتها؛ الموقع يمزجها مع خلفيته.
 */
import { CLOUDINARY_PRESET, UPLOAD_URL } from '../firebase';
import { hasTransparency, removeBackground, splitFigures } from './cutout';

const SHEET_SIDE = 2800;
const PHOTO_SIDE = 1800;
// حدّ Cloudinary للصور في الخطة المجانية.
const MAX_ANIMATED_BYTES = 10 * 1024 * 1024;

const ascii = (bytes, at, length) => String.fromCharCode(...bytes.subarray(at, at + length));

/** هل البايتات صورة متحركة؟ GIF بأكثر من إطار، أو WebP فيه ANIM، أو APNG. */
export function isAnimatedBytes(bytes) {
  if (bytes.length < 16) return false;
  const head = ascii(bytes, 0, 6);
  if (head === 'GIF87a' || head === 'GIF89a') {
    // كل إطار يسبقه «Graphic Control Extension»: 21 F9 04.
    let frames = 0;
    for (let i = 13; i < bytes.length - 2 && frames < 2; i += 1) {
      if (bytes[i] === 0x21 && bytes[i + 1] === 0xf9 && bytes[i + 2] === 0x04) frames += 1;
    }
    return frames > 1;
  }
  if (ascii(bytes, 0, 4) === 'RIFF' && ascii(bytes, 8, 4) === 'WEBP') {
    // VP8X يحمل علَم الحركة (البت الثاني).
    return ascii(bytes, 12, 4) === 'VP8X' && (bytes[20] & 0x02) !== 0;
  }
  if (bytes[0] === 0x89 && ascii(bytes, 1, 3) === 'PNG') {
    // APNG: مقطع acTL قبل أول IDAT.
    for (let at = 8; at + 8 <= bytes.length; ) {
      const length =
        ((bytes[at] << 24) | (bytes[at + 1] << 16) | (bytes[at + 2] << 8) | bytes[at + 3]) >>> 0;
      const type = ascii(bytes, at + 4, 4);
      if (type === 'acTL') return true;
      if (type === 'IDAT' || type === 'IEND') return false;
      at += 12 + length;
    }
  }
  return false;
}

export async function isAnimated(blob) {
  return isAnimatedBytes(new Uint8Array(await blob.arrayBuffer()));
}

/** أبعاد الإطار الأول. */
async function sizeOf(blob) {
  const url = URL.createObjectURL(blob);
  try {
    const img = new Image();
    img.src = url;
    await img.decode();
    return { w: img.naturalWidth, h: img.naturalHeight };
  } finally {
    URL.revokeObjectURL(url);
  }
}

function newCanvas(width, height) {
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  return canvas;
}

async function decode(blob) {
  try {
    return await createImageBitmap(blob, { imageOrientation: 'from-image' });
  } catch {
    const url = URL.createObjectURL(blob);
    try {
      const img = new Image();
      img.src = url;
      await img.decode();
      return img;
    } catch {
      throw new Error('تعذّرت قراءة الصورة. استعمل صيغة JPG أو PNG أو WebP.');
    } finally {
      URL.revokeObjectURL(url);
    }
  }
}

async function toCanvas(blob, maxSide) {
  const source = await decode(blob);
  const scale = Math.min(1, maxSide / Math.max(source.width, source.height));
  const canvas = newCanvas(Math.round(source.width * scale), Math.round(source.height * scale));
  canvas.getContext('2d').drawImage(source, 0, 0, canvas.width, canvas.height);
  return canvas;
}

const pixels = (canvas) =>
  canvas.getContext('2d', { willReadFrequently: true }).getImageData(0, 0, canvas.width, canvas.height);

function fromPixels({ data, width, height }) {
  const canvas = newCanvas(width, height);
  canvas.getContext('2d').putImageData(new ImageData(data, width, height), 0, 0);
  return canvas;
}

const toBlob = (canvas, type, quality) =>
  new Promise((resolve, reject) => {
    canvas.toBlob((b) => (b ? resolve(b) : reject(new Error('تعذّر تجهيز الصورة'))), type, quality);
  });

async function post(blob, name) {
  const form = new FormData();
  form.append('upload_preset', CLOUDINARY_PRESET);
  form.append('folder', 'taha/web');
  form.append('file', blob, name);

  let response;
  try {
    response = await fetch(UPLOAD_URL, { method: 'POST', body: form });
  } catch {
    throw new Error('تعذّر الاتصال بخدمة الصور. تحقّق من الإنترنت.');
  }
  const body = await response.json().catch(() => ({}));
  const url = body.secure_url || body.url;
  if (!response.ok || !url) {
    throw new Error(`فشل رفع الصورة: ${body.error?.message || response.status}`);
  }
  return { url, format: body.format || '' };
}

async function send(canvas, transparent) {
  // سفاري لا يرمّز WebP فيُرجع PNG — كلاهما يحفظ الشفافية.
  const blob = transparent
    ? await toBlob(canvas, 'image/webp', 0.92)
    : await toBlob(canvas, 'image/jpeg', 0.86);
  const { url, format } = await post(blob, `design.${blob.type.split('/')[1]}`);
  if (transparent && /^jpe?g$/i.test(format)) {
    throw new Error('خدمة الصور حوّلت القوام إلى JPG ففقد شفافيته. راجعي إعداد الرفع في Cloudinary.');
  }
  return { url, w: canvas.width, h: canvas.height };
}

/** صورة متحركة تُرفع كما هي، بلا قصّ ولا تصغير. */
async function sendAnimated(file) {
  if (file.size > MAX_ANIMATED_BYTES) {
    throw new Error('الصورة المتحركة أكبر من 10 ميغابايت. صغّر أبعادها أو عدد إطاراتها ثم أعد رفعها.');
  }
  const { w, h } = await sizeOf(file);
  const extension = (file.type.split('/')[1] || 'gif').replace('apng', 'png');
  const { url } = await post(file, `design.${extension}`);
  return { url, w, h, anim: true };
}

/**
 * ملف واحد → قوام أو أكثر مرفوعة. صورة بخلفية معقّدة تُرفض برسالة واضحة.
 */
export async function uploadFigures(file, onStatus = () => {}) {
  if (await isAnimated(file)) {
    onStatus('رفع صورة متحركة…');
    return [await sendAnimated(file)];
  }
  onStatus('إزالة الخلفية…');
  const canvas = await toCanvas(file, SHEET_SIDE);
  const image = pixels(canvas);
  const cut = hasTransparency(image) ? image : removeBackground(image);
  if (!cut) {
    throw new Error(
      'خلفية هذه الصورة ليست بيضاء ولا شفافة. ارفعها بخلفية شفافة (PNG) أو بيضاء، أو أضفها ضمن «صور العرض» داخل صفحة الموديل.',
    );
  }
  const figures = splitFigures(cut);
  if (!figures.length) throw new Error('لم نجد قواماً في الصورة.');

  const out = [];
  for (let i = 0; i < figures.length; i += 1) {
    onStatus(figures.length > 1 ? `رفع القوام ${i + 1} من ${figures.length}…` : 'رفع…');
    out.push(await send(fromPixels(figures[i]), true));
  }
  return out;
}

/** صورة عرض عادية: تُرفع كما هي (بعد ضبط الاتجاه والحجم). */
export async function uploadPhoto(file) {
  if (await isAnimated(file)) return sendAnimated(file);
  const canvas = await toCanvas(file, PHOTO_SIDE);
  return send(canvas, hasTransparency(pixels(canvas)));
}

/** تدوير صورة مرفوعة ربع دورة مع عقارب الساعة، ورفع النسخة الجديدة. */
export async function rotateImage(url) {
  const response = await fetch(url).catch(() => null);
  if (!response?.ok) throw new Error('تعذّر تحميل الصورة لتدويرها.');
  const blob = await response.blob();
  if (await isAnimated(blob)) {
    // الرسم على canvas يُفقدها الحركة: Cloudinary يدوّرها عند التوصيل.
    if (!url.includes('/upload/')) throw new Error('لا يمكن تدوير هذه الصورة المتحركة.');
    const { w, h } = await sizeOf(blob);
    return { url: url.replace('/upload/', '/upload/a_90/'), w: h, h: w, anim: true };
  }
  const source = await toCanvas(blob, SHEET_SIDE);
  const canvas = newCanvas(source.height, source.width);
  const ctx = canvas.getContext('2d');
  ctx.translate(canvas.width, 0);
  ctx.rotate(Math.PI / 2);
  ctx.drawImage(source, 0, 0);
  return send(canvas, hasTransparency(pixels(canvas)));
}
