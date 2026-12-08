import { useState } from 'react';
import { Link, Navigate } from 'react-router-dom';
import { CheckCircle2, MessageCircle } from 'lucide-react';
import DepositNotice from '../components/DepositNotice';
import Ornament from '../components/Ornament';
import { formatPrice } from '../lib/catalog';
import { useCart } from '../lib/cart';
import { createOrder, whatsappLink, whatsappMessage } from '../lib/orders';
import { WILAYAS, isValidAlgerianPhone } from '../lib/wilayas';
import { WHATSAPP } from '../firebase';

const EMPTY = {
  fullName: '',
  phone: '',
  wilaya: '',
  address: '',
  notes: '',
};

function Field({ label, error, children, required }) {
  return (
    <label className="block">
      <span className="mb-1.5 block text-xs text-muted">
        {label}
        {required && <span className="text-red-600"> *</span>}
      </span>
      {children}
      {error && <span className="mt-1 block text-xs text-red-600">{error}</span>}
    </label>
  );
}

const inputClass =
  'h-12 w-full rounded-sm border bg-white px-4 text-sm text-ink outline-none transition focus:border-gold';

export default function Checkout() {
  const { items, subtotal, clear } = useCart();

  // المرحلة: notice → form → success
  const [stage, setStage] = useState('notice');
  const [form, setForm] = useState(EMPTY);
  const [type, setType] = useState('purchase');
  const [errors, setErrors] = useState({});
  const [submitting, setSubmitting] = useState(false);
  const [submitError, setSubmitError] = useState('');
  const [result, setResult] = useState(null);

  if (items.length === 0 && stage !== 'success') {
    return <Navigate to="/cart" replace />;
  }

  const update = (key) => (e) => {
    setForm((f) => ({ ...f, [key]: e.target.value }));
    setErrors((prev) => ({ ...prev, [key]: undefined }));
  };

  const validate = () => {
    const next = {};
    if (form.fullName.trim().length < 2) next.fullName = 'الرجاء كتابة الاسم الكامل';
    if (!isValidAlgerianPhone(form.phone)) {
      next.phone = 'رقم غير صالح — الصيغة: 0XXXXXXXXX (يبدأ بـ 05 أو 06 أو 07)';
    }
    if (!form.wilaya) next.wilaya = 'اختاري الولاية';
    if (form.address.trim().length < 3) next.address = 'الرجاء كتابة البلدية أو العنوان';
    setErrors(next);
    return Object.keys(next).length === 0;
  };

  const submit = async (e) => {
    e.preventDefault();
    if (!validate()) return;

    setSubmitting(true);
    setSubmitError('');
    try {
      const created = await createOrder({ customer: form, items, type });
      setResult({ ...created, customer: form, items, total: subtotal, type });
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
        </div>

        <p className="mt-6 text-sm leading-relaxed text-muted">
          سنتصل بكِ على الرقم <strong className="text-ink">{result.customer.phone}</strong> لتأكيد
          الطلبية والاتفاق على العربون وسعر التوصيل.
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
          <Field label="الاسم الكامل" required error={errors.fullName}>
            <input
              type="text"
              value={form.fullName}
              onChange={update('fullName')}
              autoComplete="name"
              className={`${inputClass} ${errors.fullName ? 'border-red-400' : 'border-ink/15'}`}
            />
          </Field>

          <Field label="رقم الهاتف" required error={errors.phone}>
            <input
              type="tel"
              inputMode="numeric"
              value={form.phone}
              onChange={update('phone')}
              placeholder="0XXXXXXXXX"
              autoComplete="tel"
              dir="ltr"
              className={`${inputClass} text-end ${errors.phone ? 'border-red-400' : 'border-ink/15'}`}
            />
          </Field>

          <Field label="الولاية" required error={errors.wilaya}>
            <select
              value={form.wilaya}
              onChange={update('wilaya')}
              className={`${inputClass} ${errors.wilaya ? 'border-red-400' : 'border-ink/15'}`}
            >
              <option value="">اختاري الولاية</option>
              {WILAYAS.map((w, i) => (
                <option key={w} value={w}>
                  {String(i + 1).padStart(2, '0')} — {w}
                </option>
              ))}
            </select>
          </Field>

          <Field label="البلدية / العنوان" required error={errors.address}>
            <input
              type="text"
              value={form.address}
              onChange={update('address')}
              autoComplete="street-address"
              className={`${inputClass} ${errors.address ? 'border-red-400' : 'border-ink/15'}`}
            />
          </Field>

          <Field label="ملاحظات (اختياري)">
            <textarea
              value={form.notes}
              onChange={update('notes')}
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

          <div className="rounded-sm border border-ink/10 bg-white p-4">
            <div className="flex justify-between text-sm">
              <span className="text-muted">عدد المنتجات</span>
              <span className="text-ink">{items.reduce((s, i) => s + i.qty, 0)}</span>
            </div>
            <div className="mt-2 flex justify-between">
              <span className="font-semibold text-ink">المجموع</span>
              <span className="font-display text-xl text-gold">{formatPrice(subtotal)}</span>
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
