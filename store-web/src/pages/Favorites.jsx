import { Link } from 'react-router-dom';
import Ornament from '../components/Ornament';
import ProductGridCard from '../components/ProductGridCard';
import { useCatalog } from '../lib/catalog';
import { useCart } from '../lib/cart';

export default function Favorites() {
  const { products, loading } = useCatalog();
  const { favorites } = useCart();

  const items = products.filter((p) => favorites.includes(p.id));

  return (
    <main className="mx-auto max-w-6xl px-4 py-10">
      <h1 className="text-center font-display text-4xl text-ink">المفضّلة</h1>
      <Ornament className="my-6" />

      {loading && <p className="text-center text-sm text-muted">جارٍ التحميل...</p>}

      {!loading && items.length === 0 && (
        <div className="py-20 text-center">
          <p className="font-display text-2xl text-ink">لا توجد منتجات مفضّلة</p>
          <p className="mt-2 text-sm text-muted">اضغطي على القلب في أي منتج لحفظه هنا.</p>
          <Link
            to="/shop"
            className="mt-7 inline-flex min-h-12 items-center rounded-sm bg-gold px-8 text-sm font-semibold text-white transition hover:bg-gold-light"
          >
            تصفّحي المتجر
          </Link>
        </div>
      )}

      {items.length > 0 && (
        <div className="grid grid-cols-2 gap-5 md:grid-cols-3 lg:grid-cols-4">
          {items.map((p) => (
            <ProductGridCard key={p.id} product={p} />
          ))}
        </div>
      )}
    </main>
  );
}
