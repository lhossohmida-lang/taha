import { useEffect, useMemo, useRef, useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { ChevronLeft, ChevronRight, Heart, ShoppingBag, ZoomIn } from 'lucide-react';
import Ornament from '../components/Ornament';
import { formatPrice, optimizedImage, useCatalog } from '../lib/catalog';
import { useCart } from '../lib/cart';

export default function ProductDetail() {
  const { id } = useParams();
  const navigate = useNavigate();
  const { products, loading } = useCatalog();
  const { addItem, toggleFavorite, isFavorite } = useCart();

  const product = useMemo(() => products.find((p) => p.id === id), [products, id]);

  const [active, setActive] = useState(0);
  const [size, setSize] = useState('');
  const [color, setColor] = useState('');
  const [zoom, setZoom] = useState(false);
  const [added, setAdded] = useState(false);
  const touchX = useRef(null);

  useEffect(() => {
    setActive(0);
    setSize('');
    setColor('');
  }, [id]);

  useEffect(() => {
    if (product) document.title = `${product.name} | محل طه للألبسة النسائية الشرعية`;
    return () => {
      document.title = 'محل طه للألبسة النسائية الشرعية';
    };
  }, [product]);

  if (loading) {
    return (
      <main className="mx-auto max-w-5xl px-4 py-16">
        <div className="grid gap-8 md:grid-cols-2">
          <div className="aspect-[3/4] animate-pulse rounded-lg bg-ink/5" />
          <div className="space-y-4">
            <div className="h-6 w-2/3 animate-pulse rounded bg-ink/5" />
            <div className="h-4 w-1/3 animate-pulse rounded bg-ink/5" />
          </div>
        </div>
      </main>
    );
  }

  if (!product) {
    return (
      <main className="mx-auto max-w-3xl px-4 py-24 text-center">
        <h1 className="font-display text-3xl text-ink">لم نجد هذا المنتج</h1>
        <p className="mt-3 text-sm text-muted">ربما حُذف أو لم يعد معروضاً.</p>
        <Link
          to="/shop"
          className="mt-6 inline-flex min-h-11 items-center rounded-sm border border-gold px-6 text-sm text-gold"
        >
          العودة إلى المتجر
        </Link>
      </main>
    );
  }

  const images = product.images.length ? product.images : [''];
  const needsSize = product.sizes.length > 0;
  const needsColor = product.colors.length > 0;
  const canAdd = product.inStock && (!needsSize || size) && (!needsColor || color);

  const move = (delta) => {
    setActive((i) => (i + delta + images.length) % images.length);
  };

  const handleAdd = () => {
    addItem(product, { size, color, qty: 1 });
    setAdded(true);
    setTimeout(() => setAdded(false), 1800);
  };

  return (
    <main className="mx-auto max-w-5xl px-4 py-10">
      <nav className="mb-6 text-xs text-muted" aria-label="مسار التصفّح">
        <Link to="/shop" className="transition hover:text-gold">
          المتجر
        </Link>
        <span className="mx-2">/</span>
        <span>{product.category}</span>
      </nav>

      <div className="grid gap-10 md:grid-cols-2">
        {/* المعرض */}
        <section aria-label="صور المنتج">
          <div
            className="relative aspect-[3/4] overflow-hidden rounded-lg bg-ivory"
            onTouchStart={(e) => {
              touchX.current = e.touches[0].clientX;
            }}
            onTouchEnd={(e) => {
              if (touchX.current == null) return;
              const delta = touchX.current - e.changedTouches[0].clientX;
              // RTL: السحب لليسار يتقدّم
              if (Math.abs(delta) > 40) move(delta > 0 ? 1 : -1);
              touchX.current = null;
            }}
          >
            {images[active] ? (
              <img
                src={optimizedImage(images[active], 900)}
                alt={`${product.name} — صورة ${active + 1} من ${images.length}`}
                className="h-full w-full object-cover"
              />
            ) : (
              <div className="grid h-full w-full place-items-center bg-gradient-to-br from-ivory to-mauve/15">
                <span className="text-sm text-muted">لا توجد صورة</span>
              </div>
            )}

            {images.length > 1 && (
              <>
                <button
                  type="button"
                  onClick={() => move(-1)}
                  aria-label="الصورة السابقة"
                  className="absolute end-2 top-1/2 grid h-11 w-11 -translate-y-1/2 place-items-center rounded-full bg-white/85 text-ink transition hover:bg-white"
                >
                  <ChevronRight size={18} />
                </button>
                <button
                  type="button"
                  onClick={() => move(1)}
                  aria-label="الصورة التالية"
                  className="absolute start-2 top-1/2 grid h-11 w-11 -translate-y-1/2 place-items-center rounded-full bg-white/85 text-ink transition hover:bg-white"
                >
                  <ChevronLeft size={18} />
                </button>
              </>
            )}

            {images[active] && (
              <button
                type="button"
                onClick={() => setZoom(true)}
                aria-label="تكبير الصورة"
                className="absolute bottom-2 start-2 grid h-11 w-11 place-items-center rounded-full bg-white/85 text-ink transition hover:bg-white"
              >
                <ZoomIn size={17} />
              </button>
            )}
          </div>

          {images.length > 1 && (
            <div className="mt-3 flex gap-2 overflow-x-auto pb-1">
              {images.map((img, i) => (
                <button
                  key={i}
                  type="button"
                  onClick={() => setActive(i)}
                  aria-label={`عرض الصورة ${i + 1}`}
                  aria-current={i === active}
                  className={`h-20 w-16 shrink-0 overflow-hidden rounded border-2 transition ${
                    i === active ? 'border-gold' : 'border-transparent opacity-70 hover:opacity-100'
                  }`}
                >
                  <img
                    src={optimizedImage(img, 160)}
                    alt=""
                    loading="lazy"
                    className="h-full w-full object-cover"
                  />
                </button>
              ))}
            </div>
          )}
        </section>

        {/* التفاصيل */}
        <section>
          <p className="text-xs tracking-widest text-muted">{product.category}</p>
          <h1 className="mt-1 font-display text-3xl text-ink md:text-4xl">{product.name}</h1>
          <p className="mt-3 font-display text-2xl text-gold">{formatPrice(product.price)}</p>

          <p className="mt-2 text-xs">
            {product.inStock ? (
              <span className="text-green-700">متوفّر</span>
            ) : (
              <span className="text-red-600">نفد المخزون</span>
            )}
          </p>

          <Ornament className="my-6 !justify-start" />

          {product.description && (
            <p className="whitespace-pre-line text-sm leading-relaxed text-muted">
              {product.description}
            </p>
          )}

          {needsSize && (
            <fieldset className="mt-6">
              <legend className="mb-2 text-xs text-muted">المقاس</legend>
              <div className="flex flex-wrap gap-2">
                {product.sizes.map((s) => (
                  <button
                    key={s}
                    type="button"
                    onClick={() => setSize(s)}
                    aria-pressed={size === s}
                    className={`min-h-11 min-w-11 rounded-sm border px-4 text-sm transition ${
                      size === s
                        ? 'border-gold bg-gold/10 text-gold'
                        : 'border-ink/15 text-ink hover:border-mauve'
                    }`}
                  >
                    {s}
                  </button>
                ))}
              </div>
            </fieldset>
          )}

          {needsColor && (
            <fieldset className="mt-5">
              <legend className="mb-2 text-xs text-muted">اللون</legend>
              <div className="flex flex-wrap gap-2">
                {product.colors.map((c) => (
                  <button
                    key={c}
                    type="button"
                    onClick={() => setColor(c)}
                    aria-pressed={color === c}
                    className={`min-h-11 rounded-sm border px-4 text-sm transition ${
                      color === c
                        ? 'border-gold bg-gold/10 text-gold'
                        : 'border-ink/15 text-ink hover:border-mauve'
                    }`}
                  >
                    {c}
                  </button>
                ))}
              </div>
            </fieldset>
          )}

          {!canAdd && product.inStock && (
            <p className="mt-4 text-xs text-mauve-dark">
              اختاري {needsSize && !size ? 'المقاس' : ''}
              {needsSize && !size && needsColor && !color ? ' و' : ''}
              {needsColor && !color ? 'اللون' : ''} أولاً.
            </p>
          )}

          <div className="mt-6 flex flex-wrap gap-3">
            <button
              type="button"
              disabled={!canAdd}
              onClick={handleAdd}
              className="inline-flex min-h-12 flex-1 items-center justify-center gap-2 rounded-sm bg-gold px-6 text-sm font-semibold text-ink transition hover:bg-gold-light disabled:cursor-not-allowed disabled:bg-ink/15 disabled:text-muted"
            >
              <ShoppingBag size={17} />
              {added ? 'أُضيفت إلى السلة ✓' : 'أضيفي للسلة'}
            </button>
            <button
              type="button"
              onClick={() => toggleFavorite(product.id)}
              aria-label={isFavorite(product.id) ? 'إزالة من المفضّلة' : 'إضافة إلى المفضّلة'}
              className="grid h-12 w-12 place-items-center rounded-sm border border-ink/15 transition hover:border-gold"
            >
              <Heart
                size={18}
                className={isFavorite(product.id) ? 'fill-gold text-gold' : 'text-ink'}
              />
            </button>
          </div>

          {added && (
            <button
              type="button"
              onClick={() => navigate('/cart')}
              className="mt-3 w-full text-sm text-mauve underline underline-offset-4 transition hover:text-gold"
            >
              الذهاب إلى السلة
            </button>
          )}
        </section>
      </div>

      {zoom && images[active] && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label="عرض الصورة مكبّرة"
          onClick={() => setZoom(false)}
          className="fixed inset-0 z-50 grid place-items-center bg-black/85 p-4"
        >
          <img
            src={optimizedImage(images[active], 1400)}
            alt={product.name}
            className="max-h-full max-w-full object-contain"
          />
          <button
            type="button"
            onClick={() => setZoom(false)}
            className="absolute end-4 top-4 min-h-11 rounded-sm border border-white/40 px-4 text-sm text-white"
          >
            إغلاق
          </button>
        </div>
      )}
    </main>
  );
}
