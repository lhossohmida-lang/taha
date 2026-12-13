import { useEffect, useMemo, useRef, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { useDoubleTap, useQuickOrder } from '../components/QuickOrder';
import SiteHeader from '../components/SiteHeader';
import {
  absoluteUrl,
  autoplaySeconds,
  isAnimatedImage,
  optimizedImage,
  productPath,
  useCatalog,
  useCategories,
  useSettings,
} from '../lib/catalog';
import { useCart } from '../lib/cart';
import { buildLineup } from '../lib/lineup';
import { startRunway } from '../lib/runwayEngine';
import { turnImage } from '../lib/turn';
import { isSizeSoldOut, isSoldOut, sizesFor, variantOf } from '../lib/variants';
import Price from '../components/Price';
import './runway.css';

const HEART =
  'M12 20S3.5 15 3.5 9A4.6 4.6 0 0 1 12 6.6 4.6 4.6 0 0 1 20.5 9C20.5 15 12 20 12 20Z';

const only = (list) => (list.length === 1 ? list[0] : '');

function Stage({ lineup, settings, position }) {
  const { slots, cards, starts } = lineup;
  const autoplay = autoplaySeconds(settings.autoplay);
  const stage = useRef(null);
  const rail = useRef(null);
  const ring = useRef(null);
  const roll = useRef(null);
  const [front, setFront] = useState(0);
  // اللون المختار لكل مكان (رقم البديل)، ومكان العارضة التي تدور الآن.
  const [picked, setPicked] = useState({});
  const [turning, setTurning] = useState(-1);
  const controls = useRef(null);
  const { addItem, toggleFavorite, isFavorite } = useCart();
  const navigate = useNavigate();
  const quickOrder = useQuickOrder();
  const tapLink = useDoubleTap();

  const variantOf = (i) => slots[i].variants[picked[i] ?? 0] || slots[i].figure;
  /** صورة البطاقة ولونها الآن: القطعة كما هي، والموديل بلونه المختار. */
  const view = (card) => {
    if (card.isPiece) return { image: card.image, color: '' };
    const v = variantOf(card.slot);
    return { image: v.url, color: v.color };
  };

  /** طلب سريع لعارضة: المنتج كله باللون الظاهر عليها الآن. */
  const openSlot = (i) => quickOrder({ look: slots[i].look, color: variantOf(i).color });
  /** طلب سريع لبطاقة: قطعة من الإطلالة، أو الموديل بلونه الظاهر. */
  const openCard = (card) =>
    card.isPiece
      ? quickOrder({
          look: card.look,
          piece: { id: card.id, name: card.name, price: card.price, image: card.image },
        })
      : quickOrder({ look: card.look, color: view(card).color });
  /** ضغطة على عارضة: صفحة منتجها باللون الظاهر عليها. */
  const showSlot = (i) => navigate(productPath(slots[i].look, variantOf(i).color));
  // المحرك يبدأ مرة واحدة، فيقرأ آخر نسخة من الدالة (اللون المختار يتغيّر).
  const openRef = useRef(openSlot);
  openRef.current = openSlot;
  const showRef = useRef(showSlot);
  showRef.current = showSlot;

  useEffect(
    () =>
      startRunway({
        stage: stage.current,
        rail: rail.current,
        ring: ring.current,
        roll: roll.current,
        starts,
        position,
        onFront: setFront,
        onOpen: (i) => openRef.current(i),
        onTap: (i) => showRef.current(i),
        controls,
        autoplay,
      }),
    [starts, position, autoplay],
  );

  /** لون آخر لنفس المنتج: العارضة تدور حول نفسها ويتبدّل اللون. */
  const choose = async (i, k) => {
    if (turning >= 0 || (picked[i] ?? 0) === k) return;
    const figure = slots[i].variants[k];
    const url = optimizedImage(figure.url, 700);
    const model = stage.current.querySelector(`.m[data-i="${i}"]`);
    const img = model?.querySelector('img');
    setTurning(i);
    await turnImage(img, url, () => {
      if (img) {
        delete img.dataset.src;
        img.src = url;
      }
      if (model && figure.w && figure.h) {
        model.dataset.ratio = figure.w / figure.h;
        controls.current?.refresh();
      }
      setPicked((all) => ({ ...all, [i]: k }));
    });
    setTurning(-1);
  };

  const add = (card) => {
    const { look } = card;
    const { image, color: shown } = view(card);
    // لون البطاقة هو لون صورتها؛ وإلا فاللون الوحيد إن وُجد.
    const color = shown || only(look.colors);
    // مقاسات هذا اللون بالذات، لا كل مقاسات المنتج.
    const sizes = sizesFor(look, color);
    const chosen = variantOf(look, color);
    const out = Boolean(
      chosen && (isSoldOut(chosen) || (sizes.length === 1 && isSizeSoldOut(chosen, sizes[0]))),
    );
    // مقاس أو لون للاختيار، أو بلا سعر، أو نفد اللون: صفحة الموديل هي من تكمل الطلب.
    if (sizes.length > 1 || (look.colors.length > 1 && !color) || card.price <= 0 || !look.inStock || out) {
      navigate(productPath(look, shown));
      return;
    }
    addItem(
      { id: card.id, name: card.name, price: card.price, images: [absoluteUrl(image)] },
      { size: only(sizes), color },
    );
  };

  const at = slots[front] ? front : 0;
  const current = slots[at];
  const currentVariant = variantOf(at);

  return (
    <main>
      <section
        className="stage"
        ref={stage}
        aria-label="منصة العرض. اسحبي أو مرّري أو استعملي الأسهم لتغيير الإطلالة."
        tabIndex={0}
      >
        <div className="line">
          {slots.map((slot, i) => (
            <div
              className={['m', variantOf(i).anim && 'anim', variantOf(i).photo && 'photo'].filter(Boolean).join(' ')}
              data-i={i}
              data-ratio={slot.figure.w && slot.figure.h ? slot.figure.w / slot.figure.h : undefined}
              key={i}
            >
              <img data-src={optimizedImage(slot.figure.url, 700)} alt="" draggable={false} />
            </div>
          ))}
        </div>
        <div className="intro" dir="rtl">
          <h2>{settings.title}</h2>
          <p>{settings.subtitle}</p>
        </div>
        <div className="tag">
          {current.variants.length > 1 && (
            <div className="colors" dir="rtl" role="group" aria-label="ألوان هذا الموديل">
              {current.variants.map((v, k) => (
                <button
                  key={v.url}
                  type="button"
                  className="chip"
                  aria-pressed={k === (picked[at] ?? 0)}
                  aria-label={`اللون ${v.color}`}
                  title={v.color}
                  disabled={turning >= 0}
                  onClick={() => choose(at, k)}
                >
                  <img src={optimizedImage(v.url, 120)} alt="" draggable={false} />
                </button>
              ))}
              <span>{currentVariant.color}</span>
            </div>
          )}
          <div className="look" dir="rtl" aria-live="polite">
            <span>إطلالة</span>
            <span className="win">
              <span className="roll" ref={roll}>
                {[...slots, slots[0]].map((slot, i) => (
                  <b key={i}>{slot.number}</b>
                ))}
              </span>
            </span>
          </div>
          <Link className="shop" dir="rtl" to={productPath(current.look, currentVariant.color)}>
            تسوّقي هذه الإطلالة
          </Link>
          <p className="hint" dir="rtl">
            اضغطي على الموديل لفتحه، ومرتين للطلب السريع
          </p>
        </div>
        <div className="ring" ref={ring} />
      </section>

      <aside className="rail" ref={rail} aria-label="قطع هذه الإطلالة">
        {cards.map((card, i) => {
          const shown = view(card);
          return (
          <article className={`card${i % 2 ? ' alt' : ''}`} key={i}>
            <button
              type="button"
              className="fav"
              aria-pressed={isFavorite(card.look.id)}
              aria-label={`حفظ ${card.name}`}
              onClick={() => toggleFavorite(card.look.id)}
            >
              <svg viewBox="0 0 24 24">
                <path d={HEART} />
              </svg>
            </button>
            <Link
              className="shot"
              to={productPath(card.look, shown.color)}
              onClick={tapLink(i, productPath(card.look, shown.color), () => openCard(card))}
              tabIndex={-1}
              draggable={false}
            >
              {/* لون جديد: الصورة تُركَّب من جديد فتدخل دائرةً */}
              <img
                key={shown.image}
                className={
                  [
                    !card.isPiece && picked[card.slot] !== undefined && 'turned',
                    isAnimatedImage(card.look, shown.image) && 'anim',
                  ]
                    .filter(Boolean)
                    .join(' ') || undefined
                }
                src={optimizedImage(shown.image, 500)}
                alt={card.name}
                draggable={false}
              />
            </Link>
            <div className="meta" dir="rtl">
              <h3>{shown.color && card.look.colors.length > 1 ? `${card.name} — ${shown.color}` : card.name}</h3>
              <span>
                <Price price={card.price} oldPrice={card.isPiece ? 0 : card.look.oldPrice} />
              </span>
              <button
                type="button"
                className="add"
                aria-label={`إضافة ${card.name} إلى السلة`}
                onClick={() => add(card)}
              />
            </div>
          </article>
          );
        })}
      </aside>
    </main>
  );
}

export default function Runway() {
  const { products, loading, error } = useCatalog();
  const settings = useSettings();
  const categories = useCategories(products);
  const [category, setCategory] = useState('');
  const [ready, setReady] = useState(false);
  const position = useRef(0);

  const lineup = useMemo(
    () => buildLineup(category ? products.filter((p) => p.category === category) : products),
    [products, category],
  );

  useEffect(() => {
    document.documentElement.classList.add('mv-lock');
    return () => document.documentElement.classList.remove('mv-lock');
  }, []);

  // اتصال ضعيف: لا نُبقي الغطاء إلى ما لا نهاية.
  useEffect(() => {
    const timer = setTimeout(() => setReady(true), 8000);
    return () => clearTimeout(timer);
  }, []);

  // الغطاء يزول بعد وصول القوامات الأولى والخطوط.
  useEffect(() => {
    if (loading) return undefined;
    let live = true;
    const done = () => live && setReady(true);
    const first = lineup.slots.slice(0, 5).map((slot) => {
      const img = new Image();
      img.src = optimizedImage(slot.figure.url, 700);
      return img.decode().catch(() => {});
    });
    Promise.all(first)
      .then(() => document.fonts.ready)
      .then(done);
    return () => {
      live = false;
    };
  }, [loading, lineup]);

  const pick = (name) => {
    position.current = 0;
    setCategory(name);
  };

  return (
    <div className="mv mv-page">
      <SiteHeader categories={categories} category={category} onCategory={pick} />
      {lineup.slots.length > 0 ? (
        <Stage key={category} lineup={lineup} settings={settings} position={position} />
      ) : (
        <div className="empty" dir="rtl">
          {loading ? (
            <p>جارٍ التحميل… تحقّقي من اتصال الإنترنت.</p>
          ) : (
            <>
              <p>{error ? 'تعذّر تحميل الموديلات. تحقّقي من الاتصال.' : 'لا توجد موديلات معروضة حالياً.'}</p>
              {category && (
                <button type="button" onClick={() => pick('')}>
                  عرض كل الموديلات
                </button>
              )}
            </>
          )}
        </div>
      )}
      <div className={`wait${ready ? ' gone' : ''}`} />
    </div>
  );
}
