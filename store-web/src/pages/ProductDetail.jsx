import { useEffect, useMemo, useRef, useState } from 'react';
import { flushSync } from 'react-dom';
import { Link, useLocation, useNavigate, useParams, useSearchParams } from 'react-router-dom';
import { ChevronLeft, ChevronRight, Heart, ShoppingBag, ZoomIn } from 'lucide-react';
import OrderPanel from '../components/OrderPanel';
import Ornament from '../components/Ornament';
import Price from '../components/Price';
import { colorImage, formatPrice, isAnimatedImage, optimizedImage, useCatalog } from '../lib/catalog';
import { WHATSAPP } from '../firebase';
import { useCart } from '../lib/cart';
import { turnImage } from '../lib/turn';
import { isLow, isSizeSoldOut, isSoldOut, sizeAfterColor, sizeLeft, sizesFor, variantOf } from '../lib/variants';

/** «بقيت قطعة واحدة / قطعتان / 3 قطع». */
const leftText = (n) => (n === 1 ? 'بقيت قطعة واحدة' : n === 2 ? 'بقيت قطعتان' : `بقيت ${n} قطع`);

export default function ProductDetail() {
  const { id } = useParams();
  const [params] = useSearchParams();
  const wantedColor = params.get('color') || '';
  const navigate = useNavigate();
  const location = useLocation();
  const { products, loading } = useCatalog();
  const { addItem, toggleFavorite, isFavorite } = useCart();

  const product = useMemo(() => products.find((p) => p.id === id), [products, id]);

  const [active, setActive] = useState(0);
  const [size, setSize] = useState('');
  const [color, setColor] = useState('');
  const [zoom, setZoom] = useState(false);
  const [added, setAdded] = useState(false);
  // لحظة آخر إضافة إلى السلة (0 = لم تُضف بعد): تُظهر لوحة تأكيد الطلبية.
  const [addedAt, setAddedAt] = useState(0);
  const touchX = useRef(null);
  const mainImg = useRef(null);
  const turning = useRef(false);

  /** موضع صورة اللون بين صور المنتج (صور العرض ثم القوامات)، أو -1. */
  const imageOf = (c) => {
    const i = product ? product.figures.findIndex((f) => f.color && f.color === c) : -1;
    return i < 0 ? -1 : product.gallery.length + i;
  };

  // خيار وحيد لا يُطلب من الزبونة اختياره؛ واللون القادم من منصة العرض محدّد مسبقاً.
  useEffect(() => {
    if (!product) return;
    const first = product.colors.includes(wantedColor)
      ? wantedColor
      : product.colors.length === 1
        ? product.colors[0]
        : '';
    setSize(sizeAfterColor(product, first, ''));
    setColor(first);
    setActive(Math.max(0, imageOf(first)));
  }, [id, product, wantedColor]);

  // منتج آخر: لوحة التأكيد لا تظهر حتى يُضاف إلى السلة.
  useEffect(() => {
    setAddedAt(0);
    setAdded(false);
  }, [id]);

  /** رجوع إلى حيث كانت تتسوّق (العرض أو المتجر)، أو المتجر إن فُتحت الصفحة مباشرة. */
  const continueShopping = () => {
    if (location.key !== 'default') navigate(-1);
    else navigate('/shop');
  };

  /** لون آخر: العارضة تدور حول نفسها ويتبدّل اللون. */
  const turnTo = async (i) => {
    if (turning.current) return;
    turning.current = true;
    await turnImage(mainImg.current, optimizedImage(product.images[i], 900), () =>
      flushSync(() => setActive(i)),
    );
    turning.current = false;
  };

  const pickColor = (c) => {
    if (turning.current) return;
    setColor(c);
    // مقاسات اللون الجديد قد تختلف: المقاس يبقى إن وُجد فيه.
    setSize((s) => sizeAfterColor(product, c, s));
    const i = imageOf(c);
    if (i >= 0 && i !== active) turnTo(i);
  };

  // صورة لون معيّن تختار لونها أيضاً، وتدور إن كان اللون جديداً.
  const pickImage = (i) => {
    if (turning.current) return;
    const figure = product.figures[i - product.gallery.length];
    if (figure?.color && figure.color !== color) {
      setColor(figure.color);
      setSize((s) => sizeAfterColor(product, figure.color, s));
      turnTo(i);
    } else {
      setActive(i);
    }
  };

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
  // لكل لون مقاساته وكميته: المقاسات المعروضة هي مقاسات اللون المختار.
  const variant = variantOf(product, color);
  const sizeList = sizesFor(product, color);
  const needsSize = sizeList.length > 0;
  const needsColor = product.colors.length > 0;
  const colorSoldOut = Boolean(variant && isSoldOut(variant));
  const sizeSoldOut = Boolean(variant && size && isSizeSoldOut(variant, size));
  const priced = product.price > 0;
  const canAdd =
    priced && product.inStock && !colorSoldOut && !sizeSoldOut && (!needsSize || size) && (!needsColor || color);

  const move = (delta) => {
    pickImage((active + delta + images.length) % images.length);
  };

  const handleAdd = () => {
    // صورة السلة والطلبية هي صورة اللون المختار.
    const image = colorImage(product, color) || product.images[0];
    addItem({ ...product, images: [image] }, { size, color, qty: 1 });
    setAddedAt(Date.now());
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
        <section aria-label="صور المنتج" className="min-w-0">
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
                ref={mainImg}
                src={optimizedImage(images[active], 900)}
                alt={`${product.name} — صورة ${active + 1} من ${images.length}`}
                className={`h-full w-full object-contain ${isAnimatedImage(product, images[active]) ? 'mix-blend-multiply' : ''}`}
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
                  onClick={() => pickImage(i)}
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
                    className={`h-full w-full object-contain ${isAnimatedImage(product, img) ? 'mix-blend-multiply' : ''}`}
                  />
                </button>
              ))}
            </div>
          )}
        </section>

        {/* التفاصيل */}
        <section className="min-w-0">
          <p className="text-xs tracking-widest text-muted">{product.category}</p>
          <h1 className="mt-1 font-display text-3xl text-ink md:text-4xl">{product.name}</h1>
          <p className="mt-3 font-display text-2xl text-gold">
            <Price price={product.price} oldPrice={product.oldPrice} />
          </p>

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
                {sizeList.map((s) => {
                  const out = Boolean(variant && isSizeSoldOut(variant, s));
                  return (
                    <button
                      key={s}
                      type="button"
                      onClick={() => setSize(s)}
                      aria-pressed={size === s}
                      disabled={out}
                      className={`min-h-11 min-w-11 max-w-full rounded-sm border px-4 text-sm transition ${
                        out
                          ? 'cursor-not-allowed border-ink/10 text-muted line-through opacity-60'
                          : size === s
                            ? 'border-gold bg-gold/10 text-gold'
                            : 'border-ink/15 text-ink hover:border-mauve'
                      }`}
                    >
                      {s}
                      {out && <span className="ms-1 text-[11px]">(نفد)</span>}
                    </button>
                  );
                })}
              </div>
            </fieldset>
          )}

          {needsColor && (
            <fieldset className="mt-5">
              <legend className="mb-2 text-xs text-muted">اللون</legend>
              <div className="flex flex-wrap gap-2">
                {product.colors.map((c) => {
                  const swatch = colorImage(product, c);
                  const out = Boolean(variantOf(product, c) && isSoldOut(variantOf(product, c)));
                  return (
                    <button
                      key={c}
                      type="button"
                      onClick={() => pickColor(c)}
                      aria-pressed={color === c}
                      disabled={out}
                      className={`inline-flex min-h-11 max-w-full items-center gap-2 rounded-sm border text-start text-sm transition ${
                        swatch ? 'py-1 pe-4 ps-1' : 'px-4'
                      } ${
                        out
                          ? 'cursor-not-allowed border-ink/10 text-muted line-through opacity-60'
                          : color === c
                            ? 'border-gold bg-gold/10 text-gold'
                            : 'border-ink/15 text-ink hover:border-mauve'
                      }`}
                    >
                      {swatch && (
                        <img src={optimizedImage(swatch, 80)} alt="" className={`h-12 w-9 object-contain ${isAnimatedImage(product, swatch) ? 'mix-blend-multiply' : ''}`} />
                      )}
                      {c}
                      {out && <span className="text-xs no-underline">(نفد)</span>}
                    </button>
                  );
                })}
              </div>
            </fieldset>
          )}

          {/* تنبيه القلّة: للمقاس المختار، أو للون كله إن كان يُعدّ باللون. */}
          {variant && size && isLow(variant, size) ? (
            <p className="mt-2 text-xs text-mauve-dark">{leftText(sizeLeft(variant, size))} من هذا المقاس</p>
          ) : (
            variant && !size && isLow(variant) && (
              <p className="mt-2 text-xs text-mauve-dark">{leftText(variant.qty)} من هذا اللون</p>
            )
          )}

          {colorSoldOut && priced && product.inStock && (
            <p className="mt-4 text-xs text-red-600">هذا اللون نفد، اختاري لوناً آخر.</p>
          )}
          {!canAdd && !colorSoldOut && priced && product.inStock && (
            <p className="mt-4 text-xs text-mauve-dark">
              اختاري {needsSize && !size ? 'المقاس' : ''}
              {needsSize && !size && needsColor && !color ? ' و' : ''}
              {needsColor && !color ? 'اللون' : ''} أولاً.
            </p>
          )}

          <div className="mt-6 flex flex-wrap gap-3">
            {priced ? (
              <button
                type="button"
                disabled={!canAdd}
                onClick={handleAdd}
                className="inline-flex min-h-12 flex-1 items-center justify-center gap-2 rounded-sm bg-gold px-6 text-sm font-semibold text-white transition hover:bg-gold-light disabled:cursor-not-allowed disabled:bg-ink/15 disabled:text-muted"
              >
                <ShoppingBag size={17} />
                {added ? 'أُضيفت إلى السلة ✓' : 'أضيفي للسلة'}
              </button>
            ) : (
              <a
                href={`https://wa.me/${WHATSAPP}?text=${encodeURIComponent(`السلام عليكم، ما سعر «${product.name}»؟`)}`}
                target="_blank"
                rel="noreferrer noopener"
                className="inline-flex min-h-12 flex-1 items-center justify-center rounded-sm bg-gold px-6 text-sm font-semibold text-white"
              >
                اسألي عن السعر عبر واتساب
              </a>
            )}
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

          {product.pieces.length > 0 && (
            <ul className="mt-6 divide-y divide-ink/10 border-y border-ink/10">
              {product.pieces.map((piece, i) => (
                <li key={i} className="flex items-center gap-3 py-2">
                  {piece.image && (
                    <img src={optimizedImage(piece.image, 120)} alt="" className="h-14 w-12 object-contain" />
                  )}
                  <span className="flex-1 text-sm text-ink">
                    {piece.name}
                    <span className="block text-xs text-muted">{formatPrice(piece.price)}</span>
                  </span>
                  {piece.price > 0 && product.inStock && (
                    <button
                      type="button"
                      className="min-h-11 rounded-sm border border-ink/20 px-4 text-sm"
                      onClick={() => {
                        addItem(
                          {
                            id: `${product.id}~p${i}`,
                            name: piece.name,
                            price: Number(piece.price),
                            images: [piece.image || product.images[0]],
                          },
                          { size, color },
                        );
                        setAddedAt(Date.now());
                      }}
                    >
                      أضيفي
                    </button>
                  )}
                </li>
              ))}
            </ul>
          )}

          {addedAt > 0 && <OrderPanel addedAt={addedAt} onContinue={continueShopping} />}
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
