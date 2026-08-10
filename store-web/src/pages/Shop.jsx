import { useMemo, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { Search, SlidersHorizontal, X } from 'lucide-react';
import ProductGridCard from '../components/ProductGridCard';
import Ornament from '../components/Ornament';
import { filterProducts, useCatalog, useCategories } from '../lib/catalog';

function Chip({ active, children, onClick }) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-pressed={active}
      className={`inline-flex min-h-11 items-center rounded-sm border px-4 text-sm transition ${
        active
          ? 'border-gold bg-gold/10 text-gold'
          : 'border-ink/15 text-ink hover:border-mauve hover:text-mauve'
      }`}
    >
      {children}
    </button>
  );
}

export default function Shop() {
  const { products, loading, error } = useCatalog();
  const categories = useCategories(products);
  const [params, setParams] = useSearchParams();

  const [query, setQuery] = useState('');
  const [size, setSize] = useState('');
  const [color, setColor] = useState('');
  const [showFilters, setShowFilters] = useState(false);

  const category = params.get('category') || '';

  const setCategory = (value) => {
    const next = new URLSearchParams(params);
    if (value) next.set('category', value);
    else next.delete('category');
    setParams(next, { replace: true });
  };

  const { sizes, colors } = useMemo(() => {
    const s = new Set();
    const c = new Set();
    products.forEach((p) => {
      p.sizes.forEach((x) => s.add(x));
      p.colors.forEach((x) => c.add(x));
    });
    return { sizes: [...s], colors: [...c] };
  }, [products]);

  const visible = useMemo(
    () => filterProducts(products, { query, category, size, color }),
    [products, query, category, size, color],
  );

  const hasFilters = Boolean(category || size || color || query);

  return (
    <main className="mx-auto max-w-6xl px-4 py-10">
      <header className="text-center">
        <h1 className="font-display text-4xl text-ink md:text-5xl">المتجر</h1>
        <Ornament className="my-5" />
      </header>

      <div className="mb-6 flex flex-wrap items-center gap-3">
        <div className="relative min-w-[220px] flex-1">
          <Search
            size={17}
            className="pointer-events-none absolute end-3 top-1/2 -translate-y-1/2 text-muted"
          />
          <input
            type="search"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="ابحثي عن حجاب أو روب..."
            aria-label="البحث في المنتجات"
            className="h-12 w-full rounded-sm border border-ink/15 bg-white pe-4 ps-10 text-sm text-ink outline-none transition focus:border-gold"
          />
        </div>
        <button
          type="button"
          onClick={() => setShowFilters((s) => !s)}
          aria-expanded={showFilters}
          className="inline-flex h-12 min-w-11 items-center gap-2 rounded-sm border border-ink/15 px-4 text-sm text-ink transition hover:border-gold hover:text-gold"
        >
          <SlidersHorizontal size={16} />
          تصفية
        </button>
        {hasFilters && (
          <button
            type="button"
            onClick={() => {
              setQuery('');
              setSize('');
              setColor('');
              setCategory('');
            }}
            className="inline-flex h-12 items-center gap-1 text-sm text-muted transition hover:text-gold"
          >
            <X size={14} />
            مسح
          </button>
        )}
      </div>

      {showFilters && (
        <div className="mb-8 space-y-4 rounded-sm border border-ink/10 bg-white/70 p-4">
          <div>
            <p className="mb-2 text-xs text-muted">الفئة</p>
            <div className="flex flex-wrap gap-2">
              <Chip active={!category} onClick={() => setCategory('')}>
                الكل
              </Chip>
              {categories.map((c) => (
                <Chip
                  key={c.name}
                  active={category === c.name}
                  onClick={() => setCategory(category === c.name ? '' : c.name)}
                >
                  {c.name} <span className="ms-1 text-xs opacity-60">{c.count}</span>
                </Chip>
              ))}
            </div>
          </div>

          {sizes.length > 0 && (
            <div>
              <p className="mb-2 text-xs text-muted">المقاس</p>
              <div className="flex flex-wrap gap-2">
                {sizes.map((s) => (
                  <Chip key={s} active={size === s} onClick={() => setSize(size === s ? '' : s)}>
                    {s}
                  </Chip>
                ))}
              </div>
            </div>
          )}

          {colors.length > 0 && (
            <div>
              <p className="mb-2 text-xs text-muted">اللون</p>
              <div className="flex flex-wrap gap-2">
                {colors.map((c) => (
                  <Chip key={c} active={color === c} onClick={() => setColor(color === c ? '' : c)}>
                    {c}
                  </Chip>
                ))}
              </div>
            </div>
          )}
        </div>
      )}

      {loading && (
        <div className="grid grid-cols-2 gap-5 md:grid-cols-3 lg:grid-cols-4">
          {Array.from({ length: 8 }).map((_, i) => (
            <div key={i} className="animate-pulse">
              <div className="aspect-[3/4] rounded-lg bg-ink/5" />
              <div className="mt-3 h-3 w-2/3 rounded bg-ink/5" />
              <div className="mt-2 h-3 w-1/3 rounded bg-ink/5" />
            </div>
          ))}
        </div>
      )}

      {error && (
        <p className="rounded-sm border border-red-200 bg-red-50 p-4 text-sm text-red-700">
          تعذّر تحميل المنتجات: {error}
        </p>
      )}

      {!loading && !error && visible.length === 0 && (
        <div className="py-20 text-center">
          <p className="font-display text-2xl text-ink">لا توجد منتجات مطابقة</p>
          <p className="mt-2 text-sm text-muted">
            {products.length === 0
              ? 'لم تُضف منتجات إلى المتجر بعد.'
              : 'جرّبي تغيير كلمات البحث أو التصفية.'}
          </p>
        </div>
      )}

      {!loading && visible.length > 0 && (
        <>
          <p className="mb-4 text-xs text-muted">{visible.length} منتج</p>
          <div className="grid grid-cols-2 gap-5 md:grid-cols-3 lg:grid-cols-4">
            {visible.map((p) => (
              <ProductGridCard key={p.id} product={p} />
            ))}
          </div>
        </>
      )}
    </main>
  );
}
