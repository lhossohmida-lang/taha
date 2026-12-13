import { useState } from 'react';
import { Link, Navigate } from 'react-router-dom';
import { CheckCircle2, MessageCircle } from 'lucide-react';
import CustomerFields, { Field } from '../components/CustomerFields';
import DepositNotice from '../components/DepositNotice';
import Ornament from '../components/Ornament';
import DeliveryChoice from '../components/DeliveryChoice';
import { formatPrice, useDeliveryFees } from '../lib/catalog';
import { chosenDelivery, DELIVERY_LABEL } from '../lib/delivery';
import { useCart } from '../lib/cart';
import { EMPTY_CUSTOMER, loadCustomer, saveCustomer, validateCustomer } from '../lib/customer';
import { createOrder, whatsappLink, whatsappMessage } from '../lib/orders';
import { WHATSAPP } from '../firebase';

export default function Checkout() {
  const { items, subtotal, clear } = useCart();

  // المرحلة: notice → form → success
  const [stage, setStage] = useState('notice');
  // معلومات طلبية سابقة تُملأ تلقائياً.
  const [form, setForm] = useState(() => ({ ...(loadCustomer() || EMPTY_CUSTOMER), notes: '' }));
  const [type, setType] = useState('purchase');
  const [errors, setErrors] = useState({});
  const [submitting, setSubmitting] = useState(false);
  const [submitError, setSubmitError] = useState('');
  const [result, setResult] = useState(null);
  const fees = useDeliveryFees();
  const [deliveryType, setDeliveryType] = useState('home');
  // الاستفسار بلا توصيل محسوب.
  const delivery = type === 'purchase' ? chosenDelivery(fees, form.wilaya, deliveryType) : null;
  const total = subtotal + (delivery?.fee || 0);

  if (items.length === 0 && stage !== 'success') {
    return <Navigate to="/cart" replace />;
  }

  const change = (key, value) => {
    setForm((f) => ({ ...f, [key]: value }));
    setErrors((prev) => ({ ...prev, [key]: undefined }));
  };

  const validate = () => {
    const next = validateCustomer(form);
    setErrors(next);
    return Object.keys(next).length === 0;
  };

  const submit = async (e) => {
    e.preventDefault();
    if (!validate()) return;
    saveCustomer(form);

    setSubmitting(true);
    setSubmitError('');
    try {
      const created = await createOrder({ customer: form, items, type, delivery });
      setResult({ ...created, customer: form, items, total, type, delivery });
      clear();
      setStage('success');
    } catch (err) {
      console.error(err);
      setSubmitError(err.message || 'تعذّر إرسال الطلبية، حاولي مرة أخرى');
    } finally {
      setSubmitting(false);
    }
  };

  // ── المرحلة الثالثة: النجاح ─────────────────────────────────
  if (stage === 'success' && result) {
    const message = whatsappMessage(result);
    return (
      <main className="mx-auto max-w-2xl px-4 py-16 text-center">
        <CheckCircle2 size={56} className="mx-auto text-green-600" />
        <h1 className="mt-5 font-display text-3xl text-ink">تم استلام طلبكِ</h1>
        <Ornament className="my-5" />

        <p className="text-sm text-muted">رقم الطلبية</p>
        <p className="font-display text-3xl tracking-wider text-gold">{result.orderNumber}</p>

        <div className="mt-8 rounded-sm border border-ink/10 bg-white p-5 text-start">
          <h2 className="mb-3 text-sm font-semibold text-ink">ملخّص الطلب</h2>
          <ul className="divide-y divide-ink/5">
            {result.items.map((i) => (
              <li key={i.key} className="flex justify-between gap-3 py-2 text-sm">
                <span className="text-ink">
                  {i.name}
                  {(i.size || i.color) && (
                    <span className="text-muted">
                      {' '}
                      ({[i.size, i.color].filter(Boolean).join(' / ')})
                    </span>
                  )}
                  <span className="text-muted"> × {i.qty}</span>
                </span>
                <span className="shrink-0 text-gold">{formatPrice(i.price * i.qty)}</span>
              </li>
            ))}
          </ul>
          <div className="mt-3 flex justify-between border-t border-ink/10 pt-3">
            <span className="font-semibold text-ink">المجموع</span>
            <span className="font-display text-lg text-gold">{formatPrice(result.total)}</span>
          </div>
          {result.delivery && (
            <p className="mt-1 text-xs text-muted">
              منه التوصيل {DELIVERY_LABEL[result.delivery.type]}: {formatPrice(result.delivery.fee)}
            </p>
          )}
        </div>

        <p className="mt-6 text-sm leading-relaxed text-muted">
          سنتصل بكِ على الرقم <strong className="text-ink">{result.customer.phone}</strong> لتأكيد
          الطلبية والاتفاق على العربون{result.delivery ? '' : ' وسعر التوصيل'}.
        </p>

        <div className="mt-8 flex flex-col gap-3 sm:flex-row-reverse sm:justify-center">
          {WHATSAPP && (
            <a
              href={whatsappLink(WHATSAPP, message)}
              target="_blank"
              rel="noreferrer noopener"
              className="inline-flex min-h-12 items-center justify-center gap-2 rounded-sm bg-green-600 px-7 text-sm font-semibold text-white transition hover:bg-green-700"
            >
              <MessageCircle size={17} />
              أرسلي عبر واتساب
            </a>
          )}
          <Link
            to="/shop"
            className="inline-flex min-h-12 items-center justify-center rounded-sm border border-ink/20 px-7 text-sm text-ink transition hover:border-gold hover:text-gold"
          >
            متابعة التسوّق
          </Link>
        </div>
      </main>
    );
  }

  return (
    <>
      {/* المرحلة الأولى: رسالة العربون — قبل أي إنشاء للطلبية */}
      {stage === 'notice' && (
        <DepositNotice
          onAccept={() => setStage('form')}
          onBack={() => window.history.back()}
        />
      )}

      {/* المرحلة الثانية: النموذج */}
      <main className="mx-auto max-w-2xl px-4 py-10">
        <h1 className="text-center font-display text-4xl text-ink">إتمام الطلب</h1>
        <Ornament className="my-6" />

        <form onSubmit={submit} noValidate className="space-y-5">
          <CustomerFields form={form} errors={errors} onChange={change} />

          <Field label="ملاحظات (اختياري)">
            <textarea
              value={form.notes}
              onChange={(e) => change('notes', e.target.value)}
              rows={3}
              maxLength={500}
              className="w-full rounded-sm border border-ink/15 bg-white p-4 text-sm text-ink outline-none transition focus:border-gold"
            />
          </Field>

          <fieldset>
            <legend className="mb-2 text-xs text-muted">نوع الطلب</legend>
            <div className="flex gap-3">
              {[
                { value: 'purchase', label: 'طلب شراء' },
                { value: 'inquiry', label: 'استفسار فقط' },
              ].map((opt) => (
                <button
                  key={opt.value}
                  type="button"
                  onClick={() => setType(opt.value)}
                  aria-pressed={type === opt.value}
                  className={`min-h-12 flex-1 rounded-sm border text-sm transition ${
                    type === opt.value
                      ? 'border-gold bg-gold/10 text-gold'
                      : 'border-ink/15 text-ink hover:border-mauve'
                  }`}
                >
                  {opt.label}
                </button>
              ))}
            </div>
          </fieldset>

          {delivery && (
            <DeliveryChoice fees={fees} wilaya={form.wilaya} value={deliveryType} onChange={setDeliveryType} />
          )}

          <div className="rounded-sm border border-ink/10 bg-white p-4">
            <div className="flex justify-between text-sm">
              <span className="text-muted">عدد المنتجات</span>
              <span className="text-ink">{items.reduce((s, i) => s + i.qty, 0)}</span>
            </div>
            <div className="mt-2 flex justify-between">
              <span className="font-semibold text-ink">المجموع</span>
              <span className="font-display text-xl text-gold">{formatPrice(total)}</span>
            </div>
          </div>

          <p className="text-xs leading-relaxed text-muted">
            لا نطلب أي بيانات بنكية. الدفع والعربون يُنسَّقان معكِ هاتفياً أو عبر واتساب.
          </p>

          {submitError && (
            <p className="rounded-sm border border-red-200 bg-red-50 p-3 text-sm text-red-700">
              {submitError}
            </p>
          )}

          <button
            type="submit"
            disabled={submitting}
            className="min-h-12 w-full rounded-sm bg-gold px-8 text-sm font-semibold text-white transition hover:bg-gold-light disabled:cursor-not-allowed disabled:bg-ink/15 disabled:text-muted"
          >
            {submitting ? 'جارٍ الإرسال...' : 'إرسال الطلب'}
          </button>
        </form>
      </main>
    </>
  );
}
