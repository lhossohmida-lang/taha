/**
 * تصاميم المتجر.
 *
 * المصدر: webStore/{storeId}/looks — يكتبها صاحب الموقع من /admin، ولا علاقة
 * لها بمخزون تطبيق المحل. أي تعديل يظهر للزبونات فوراً بلا إعادة تحميل.
 */
import { collection, doc, onSnapshot } from 'firebase/firestore';
import { useEffect, useMemo, useState } from 'react';
import { db, STORE_ID } from '../firebase';
import { stageFor } from './lineup';
import { SAMPLE_LOOKS } from './sample';
import { allSoldOut, splitList, stockEntries, strings, unique, variantsFrom, withStock } from './variants';

export { splitList };

export const looksRef = () => collection(db, 'webStore', STORE_ID, 'looks');
export const stockRef = () => collection(db, 'webStore', STORE_ID, 'stock');
export const settingsRef = () => doc(db, 'webStore', STORE_ID, 'meta', 'settings');
export const deliveryRef = () => doc(db, 'webStore', STORE_ID, 'meta', 'delivery');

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
  // أخفاه صاحب المحل من الواجهة المتنقلة (يبقى في صفحة المنتج).
  hide: f.hide === true,
});

export function normalizeLook(id, d = {}, stock = null) {
  const figures = (Array.isArray(d.figures) ? d.figures : []).filter((f) => f?.url).map(toFigure);
  const images = strings(d.images);
  // الكمية المتبقّية الحيّة (وثائق المخزون) تغلب الكمية المكتوبة في الموديل.
  const variants = withStock(
    variantsFrom({
      variants: d.variants,
      colors: d.colors,
      sizes: d.sizes,
      figureColors: figures.map((f) => f.color),
    }),
    id,
    stock,
  );
  return {
    id,
    name: d.name || '',
    description: d.description || '',
    price: Number(d.price || 0),
    // السعر قبل التخفيض: يُعرض مشطوباً حين يكون أكبر من السعر الحالي.
    oldPrice: Number(d.oldPrice || 0) > Number(d.price || 0) && Number(d.price || 0) > 0 ? Number(d.oldPrice) : 0,
    category: d.category || '',
    // لكل لون كميته ومقاساته. وثائق قديمة تُحوَّل: كل لون له كل المقاسات.
    variants,
    sizes: unique(variants.flatMap((v) => v.sizes)),
    // كل لون له صورة يظهر ضمن الألوان حتى لو لم يُكتب في القائمة.
    colors: unique([...variants.map((v) => v.name), ...figures.map((f) => f.color)]),
    // ما يراه الزبون: «متوفّر» ولم تنفد كل ألوانه. الخانة المحفوظة في inStockFlag
    // (للمحرّر) حتى لا يُثبَّت «نفد» حين تُحفظ وثيقة نفدت كمياتها فقط.
    inStock: d.inStock !== false && !allSoldOut(variants),
    inStockFlag: d.inStock !== false,
    hidden: d.hidden === true,
    order: Number(d.order || 0),
    figures,
    // اختيار صور العرض للواجهة: undefined = لم يُختر (تلقائي).
    stageImages: Array.isArray(d.stageImages) ? strings(d.stageImages) : undefined,
    stage: stageFor(figures, images, d.stageImages),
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
  const figureColors = (look.figures || []).map((f) => (f.color || '').trim());
  const variants = variantsFrom({
    variants: look.variants,
    colors: look.colors,
    sizes: look.sizes,
    figureColors,
  });
  return {
    name: look.name,
    category: look.category || '',
    price: toPrice(look.price),
    ...(toPrice(look.oldPrice) ? { oldPrice: toPrice(look.oldPrice) } : {}),
    ...(Array.isArray(look.stageImages) ? { stageImages: look.stageImages } : {}),
    description: look.description || '',
    variants,
    // الحقلان القديمان يبقيان مشتقّين من الخيارات: كل ما يقرؤهما (التطبيق،
    // نسخ قديمة من الصفحات) يرى القيم نفسها.
    sizes: unique(variants.flatMap((v) => v.sizes)),
    colors: unique([...variants.map((v) => v.name), ...figureColors]),
    inStock: look.inStock !== false,
    hidden: look.hidden === true,
    figures: (look.figures || []).map(({ url, w, h, color, anim, hide }) => ({
      url,
      w: w || 0,
      h: h || 0,
      ...(color?.trim() ? { color: color.trim() } : {}),
      ...(anim ? { anim: true } : {}),
      ...(hide ? { hide: true } : {}),
    })),
    images: look.images || [],
    pieces: (look.pieces || [])
      .filter((p) => p.name?.trim())
      .map((p) => ({ name: p.name.trim(), price: toPrice(p.price), image: p.image || '' })),
    order: look.order || 0,
  };
}

/** أسعار التوصيل المحفوظة (انظر delivery.js): {'16': {home, desk}} أو {}. */
export function useDeliveryFees() {
  const [fees, setFees] = useState({});
  useEffect(() => {
    if (!STORE_ID) return undefined;
    return onSnapshot(
      deliveryRef(),
      (snap) => setFees(snap.data()?.fees || {}),
      (err) => console.error('delivery snapshot error', err),
    );
  }, []);
  return fees;
}

export const sortLooks = (list) =>
  [...list].sort((a, b) => a.order - b.order || a.name.localeCompare(b.name, 'ar'));

/** كل التصاميم كما هي في القاعدة (للوحة التحكم). */
export function useAllLooks() {
  const [docs, setDocs] = useState(null);
  // null = لم يصل ردّ المخزون بعد. عند الخطأ نكمل بلا مخزون حيّ.
  const [stock, setStock] = useState(null);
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
        setDocs(snap.docs.map((d) => ({ id: d.id, data: d.data() })));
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

  useEffect(() => {
    if (!STORE_ID) return undefined;
    return onSnapshot(
      stockRef(),
      (snap) => setStock(new Map(snap.docs.map((d) => [d.id, d.data().remaining]))),
      (err) => {
        console.error('stock snapshot error', err);
        setStock(new Map());
      },
    );
  }, []);

  const looks = useMemo(
    () => sortLooks((docs || []).map((d) => normalizeLook(d.id, d.data, stock))),
    [docs, stock],
  );

  // موديلات كُتبت لها كميات قبل نظام المخزون ولا وثيقة مخزون لها: تُنشأ من لوحة الإدارة.
  const unsynced = useMemo(() => {
    if (!docs || !stock) return [];
    return docs.flatMap((d) =>
      stockEntries(d.id, variantsFrom({ variants: d.data.variants })).filter((e) => !stock.has(e.id)),
    );
  }, [docs, stock]);

  return { looks, loading: loading || (Boolean(docs) && stock === null), error, unsynced };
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
