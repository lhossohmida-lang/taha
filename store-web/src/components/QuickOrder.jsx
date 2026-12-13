/**
 * الطلب السريع: ضغطتان على منتج تفتحان لوحة فيها ألوانه ومقاساته المتوفّرة
 * وسعره، وتحتها معلومات الزبونة. تكتبها في أول طلب فقط، ثم تُملأ تلقائياً.
 */
import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { flushSync } from 'react-dom';
import { useNavigate } from 'react-router-dom';
import { CheckCircle2, MessageCircle, Minus, Plus, X } from 'lucide-react';
import CustomerFields from './CustomerFields';
import { WHATSAPP } from '../firebase';
import { absoluteUrl, colorImage, formatPrice, isAnimatedImage, optimizedImage, useDeliveryFees } from '../lib/catalog';
import { chosenDelivery } from '../lib/delivery';
import DeliveryChoice, { DeliveryTotal } from './DeliveryChoice';
import Price from './Price';
import { useCart } from '../lib/cart';
import { EMPTY_CUSTOMER, loadCustomer, saveCustomer, validateCustomer } from '../lib/customer';
import { createOrder, whatsappLink, whatsappMessage } from '../lib/orders';
import { turnImage } from '../lib/turn';
import { isSizeSoldOut, isSoldOut, sizeAfterColor, sizeLeft, sizesFor, variantOf } from '../lib/variants';

const QuickOrderContext = createContext(() => {});

/** فتح اللوحة: open({ look, color?, piece? }) — piece = {id, name, price, image}. */
export const useQuickOrder = () => useContext(QuickOrderContext);

export function QuickOrderProvider({ children }) {
  const [request, setRequest] = useState(null);
  const open = useCallback((r) => setRequest({ ...r, at: Date.now() }), []);
  const close = useCallback(() => setRequest(null), []);
  return (
    <QuickOrderContext.Provider value={open}>
      {children}
      {request && <QuickOrderSheet key={request.at} request={request} onClose={close} />}
    </QuickOrderContext.Provider>
  );
}

/**
 * ضغطة على رابط منتج تفتح صفحته كالعادة، وضغطتان متتاليتان تفتحان الطلب
 * السريع بدلها. Ctrl/Cmd + ضغطة تبقى «فتح في لسان جديد».
 */
export function useDoubleTap() {
  const navigate = useNavigate();
  const last = useRef({ key: null, timer: 0 });
  useEffect(() => () => clearTimeout(last.current.timer), []);
  return useCallback(
    (key, href, onDouble) => (e) => {
      if (e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
      e.preventDefault();
      const t = last.current;
      const again = t.key === key && t.timer;
      clearTimeout(t.timer);
      t.timer = 0;
      if (again) {
        t.key = null;
        onDouble();
        return;
      }
      t.key = key;
      t.timer = setTimeout(() => {
        t.key = null;
        t.timer = 0;
        navigate(href);
      }, 280);
    },
    [navigate],
  );
}

const choiceClass = (on) =>
  `inline-flex min-h-11 items-center gap-2 rounded-sm border text-sm transition ${
    on ? 'border-gold bg-gold/10 text-gold' : 'border-ink/15 text-ink hover:border-mauve'
  }`;

function QuickOrderSheet({ request, onClose }) {
  const { look, piece } = request;
  const item = piece || { id: look.id, name: look.name, price: look.price };
  const { colors } = look;
  const available = look.inStock;
  const priced = item.price > 0;
  const { addItem } = useCart();

  const firstColor = colors.includes(request.color) ? request.color : colors.length === 1 ? colors[0] : '';
  const [color, setColor] = useState(firstColor);
  // لكل لون مقاساته وكميته: المعروض مقاسات اللون المختار.
  const [size, setSize] = useState(() => sizeAfterColor(look, firstColor, ''));
  const sizes = sizesFor(look, color);
  const variant = variantOf(look, color);
  const [qty, setQty] = useState(1);
  // لا تُطلب قطع أكثر مما بقي من المقاس (أو اللون).
  const left = variant ? sizeLeft(variant, size) : null;
  const maxQty = left !== null ? Math.max(1, Math.min(20, left)) : 20;
  const fees = useDeliveryFees();
  const [deliveryType, setDeliveryType] = useState('home');
  const imageFor = (c) => (piece ? piece.image : colorImage(look, c) || look.images[0] || '');
  const [image, setImage] = useState(() => imageFor(color));
  useEffect(() => setQty((q) => Math.min(q, maxQty)), [maxQty]);

  const saved = useMemo(loadCustomer, []);
  const [customer, setCustomer] = useState(saved || EMPTY_CUSTOMER);
  const [editing, setEditing] = useState(!saved);
  const [errors, setErrors] = useState({});
  const [sending, setSending] = useState(false);
  const [failure, setFailure] = useState('');
  const [done, setDone] = useState(null);
  const [inCart, setInCart] = useState(false);

  const panel = useRef(null);
  const shot = useRef(null);
  const turning = useRef(false);

  // Esc يغلق، والتركيز يدخل اللوحة ثم يعود حيث كان.
  useEffect(() => {
    const before = document.activeElement;
    const overflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    panel.current?.focus({ preventScroll: true });
    const onKey = (e) => {
      if (e.key === 'Escape') onClose();
    };
    window.addEventListener('keydown', onKey);
    return () => {
      window.removeEventListener('keydown', onKey);
      document.body.style.overflow = overflow;
      before?.focus?.({ preventScroll: true });
    };
  }, [onClose]);

  const clearError = (key) => setErrors((all) => ({ ...all, [key]: undefined }));

  /** لون آخر: الصورة تدور ويتبدّل اللون، كما في منصة العرض. */
  const pickColor = async (c) => {
    if (turning.current || c === color) return;
    setColor(c);
    setSize((s) => sizeAfterColor(look, c, s));
    clearError('color');
    clearError('size');
    const next = imageFor(c);
    if (!next || next === image) return;
    turning.current = true;
    await turnImage(shot.current, optimizedImage(next, 500), () => flushSync(() => setImage(next)));
    turning.current = false;
  };

  const pickSize = (s) => {
    setSize(s);
    clearError('size');
  };

  const changeCustomer = (key, value) => {
    setCustomer((c) => ({ ...c, [key]: value }));
    clearError(key);
  };

  const check = (withCustomer) => {
    const next = {};
    if (sizes.length && !size) next.size = 'اختاري المقاس';
    if (colors.length && !color) next.color = 'اختاري اللون';
    if (variant && isSoldOut(variant)) next.color = 'هذا اللون نفد، اختاري لوناً آخر';
    else if (variant && size && isSizeSoldOut(variant, size)) next.size = 'هذا المقاس نفد، اختاري غيره';
    if (withCustomer && editing) Object.assign(next, validateCustomer(customer));
    setErrors(next);
    const ok = Object.keys(next).length === 0;
    // أول خطأ قد يكون خارج الشاشة (تحت أو فوق): نُظهره.
    if (!ok) {
      setTimeout(() =>
        panel.current
          ?.querySelector('[data-error]')
          ?.scrollIntoView({ block: 'center', behavior: 'smooth' }),
      );
    }
    return ok;
  };

  const line = () => ({
    productId: item.id,
    name: item.name,
    price: item.price,
    qty,
    size,
    color,
    image: absoluteUrl(image),
  });

  const submit = async (e) => {
    e.preventDefault();
    if (sending || !check(true)) return;
    saveCustomer(customer);
    setEditing(false);
    setSending(true);
    setFailure('');
    const items = [line()];
    const type = available ? 'purchase' : 'inquiry';
    const delivery = type === 'purchase' ? chosenDelivery(fees, customer.wilaya, deliveryType) : null;
    try {
      const created = await createOrder({ customer, items, type, delivery });
      setDone({ ...created, customer, items, total: item.price * qty + (delivery?.fee || 0), type, delivery });
    } catch (err) {
      console.error(err);
      setFailure(err.message || 'تعذّر إرسال الطلبية، حاولي مرة أخرى');
    } finally {
      setSending(false);
    }
  };

  const toCart = () => {
    if (!check(false)) return;
    addItem({ id: item.id, name: item.name, price: item.price, images: [image] }, { size, color, qty });
    setInCart(true);
  };

  const options = [color, size && `مقاس ${size}`].filter(Boolean).join(' — ');

  return (
    <div
      className="qo-back fixed inset-0 z-[90] flex items-end bg-black/45 md:items-stretch md:justify-start"
      dir="rtl"
      onMouseDown={(e) => e.target === e.currentTarget && onClose()}
    >
      <form
        ref={panel}
        role="dialog"
        aria-modal="true"
        aria-labelledby="qo-title"
        tabIndex={-1}
        noValidate
        onSubmit={submit}
        className="qo-panel relative flex max-h-[92svh] w-full flex-col overflow-y-auto overscroll-contain rounded-t-2xl bg-white text-ink shadow-2xl outline-none md:h-full md:max-h-none md:w-[440px] md:rounded-none"
      >
        <header className="sticky top-0 z-10 flex items-center justify-between border-b border-ink/10 bg-white/95 px-5 py-2 backdrop-blur">
          <h2 id="qo-title" className="text-base font-semibold">
            {done ? 'تم استلام طلبكِ' : 'طلب سريع'}
          </h2>
          <button
            type="button"
            onClick={onClose}
            aria-label="إغلاق"
            className="grid h-11 w-11 place-items-center rounded-full transition hover:bg-ink/5"
          >
            <X size={20} />
          </button>
        </header>

        {done ? (
          <div className="px-6 py-10 text-center">
            <CheckCircle2 size={52} className="mx-auto text-green-600" />
            <p className="mt-5 text-sm text-muted">رقم الطلبية</p>
            <p className="font-display text-2xl tracking-wider">{done.orderNumber}</p>
            <p className="mt-5 text-sm">
              {item.name}
              {options && <span className="text-muted"> ({options})</span>}
              <span className="text-muted"> × {qty}</span>
            </p>
            <DeliveryTotal delivery={done.delivery} total={done.total} />
            <p className="mt-4 text-sm leading-relaxed text-muted">
              سنتصل بكِ على{' '}
              <strong className="text-ink" dir="ltr">
                {done.customer.phone}
              </strong>{' '}
              لتأكيد الطلبية والاتفاق على العربون{done.delivery ? '' : ' وسعر التوصيل'}.
            </p>
            <div className="mt-8 flex flex-col gap-3">
              {WHATSAPP && (
                <a
                  href={whatsappLink(WHATSAPP, whatsappMessage(done))}
                  target="_blank"
                  rel="noreferrer noopener"
                  className="inline-flex min-h-12 items-center justify-center gap-2 rounded-sm bg-green-600 px-6 text-sm font-semibold text-white transition hover:bg-green-700"
                >
                  <MessageCircle size={17} />
                  أرسلي عبر واتساب
                </a>
              )}
              <button
                type="button"
                onClick={onClose}
                className="min-h-12 rounded-sm border border-ink/20 px-6 text-sm transition hover:border-gold"
              >
                متابعة التصفّح
              </button>
            </div>
          </div>
        ) : (
          <>
            <div className="flex gap-4 px-5 pt-5">
              <div className="h-44 w-32 shrink-0 overflow-hidden rounded-md bg-ivory">
                {image && (
                  <img
                    ref={shot}
                    src={optimizedImage(image, 500)}
                    alt={item.name}
                    className={`h-full w-full object-contain ${isAnimatedImage(look, image) ? 'mix-blend-multiply' : ''}`}
                    draggable={false}
                  />
                )}
              </div>
              <div className="min-w-0 flex-1 pt-1">
                {look.category && <p className="text-xs text-muted">{look.category}</p>}
                <h3 className="mt-1 text-lg font-semibold leading-snug">{item.name}</h3>
                <p className="mt-2 font-display text-lg">
                  <Price price={item.price} oldPrice={piece ? 0 : look.oldPrice} />
                </p>
                <p className={`mt-1 text-xs ${available ? 'text-green-700' : 'text-red-600'}`}>
                  {available ? 'متوفّر' : 'نفد حالياً — يمكنكِ الاستفسار عن توفّره'}
                </p>
              </div>
            </div>

            {colors.length > 0 && (
              <div className="px-5 pt-5" role="group" aria-labelledby="qo-colors">
                <p id="qo-colors" className="mb-2 text-xs text-muted">
                  الألوان المتوفّرة
                  {color && <span className="text-ink"> — {color}</span>}
                </p>
                <div className="flex flex-wrap gap-2">
                  {colors.map((c) => {
                    const swatch = !piece && colorImage(look, c);
                    const out = Boolean(variantOf(look, c) && isSoldOut(variantOf(look, c)));
                    return (
                      <button
                        key={c}
                        type="button"
                        onClick={() => pickColor(c)}
                        aria-pressed={color === c}
                        disabled={out}
                        className={`${out ? 'inline-flex min-h-11 cursor-not-allowed items-center gap-2 rounded-sm border border-ink/10 text-sm text-muted line-through opacity-60' : choiceClass(color === c)} ${swatch ? 'py-1 pe-3 ps-1' : 'px-4'}`}
                      >
                        {swatch && (
                          <img
                            src={optimizedImage(swatch, 80)}
                            alt=""
                            className={`h-11 w-8 object-contain ${isAnimatedImage(look, swatch) ? 'mix-blend-multiply' : ''}`}
                          />
                        )}
                        {c}
                        {out && <span className="text-xs no-underline">(نفد)</span>}
                      </button>
                    );
                  })}
                </div>
                {errors.color && (
                  <p className="mt-1 text-xs text-red-600" data-error>
                    {errors.color}
                  </p>
                )}
              </div>
            )}

            {sizes.length > 0 && (
              <div className="px-5 pt-5" role="group" aria-labelledby="qo-sizes">
                <p id="qo-sizes" className="mb-2 text-xs text-muted">
                  المقاسات المتوفّرة
                </p>
                <div className="flex flex-wrap gap-2">
                  {sizes.map((s) => {
                    const out = Boolean(variant && isSizeSoldOut(variant, s));
                    return (
                      <button
                        key={s}
                        type="button"
                        onClick={() => pickSize(s)}
                        aria-pressed={size === s}
                        disabled={out}
                        className={`${out ? 'inline-flex min-h-11 cursor-not-allowed items-center rounded-sm border border-ink/10 text-sm text-muted line-through opacity-60' : choiceClass(size === s)} min-w-11 justify-center px-4`}
                      >
                        {s}
                        {out && <span className="ms-1 text-[11px]">(نفد)</span>}
                      </button>
                    );
                  })}
                </div>
                {errors.size && (
                  <p className="mt-1 text-xs text-red-600" data-error>
                    {errors.size}
                  </p>
                )}
              </div>
            )}

            <div className="flex items-center justify-between px-5 pt-5">
              <span className="text-xs text-muted">الكمية</span>
              <div className="flex items-center rounded-sm border border-ink/15">
                <button
                  type="button"
                  aria-label="إنقاص الكمية"
                  onClick={() => setQty((q) => Math.max(1, q - 1))}
                  className="grid h-11 w-11 place-items-center"
                >
                  <Minus size={16} />
                </button>
                <span className="w-8 text-center text-sm" aria-live="polite">
                  {qty}
                </span>
                <button
                  type="button"
                  aria-label="زيادة الكمية"
                  onClick={() => setQty((q) => Math.min(maxQty, q + 1))}
                  className="grid h-11 w-11 place-items-center"
                >
                  <Plus size={16} />
                </button>
              </div>
            </div>

            <section className="mx-5 mt-6 border-t border-ink/10 pt-5" aria-labelledby="qo-customer">
              <div className="mb-3 flex min-h-11 items-center justify-between">
                <h3 id="qo-customer" className="text-sm font-semibold">
                  معلوماتكِ للتوصيل
                </h3>
                {!editing && (
                  <button
                    type="button"
                    onClick={() => setEditing(true)}
                    className="min-h-11 px-2 text-xs text-mauve underline underline-offset-4 transition hover:text-gold"
                  >
                    تعديل
                  </button>
                )}
              </div>
              {editing ? (
                <div className="space-y-4">
                  <CustomerFields form={customer} errors={errors} onChange={changeCustomer} />
                  <p className="text-[11px] leading-relaxed text-muted">
                    تُحفظ على جهازكِ فقط، فلا تكتبينها مرة أخرى مع المنتج التالي.
                  </p>
                </div>
              ) : (
                <div className="rounded-sm bg-ivory p-4 text-sm leading-relaxed">
                  <p className="font-semibold">{customer.fullName}</p>
                  <p className="text-muted" dir="ltr" style={{ textAlign: 'right' }}>
                    {customer.phone}
                  </p>
                  <p className="text-muted">
                    {customer.wilaya} — {customer.address}
                  </p>
                </div>
              )}
            </section>

            {available && priced && (
              <div className="px-5 pt-5 empty:hidden">
                <DeliveryChoice fees={fees} wilaya={customer.wilaya} value={deliveryType} onChange={setDeliveryType} />
              </div>
            )}

            <footer className="sticky bottom-0 mt-6 border-t border-ink/10 bg-white px-5 pb-5 pt-4">
              <div className="mb-3 flex items-baseline justify-between">
                <span className="text-sm text-muted">المجموع</span>
                <span className="font-display text-lg">
                  {priced
                    ? formatPrice(
                        item.price * qty +
                          ((available && chosenDelivery(fees, customer.wilaya, deliveryType)?.fee) || 0),
                      )
                    : 'نخبركِ بالسعر عند الاتصال'}
                </span>
              </div>
              {failure && (
                <p className="mb-3 rounded-sm border border-red-200 bg-red-50 p-3 text-sm text-red-700">
                  {failure}
                </p>
              )}
              <button
                type="submit"
                disabled={sending}
                className="min-h-12 w-full rounded-sm bg-gold px-6 text-sm font-semibold text-white transition hover:bg-gold-light disabled:cursor-not-allowed disabled:bg-ink/15 disabled:text-muted"
              >
                {sending ? 'جارٍ الإرسال...' : available ? 'تأكيد الطلب' : 'إرسال استفسار'}
              </button>
              {priced && available && (
                <button
                  type="button"
                  onClick={toCart}
                  className="mt-1 min-h-11 w-full text-xs text-mauve underline underline-offset-4 transition hover:text-gold"
                >
                  {inCart ? 'أُضيف إلى السلة ✓' : 'أو أضيفيه إلى السلة لتطلبي عدّة منتجات معاً'}
                </button>
              )}
              <p className="mt-2 text-center text-[11px] leading-relaxed text-muted">
                سنتصل بكِ لتأكيد الطلبية، ويُطلب عربون بسيط من سعر المنتج. لا نطلب أي بيانات بنكية.
              </p>
            </footer>
          </>
        )}
      </form>
    </div>
  );
}
