import { Link } from 'react-router-dom';
import { Minus, Plus, Trash2 } from 'lucide-react';
import Ornament from '../components/Ornament';
import { formatPrice, optimizedImage } from '../lib/catalog';
import { useCart } from '../lib/cart';

export default function Cart() {
  const { items, subtotal, setQty, removeItem } = useCart();

  if (items.length === 0) {
    return (
      <main className="mx-auto max-w-3xl px-4 py-24 text-center">
        <h1 className="font-display text-3xl text-ink">سلّتكِ فارغة</h1>
        <Ornament className="my-5" />
        <p className="text-sm text-muted">لم تُضيفي أي منتج بعد.</p>
        <Link
          to="/shop"
          className="mt-7 inline-flex min-h-12 items-center rounded-sm bg-gold px-8 text-sm font-semibold text-white transition hover:bg-gold-light"
        >
          تصفّحي المتجر
        </Link>
      </main>
    );
  }

  return (
    <main className="mx-auto max-w-4xl px-4 py-10">
      <h1 className="text-center font-display text-4xl text-ink">السلّة</h1>
      <Ornament className="my-6" />

      <ul className="divide-y divide-ink/10 border-y border-ink/10">
        {items.map((item) => (
          <li key={item.key} className="flex gap-4 py-4">
            <div className="h-24 w-20 shrink-0 overflow-hidden rounded bg-ivory">
              {item.image ? (
                <img
                  src={optimizedImage(item.image, 200)}
                  alt={item.name}
                  loading="lazy"
                  className="h-full w-full object-contain"
                />
              ) : (
                <div className="h-full w-full bg-mauve/10" />
              )}
            </div>

            <div className="flex flex-1 flex-col">
              <h2 className="text-sm text-ink">{item.name}</h2>
              <p className="mt-0.5 text-xs text-muted">
                {[item.size && `مقاس ${item.size}`, item.color].filter(Boolean).join(' • ') || '—'}
              </p>
              <p className="mt-1 font-display text-base text-gold">{formatPrice(item.price)}</p>

              <div className="mt-auto flex items-center gap-2 pt-2">
                <button
                  type="button"
                  onClick={() => setQty(item.key, item.qty - 1)}
                  aria-label="إنقاص الكمية"
                  className="grid h-11 w-11 place-items-center rounded-sm border border-ink/15 text-ink transition hover:border-gold"
                >
                  <Minus size={15} />
                </button>
                <span className="w-8 text-center text-sm tabular-nums">{item.qty}</span>
                <button
                  type="button"
                  onClick={() => setQty(item.key, item.qty + 1)}
                  aria-label="زيادة الكمية"
                  className="grid h-11 w-11 place-items-center rounded-sm border border-ink/15 text-ink transition hover:border-gold"
                >
                  <Plus size={15} />
                </button>
                <button
                  type="button"
                  onClick={() => removeItem(item.key)}
                  aria-label={`حذف ${item.name}`}
                  className="ms-auto grid h-11 w-11 place-items-center text-red-600 transition hover:text-red-700"
                >
                  <Trash2 size={16} />
                </button>
              </div>
            </div>

            <div className="hidden w-24 text-end sm:block">
              <p className="font-display text-lg text-ink">{formatPrice(item.price * item.qty)}</p>
            </div>
          </li>
        ))}
      </ul>

      <div className="mt-6 flex items-center justify-between">
        <span className="font-display text-xl text-ink">المجموع</span>
        <span className="font-display text-2xl text-gold">{formatPrice(subtotal)}</span>
      </div>

      <p className="mt-2 text-xs text-muted">
        سعر التوصيل يُحدَّد عند الاتصال بكِ حسب الولاية.
      </p>

      <div className="mt-8 flex flex-col gap-3 sm:flex-row-reverse">
        <Link
          to="/checkout"
          className="inline-flex min-h-12 flex-1 items-center justify-center rounded-sm bg-gold px-8 text-sm font-semibold text-white transition hover:bg-gold-light"
        >
          تأكيد الطلب
        </Link>
        <Link
          to="/shop"
          className="inline-flex min-h-12 flex-1 items-center justify-center rounded-sm border border-ink/20 px-8 text-sm text-ink transition hover:border-gold hover:text-gold"
        >
          متابعة التسوّق
        </Link>
      </div>
    </main>
  );
}
