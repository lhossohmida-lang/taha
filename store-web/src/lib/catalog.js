/**
 * قراءة الكتالوج العام حيّاً.
 *
 * المصدر: publicCatalog/{storeId}/products — مرآة يكتبها تطبيق المحل عند كل
 * حفظ منتج. أي إضافة في المخزون تظهر هنا فوراً بلا إعادة تحميل.
 */
import { collection, onSnapshot } from 'firebase/firestore';
import { useEffect, useMemo, useState } from 'react';
import { db, STORE_ID } from '../firebase';

/** تحويل رابط Cloudinary إلى نسخة مُحسَّنة (حجم + صيغة تلقائية). */
export function optimizedImage(url, width = 600) {
  if (!url || typeof url !== 'string') return '';
  if (!url.includes('res.cloudinary.com') || !url.includes('/upload/')) return url;
  return url.replace('/upload/', `/upload/w_${width},q_auto,f_auto/`);
}

function normalize(docSnap) {
  const d = docSnap.data() || {};
  return {
    id: docSnap.id,
    name: d.name || '',
    description: d.description || '',
    price: Number(d.sellPrice || 0),
    category: d.category || 'أخرى',
    images: Array.isArray(d.images) ? d.images.filter(Boolean) : [],
    sizes: Array.isArray(d.sizes) ? d.sizes.filter(Boolean) : [],
    colors: Array.isArray(d.colors) ? d.colors.filter(Boolean) : [],
    inStock: d.inStock !== false,
    updatedAt: d.updatedAt?.toMillis?.() ?? 0,
  };
}

/** يشترك في الكتالوج ويُرجع {products, loading, error}. */
export function useCatalog() {
  const [products, setProducts] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState(null);

  useEffect(() => {
    if (!STORE_ID) {
      setError('لم يُضبط VITE_STORE_ID');
      setLoading(false);
      return undefined;
    }

    const ref = collection(db, 'publicCatalog', STORE_ID, 'products');
    const unsubscribe = onSnapshot(
      ref,
      (snap) => {
        const list = snap.docs
          .map(normalize)
          .filter((p) => p.publishedToStore !== false)
          .sort((a, b) => b.updatedAt - a.updatedAt);
        setProducts(list);
        setLoading(false);
        setError(null);
      },
      (err) => {
        console.error('catalog snapshot error', err);
        setError(err.message);
        setLoading(false);
      },
    );

    return unsubscribe;
  }, []);

  return { products, loading, error };
}

/** الفئات الموجودة فعلياً في الكتالوج مع عدد منتجات كل واحدة. */
export function useCategories(products) {
  return useMemo(() => {
    const counts = new Map();
    products.forEach((p) => counts.set(p.category, (counts.get(p.category) || 0) + 1));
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
  return `${Number(value || 0).toLocaleString('fr-DZ')} د.ج`;
}
