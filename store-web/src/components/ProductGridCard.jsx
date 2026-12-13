import { Link } from 'react-router-dom';
import { Heart } from 'lucide-react';
import { isAnimatedImage, optimizedImage } from '../lib/catalog';
import Price from './Price';
import { useDoubleTap, useQuickOrder } from './QuickOrder';
import { useCart } from '../lib/cart';

export default function ProductGridCard({ product }) {
  const { toggleFavorite, isFavorite } = useCart();
  const cover = product.images?.[0];
  const favorite = isFavorite(product.id);
  // ضغطة: صفحة المنتج. ضغطتان: الطلب السريع.
  const href = `/product/${product.id}`;
  const quickOrder = useQuickOrder();
  const tap = useDoubleTap()(product.id, href, () => quickOrder({ look: product }));

  return (
    <article className="group relative">
      <Link to={href} onClick={tap} className="block">
        {/* أبعاد محجوزة (aspect-ratio) لتفادي قفز التخطيط عند تحميل الصور */}
        <div className="relative aspect-[3/4] overflow-hidden rounded-lg bg-ivory">
          {cover ? (
            <img
              src={optimizedImage(cover, 600)}
              alt={product.name}
              loading="lazy"
              decoding="async"
              className={`h-full w-full object-contain transition-transform duration-600 ease-out group-hover:scale-105 ${
                isAnimatedImage(product, cover) ? 'mix-blend-multiply' : ''
              }`}
            />
          ) : (
            <div className="flex h-full w-full items-center justify-center bg-gradient-to-br from-ivory to-mauve/15">
              <span className="font-display text-sm text-muted">لا توجد صورة</span>
            </div>
          )}

          {!product.inStock && (
            <div className="absolute inset-0 grid place-items-center bg-black/45">
              <span className="rounded border border-white/40 px-3 py-1 text-xs text-white">
                نفد المخزون
              </span>
            </div>
          )}
        </div>
      </Link>

      <button
        type="button"
        onClick={() => toggleFavorite(product.id)}
        aria-label={favorite ? 'إزالة من المفضّلة' : 'إضافة إلى المفضّلة'}
        aria-pressed={favorite}
        className="absolute end-2 top-2 grid h-11 w-11 place-items-center rounded-full bg-white/85 backdrop-blur transition hover:bg-white"
      >
        <Heart
          size={17}
          className={favorite ? 'fill-gold text-gold' : 'text-ink'}
        />
      </button>

      <div className="pt-3">
        <p className="text-[11px] tracking-wide text-muted">{product.category}</p>
        <h3 className="mt-0.5 line-clamp-1 font-body text-sm text-ink">
          <Link to={href} onClick={tap}>
            {product.name}
          </Link>
        </h3>
        <p className="mt-1 font-display text-lg text-gold">
          <Price price={product.price} oldPrice={product.oldPrice} />
        </p>
      </div>
    </article>
  );
}
