/**
 * تأكيد الطلبية داخل صفحة المنتج، يظهر حين تُضاف قطعة إلى السلة.
 *
 * أول مرة: معلومات التوصيل ثم «تأكيد الطلبية» أو «مواصلة التسوّق».
 * بعدها تكون المعلومات محفوظة على الجهاز، فلا تظهر الاستمارة بل الزرّان
 * فقط، والتأكيد يرسل كل ما في السلة في طلبية واحدة.
 */
import { useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import { CheckCircle2, MessageCircle } from 'lucide-react';
import CustomerFields from './CustomerFields';
import { WHATSAPP } from '../firebase';
import { formatPrice, optimizedImage, useDeliveryFees } from '../lib/catalog';
import { chosenDelivery } from '../lib/delivery';
import DeliveryChoice, { DeliveryTotal } from './DeliveryChoice';
import { useCart } from '../lib/cart';
import { EMPTY_CUSTOMER, loadCustomer, saveCustomer, validateCustomer } from '../lib/customer';
import { createOrder, whatsappLink, whatsappMessage } from '../lib/orders';

const options = (i) => [i.size && `مقاس ${i.size}`, i.color].filter(Boolean).join(' — ');

function Lines({ items }) {
  return (
    <ul className="divide-y divide-ink/5">
      {items.map((i) => (
        <li key={i.key} className="flex items-center gap-3 py-2 text-sm">
          {i.image && (
            <img src={optimizedImage(i.image, 96)} alt="" className="h-12 w-9 shrink-0 object-contain" />
          )}
          <span className="min-w-0 flex-1 text-ink">
            {i.name}
            {options(i) && <span className="block text-xs text-muted">{options(i)}</span>}
          </span>
          <span className="shrink-0 text-xs text-muted">× {i.qty}</span>
          <span className="shrink-0 text-gold">{formatPrice(i.price * i.qty)}</span>
        </li>
      ))}
    </ul>
  );
}

/** [addedAt] يتغيّر مع كل إضافة: بعد طلبية مرسلة، الإضافة التالية تبدأ طلبية جديدة. */
export default function OrderPanel({ addedAt, onContinue }) {
  const { items, count, subtotal, clear } = useCart();
  const [customer, setCustomer] = useState(() => loadCustomer() || EMPTY_CUSTOMER);
  const [editing, setEditing] = useState(() => !loadCustomer());
  const [errors, setErrors] = useState({});
  const [sending, setSending] = useState(false);
  const [failure, setFailure] = useState('');
  const [done, setDone] = useState(null);
  const fees = useDeliveryFees();
  const [deliveryType, setDeliveryType] = useState('home');
  const delivery = chosenDelivery(fees, customer.wilaya, deliveryType);
  const total = subtotal + (delivery?.fee || 0);
  const box = useRef(null);
  const title = useRef(null);

  // كل إضافة: اللوحة تظهر أمام الزبونة، وما أُرسل سابقاً يُطوى.
  useEffect(() => {
    setDone(null);
    setFailure('');
    box.current?.scrollIntoView({ behavior: 'smooth', block: 'start' });
    title.current?.focus({ preventScroll: true });
  }, [addedAt]);

  const change = (key, value) => {
    setCustomer((c) => ({ ...c, [key]: value }));
    setErrors((all) => ({ ...all, [key]: undefined }));
  };

  /** المعلومات الصالحة تُحفظ ولو لم تؤكَّد الطلبية، فلا تُكتب مرة أخرى. */
  const keepIfValid = () => {
    if (editing && Object.keys(validateCustomer(customer)).length === 0) saveCustomer(customer);
  };

  const submit = async (e) => {
    e.preventDefault();
    if (sending || items.length === 0) return;
    if (editing) {
      const next = validateCustomer(customer);
      setErrors(next);
      if (Object.keys(next).length) {
        setTimeout(() =>
          box.current?.querySelector('[data-error]')?.scrollIntoView({ block: 'center', behavior: 'smooth' }),
        );
        return;
      }
    }
    saveCustomer(customer);
    setEditing(false);
    setSending(true);
    setFailure('');
    try {
      const created = await createOrder({ customer, items, type: 'purchase', delivery });
      setDone({ ...created, customer, items, total, type: 'purchase', delivery });
      clear();
    } catch (err) {
      console.error(err);
      setFailure(err.message || 'تعذّر إرسال الطلبية، حاولي مرة أخرى');
    } finally {
      setSending(false);
    }
  };

  const shell = 'mt-6 scroll-mt-24 rounded-md border border-gold/30 bg-white p-5 shadow-sm';
  const heading = 'text-base font-semibold text-ink outline-none';
  const secondary =
    'min-h-12 rounded-sm border border-ink/20 px-6 text-sm text-ink transition hover:border-gold hover:text-gold';

  if (done) {
    return (
      <section ref={box} className={`${shell} text-center`} aria-labelledby="op-title" dir="rtl">
        <CheckCircle2 size={44} className="mx-auto text-green-600" />
        <h2 id="op-title" ref={title} tabIndex={-1} className={`${heading} mt-3`}>
          تم استلام طلبكِ
        </h2>
        <p className="mt-3 text-sm text-muted">رقم الطلبية</p>
        <p className="font-display text-2xl tracking-wider text-gold">{done.orderNumber}</p>
        <div className="mt-4 text-start">
          <Lines items={done.items} />
        </div>
        <DeliveryTotal delivery={done.delivery} total={done.total} />
        <p className="mt-4 text-sm leading-relaxed text-muted">
          سنتصل بكِ على{' '}
          <strong className="text-ink" dir="ltr">
            {done.customer.phone}
          </strong>{' '}
          لتأكيد الطلبية والاتفاق على العربون{done.delivery ? '' : ' وسعر التوصيل'}.
        </p>
        <div className="mt-5 flex flex-col gap-3 sm:flex-row-reverse">
          {WHATSAPP && (
            <a
              href={whatsappLink(WHATSAPP, whatsappMessage(done))}
              target="_blank"
              rel="noreferrer noopener"
              className="inline-flex min-h-12 flex-1 items-center justify-center gap-2 rounded-sm bg-green-600 px-6 text-sm font-semibold text-white transition hover:bg-green-700"
            >
              <MessageCircle size={17} />
              أرسلي عبر واتساب
            </a>
          )}
          <button type="button" onClick={onContinue} className={`${secondary} flex-1`}>
            مواصلة التسوّق
          </button>
        </div>
      </section>
    );
  }

  if (items.length === 0) return null;

  return (
    <form
      ref={box}
      onSubmit={submit}
      noValidate
      className={shell}
      aria-labelledby="op-title"
      dir="rtl"
    >
      <div className="flex items-baseline justify-between gap-3">
        <h2 id="op-title" ref={title} tabIndex={-1} className={heading}>
          <CheckCircle2 size={18} className="me-1 inline text-green-600" />
          أُضيفت إلى السلة
        </h2>
        <Link to="/cart" className="text-xs text-mauve underline underline-offset-4 hover:text-gold">
          تعديل السلة
        </Link>
      </div>

      <div className="mt-3">
        <Lines items={items} />
      </div>
      <div className="mt-2 flex items-baseline justify-between border-t border-ink/10 pt-3">
        <span className="text-sm text-muted">
          المجموع ({count} {count === 1 ? 'قطعة' : 'قطع'})
        </span>
        <span className="font-display text-lg text-gold">{formatPrice(subtotal)}</span>
      </div>

      <section className="mt-5 border-t border-ink/10 pt-4" aria-labelledby="op-customer">
        <div className="mb-3 flex min-h-11 items-center justify-between">
          <h3 id="op-customer" className="text-sm font-semibold text-ink">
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
            <CustomerFields form={customer} errors={errors} onChange={change} />
            <p className="text-[11px] leading-relaxed text-muted">
              تُحفظ على جهازكِ فقط، فلا تكتبينها مرة أخرى مع المنتج التالي.
            </p>
          </div>
        ) : (
          <div className="rounded-sm bg-ivory p-4 text-sm leading-relaxed">
            <p className="font-semibold text-ink">{customer.fullName}</p>
            <p className="text-muted" dir="ltr" style={{ textAlign: 'right' }}>
              {customer.phone}
            </p>
            <p className="text-muted">
              {customer.wilaya} — {customer.address}
            </p>
          </div>
        )}
      </section>

      {delivery && (
        <div className="mt-4 space-y-2">
          <DeliveryChoice fees={fees} wilaya={customer.wilaya} value={deliveryType} onChange={setDeliveryType} />
          <div className="flex items-baseline justify-between">
            <span className="text-sm text-muted">المجموع مع التوصيل</span>
            <span className="font-display text-lg text-gold">{formatPrice(total)}</span>
          </div>
        </div>
      )}

      {failure && (
        <p className="mt-4 rounded-sm border border-red-200 bg-red-50 p-3 text-sm text-red-700">{failure}</p>
      )}

      <div className="mt-5 flex flex-col gap-3 sm:flex-row-reverse">
        <button
          type="submit"
          disabled={sending}
          className="min-h-12 flex-1 rounded-sm bg-gold px-6 text-sm font-semibold text-white transition hover:bg-gold-light disabled:cursor-not-allowed disabled:bg-ink/15 disabled:text-muted"
        >
          {sending ? 'جارٍ الإرسال...' : 'تأكيد الطلبية'}
        </button>
        <button
          type="button"
          onClick={() => {
            keepIfValid();
            onContinue();
          }}
          className={`${secondary} flex-1`}
        >
          مواصلة التسوّق
        </button>
      </div>
      <p className="mt-3 text-center text-[11px] leading-relaxed text-muted">
        سنتصل بكِ لتأكيد الطلبية، ويُطلب عربون بسيط من سعر المنتج. لا نطلب أي بيانات بنكية.
      </p>
    </form>
  );
}
