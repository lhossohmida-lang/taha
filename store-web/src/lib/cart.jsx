/**
 * السلّة والمفضّلة — محفوظتان في localStorage.
 * لا حساب ولا تسجيل دخول للزبونة.
 */
import { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react';
import { absoluteUrl } from './catalog';

const CART_KEY = 'taha_cart_v2'; // v2: تصاميم الموقع لا منتجات المخزون
const FAV_KEY = 'taha_favorites_v1';

function read(key, fallback) {
  try {
    const raw = localStorage.getItem(key);
    return raw ? JSON.parse(raw) : fallback;
  } catch {
    return fallback;
  }
}

function write(key, value) {
  try {
    localStorage.setItem(key, JSON.stringify(value));
  } catch {
    /* التخزين ممتلئ أو محظور — نتجاهل بصمت */
  }
}

/** مفتاح السطر: نفس المنتج بمقاس/لون مختلف = سطر منفصل. */
const lineKey = (productId, size, color) => `${productId}__${size || ''}__${color || ''}`;

const CartContext = createContext(null);

export function CartProvider({ children }) {
  const [items, setItems] = useState(() => read(CART_KEY, []));
  const [favorites, setFavorites] = useState(() => read(FAV_KEY, []));

  useEffect(() => write(CART_KEY, items), [items]);
  useEffect(() => write(FAV_KEY, favorites), [favorites]);

  const addItem = useCallback((product, { size = '', color = '', qty = 1 } = {}) => {
    setItems((prev) => {
      const key = lineKey(product.id, size, color);
      const existing = prev.find((i) => i.key === key);
      if (existing) {
        return prev.map((i) => (i.key === key ? { ...i, qty: i.qty + qty } : i));
      }
      return [
        ...prev,
        {
          key,
          productId: product.id,
          name: product.name,
          price: product.price,
          image: absoluteUrl(product.images?.[0]),
          size,
          color,
          qty,
        },
      ];
    });
  }, []);

  const removeItem = useCallback((key) => {
    setItems((prev) => prev.filter((i) => i.key !== key));
  }, []);

  const setQty = useCallback((key, qty) => {
    setItems((prev) =>
      qty <= 0 ? prev.filter((i) => i.key !== key) : prev.map((i) => (i.key === key ? { ...i, qty } : i)),
    );
  }, []);

  const clear = useCallback(() => setItems([]), []);

  const toggleFavorite = useCallback((productId) => {
    setFavorites((prev) =>
      prev.includes(productId) ? prev.filter((id) => id !== productId) : [...prev, productId],
    );
  }, []);

  const value = useMemo(() => {
    const count = items.reduce((sum, i) => sum + i.qty, 0);
    const subtotal = items.reduce((sum, i) => sum + i.price * i.qty, 0);
    return {
      items,
      count,
      subtotal,
      favorites,
      addItem,
      removeItem,
      setQty,
      clear,
      toggleFavorite,
      isFavorite: (id) => favorites.includes(id),
    };
  }, [items, favorites, addItem, removeItem, setQty, clear, toggleFavorite]);

  return <CartContext.Provider value={value}>{children}</CartContext.Provider>;
}

export function useCart() {
  const ctx = useContext(CartContext);
  if (!ctx) throw new Error('useCart must be used inside <CartProvider>');
  return ctx;
}
