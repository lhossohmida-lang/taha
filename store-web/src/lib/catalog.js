/**
 * تصاميم المتجر.
 *
 * المصدر: webStore/{storeId}/looks — يكتبها صاحب الموقع من /admin، ولا علاقة
 * لها بمخزون تطبيق المحل. أي تعديل يظهر للزبونات فوراً بلا إعادة تحميل.
 */
import { collection, doc, onSnapshot } from 'firebase/firestore';
import { useEffect, useMemo, useState } from 'react';
import { db, STORE_ID } from '../firebase';
import { SAMPLE_LOOKS } from './sample';

export const looksRef = () => collection(db, 'webStore', STORE_ID, 'looks');
export const settingsRef = () => doc(db, 'webStore', STORE_ID, 'meta', 'settings');

export const DEFAULT_SETTINGS = {
  title: 'تشكيلة 2027',
  subtitle:
    'ألبسة نسائية شرعية بخامات مريحة وألوان هادئة، من محل طه بعين التوتة. التوصيل لكل ولايات الجزائر.',
  // كل كم ثانية ينتقل العرض وحده إلى الموديل التالي. 0 = لا ينتقل وحده.
  autoplay: 4,
};

/** مدة الانتقال التلقائي بالثواني من قيمة محفوظة (قديمة أو مكتوبة باليد). */
export function autoplaySeconds(value) {
  const n = Number(value);
  if (!Number.isFinite(n)) return DEFAULT_SETTINGS.autoplay;
  return n <= 0 ? 0 : Math.min(60, Math.max(1, n));
}

/**
 * تحويل رابط Cloudinary إلى نسخة مُحسَّنة (حجم + صيغة تلقائية).
 * c_limit: لا نكبّر صورة صغيرة. الشفافية محفوظة.
 */
export function optimizedImage(url, width = 600) {
  if (!url || typeof url !== 'string') return '';
  if (!url.includes('res.cloudinary.com') || !url.includes('/upload/')) return url;
  return url.replace('/upload/', `/upload/c_limit,w_${width},q_auto,f_auto/`);
}

/** رابط كامل يفهمه تطبيق المحل حين يعرض صورة الطلبية. */
export function absoluteUrl(url) {
  if (!url) return '';
  return new URL(url, window.location.origin).href;
}

const strings = (v) => (Array.isArray(v) ? v.filter((x) => typeof x === 'string' && x) : []);
const unique = (list) => [...new Set(list.map((x) => x.trim()).filter(Boolean))];

const GIF = /\.gif($|\?)/i;

/**
 * القوام: {url, w, h, color, anim} — color اسم لون المنتج في هذه الصورة
 * (اختياري)، وanim صورة متحركة لم تُقصّ خلفيتها.
 */
const toFigure = (f) => ({
  url: f.url,
  w: Number(f.w) || 0,
  h: Number(f.h) || 0,
  color: typeof f.color === 'string' ? f.color.trim() : '',
  anim: f.anim === true || GIF.test(f.url),
});

export function normalizeLook(id, d = {}) {
  const figures = (Array.isArray(d.figures) ? d.figures : []).filter((f) => f?.url).map(toFigure);
  const images = strings(d.images);
  return {
    id,
    name: d.name || '',
    description: d.description || '',
    price: Number(d.price || 0),
    category: d.category || '',
    // نفصل المحفوظ أيضاً: منتجات قديمة حُفظت «46.48.50» قيمةً واحدة.
    sizes: unique(strings(d.sizes).flatMap(splitList)),
    // كل لون له صورة يظهر ضمن الألوان حتى لو لم يُكتب في القائمة.
    colors: unique([...strings(d.colors).flatMap(splitList), ...figures.map((f) => f.color)]),
    inStock: d.inStock !== false,
    hidden: d.hidden === true,
    order: Number(d.order || 0),
    figures,
    pieces: (Array.isArray(d.pieces) ? d.pieces : []).filter((p) => p?.name),
    // الصور المرفوعة كما هي، بلا خلط مع القوامات (لوحة التحكم تحفظهما منفصلين).
    gallery: images,
    // ما تراه الزبونة: صور العرض ثم القوامات.
    images: [...images, ...figures.map((f) => f.url)],
    // الصور المتحركة: خلفيتها باقية، فتُمزج مع خلفية الصفحة (mix-blend-mode).
    animated: [...images.filter((u) => GIF.test(u)), ...figures.filter((f) => f.anim).map((f) => f.url)],
  };
}

/** هل هذه الصورة من صور المنتج المتحركة؟ */
export const isAnimatedImage = (look, url) => Boolean(url) && (look?.animated || []).includes(url);

/** صورة لون معيّن من المنتج، أو '' إن لم تكن له صورة. */
export const colorImage = (look, color) =>
  (color && look.figures.find((f) => f.color === color)?.url) || '';

/** رابط صفحة المنتج، مع اللون إن عُرف. */
export const productPath = (look, color) =>
  `/product/${look.id}${color ? `?color=${encodeURIComponent(color)}` : ''}`;

/** سعر مكتوب باليد: يقبل الأرقام العربية والمسافات. فارغ = 0 (عند الطلب). */
export function toPrice(text) {
  const digits = String(text ?? '')
    .replace(/[\u0660-\u0669]/g, (d) => String(d.charCodeAt(0) - 0x0660))
    .replace(/\s/g, '');
  const n = Number(digits);
  return Number.isFinite(n) && n > 0 ? n : 0;
}

/** كُتب شيء في خانة السعر ولا يُقرأ رقماً (مثل «4,500 دج»). */
export function isBadPrice(text) {
  const typed = String(text ?? '').trim();
  return typed !== '' && !/^[0٠]+$/.test(typed) && !toPrice(typed);
}

/** شكل وثيقة الموديل كما تُحفظ في القاعدة. */
export function lookDocument(look) {
  return {
    name: look.name,
    category: look.category || '',
    price: toPrice(look.price),
    description: look.description || '',
    sizes: look.sizes || [],
    colors: unique([...(look.colors || []), ...(look.figures || []).map((f) => f.color || '')]),
    inStock: look.inStock !== false,
    hidden: look.hidden === true,
    figures: (look.figures || []).map(({ url, w, h, color, anim }) => ({
      url,
      w: w || 0,
      h: h || 0,
      ...(color?.trim() ? { color: color.trim() } : {}),
      ...(anim ? { anim: true } : {}),
    })),
    images: look.images || [],
    pieces: (look.pieces || [])
      .filter((p) => p.name?.trim())
      .map((p) => ({ name: p.name.trim(), price: toPrice(p.price), image: p.image || '' })),
    order: look.order || 0,
  };
}

const SIZE_LETTERS = /^(?:xs|s|m|l|xl|xxl|xxxl|\d?xl)$/i;
const NUMBER_SIZE = /^[\d٠-٩]{2,3}$/;

/** «46.48.50» و«38 40» و«S-M-L» مقاسات متعدّدة، أمّا «38.5» فمقاس واحد. */
function splitSizes(part) {
  const bits = part.split(/[./\\ –-]+/).filter(Boolean);
  const all = bits.length > 1 && bits.every((b) => NUMBER_SIZE.test(b) || SIZE_LETTERS.test(b));
  return all ? bits : [part];
}

/**
 * قائمة ألوان أو مقاسات كُتبت بأي فاصل: «38، 40» أو «نوار _ مارون» أو
 * «46.48.50». المسافة وحدها لا تفصل، فالاسم قد يكون كلمتين «فار ميليتار».
 */
export function splitList(text) {
  return unique(
    String(text || '')
      // نقطة ليست بين رقمين = فاصل بين لونين.
      .replace(/([^\d٠-٩\s])\./g, '$1,')
      .replace(/\.(?=[^\d٠-٩])/g, ',')
      .split(/[,،;؛_|+\r\n\t]|\s[-–]\s|\s{2,}/)
      .map((s) => s.trim())
      .flatMap(splitSizes),
  );
}

export const sortLooks = (list) =>
  [...list].sort((a, b) => a.order - b.order || a.name.localeCompare(b.name, 'ar'));

/** كل التصاميم كما هي في القاعدة (للوحة التحكم). */
export function useAllLooks() {
  const [looks, setLooks] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState(null);

  useEffect(() => {
    if (!STORE_ID) {
      setError('لم يُضبط VITE_STORE_ID');
      setLoading(false);
      return undefined;
    }
    return onSnapshot(
      looksRef(),
      { includeMetadataChanges: true },
      (snap) => {
        // فارغ من الذاكرة المحلية لا يعني «لا تصاميم»: ننتظر ردّ الخادم، حتى
        // لا يظهر النموذج مكان تصاميم صاحب الموقع.
        if (snap.empty && snap.metadata.fromCache) return;
        setLooks(sortLooks(snap.docs.map((d) => normalizeLook(d.id, d.data()))));
        setLoading(false);
        setError(null);
      },
      (err) => {
        console.error('looks snapshot error', err);
        setError(err.message);
        setLoading(false);
      },
    );
  }, []);

  return { looks, loading, error };
}

/** التصاميم المعروضة للزبونة: {products, loading, error}. */
export function useCatalog() {
  const { looks, loading, error } = useAllLooks();
  const products = useMemo(() => {
    if (loading || error) return [];
    if (!looks.length) return SAMPLE_LOOKS.map((l) => normalizeLook(l.id, l));
    return looks.filter((l) => !l.hidden);
  }, [looks, loading, error]);
  return { products, loading, error };
}

export function useSettings() {
  const [settings, setSettings] = useState(DEFAULT_SETTINGS);
  useEffect(() => {
    if (!STORE_ID) return undefined;
    return onSnapshot(
      settingsRef(),
      (snap) => setSettings({ ...DEFAULT_SETTINGS, ...(snap.data() || {}) }),
      (err) => console.error('settings snapshot error', err),
    );
  }, []);
  return settings;
}

/** الفئات الموجودة فعلياً مع عدد تصاميم كل واحدة. */
export function useCategories(products) {
  return useMemo(() => {
    const counts = new Map();
    products.forEach((p) => {
      if (p.category) counts.set(p.category, (counts.get(p.category) || 0) + 1);
    });
    return [...counts.entries()]
      .map(([name, count]) => ({ name, count }))
      .sort((a, b) => b.count - a.count);
  }, [products]);
}

/** تصفية وبحث. */
export function filterProducts(products, { query = '', category = '', size = '', color = '' }) {
  const q = query.trim().toLowerCase();
  return products.filter((p) => {
    if (category && p.category !== category) return false;
    if (size && !p.sizes.includes(size)) return false;
    if (color && !p.colors.includes(color)) return false;
    if (q && !`${p.name} ${p.description} ${p.category}`.toLowerCase().includes(q)) return false;
    return true;
  });
}

export function formatPrice(value) {
  const n = Number(value || 0);
  return n > 0 ? `${n.toLocaleString('fr-DZ')} د.ج` : 'السعر عند الطلب';
}
