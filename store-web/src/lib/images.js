/**
 * تجهيز صور التصاميم في المتصفح ثم رفعها.
 *
 * - اتجاه الكاميرا (EXIF) يُطبَّق فعلياً على البكسلات فلا تصل صورة مقلوبة.
 * - القوامات: تُزال الخلفية الفاتحة وتُقطَّع ورقة الوقفات تلقائياً.
 */
import { CLOUDINARY_PRESET, UPLOAD_URL } from '../firebase';
import { hasTransparency, removeBackground, splitFigures } from './cutout';

const SHEET_SIDE = 2800;
const PHOTO_SIDE = 1800;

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

async function send(canvas, transparent) {
  // سفاري لا يرمّز WebP فيُرجع PNG — كلاهما يحفظ الشفافية.
  const blob = transparent
    ? await toBlob(canvas, 'image/webp', 0.92)
    : await toBlob(canvas, 'image/jpeg', 0.86);

  const form = new FormData();
  form.append('upload_preset', CLOUDINARY_PRESET);
  form.append('folder', 'taha/web');
  form.append('file', blob, `design.${blob.type.split('/')[1]}`);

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
  if (transparent && /^jpe?g$/i.test(body.format || '')) {
    throw new Error('خدمة الصور حوّلت القوام إلى JPG ففقد شفافيته. راجعي إعداد الرفع في Cloudinary.');
  }
  return { url, w: canvas.width, h: canvas.height };
}

/**
 * ملف واحد → قوام أو أكثر مرفوعة. صورة بخلفية معقّدة تُرفض برسالة واضحة.
 */
export async function uploadFigures(file, onStatus = () => {}) {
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
  const canvas = await toCanvas(file, PHOTO_SIDE);
  return send(canvas, hasTransparency(pixels(canvas)));
}

/** تدوير صورة مرفوعة ربع دورة مع عقارب الساعة، ورفع النسخة الجديدة. */
export async function rotateImage(url) {
  const response = await fetch(url).catch(() => null);
  if (!response?.ok) throw new Error('تعذّر تحميل الصورة لتدويرها.');
  const source = await toCanvas(await response.blob(), SHEET_SIDE);
  const canvas = newCanvas(source.height, source.width);
  const ctx = canvas.getContext('2d');
  ctx.translate(canvas.width, 0);
  ctx.rotate(Math.PI / 2);
  ctx.drawImage(source, 0, 0);
  return send(canvas, hasTransparency(pixels(canvas)));
}
