import { WILAYAS } from '../lib/wilayas';

export const inputClass =
  'h-12 w-full rounded-sm border bg-white px-4 text-sm text-ink outline-none transition focus:border-gold';

export function Field({ label, error, children, required }) {
  return (
    <label className="block">
      <span className="mb-1.5 block text-xs text-muted">
        {label}
        {required && <span className="text-red-600"> *</span>}
      </span>
      {children}
      {error && (
        <span className="mt-1 block text-xs text-red-600" data-error>
          {error}
        </span>
      )}
    </label>
  );
}

const border = (error) => (error ? 'border-red-400' : 'border-ink/15');

/** الاسم والهاتف والولاية والعنوان — نفس الحقول في السلة والطلب السريع. */
export default function CustomerFields({ form, errors, onChange }) {
  const update = (key) => (e) => onChange(key, e.target.value);
  return (
    <>
      <Field label="الاسم الكامل" required error={errors.fullName}>
        <input
          type="text"
          value={form.fullName}
          onChange={update('fullName')}
          autoComplete="name"
          className={`${inputClass} ${border(errors.fullName)}`}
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
          className={`${inputClass} text-end ${border(errors.phone)}`}
        />
      </Field>

      <Field label="الولاية" required error={errors.wilaya}>
        <select
          value={form.wilaya}
          onChange={update('wilaya')}
          className={`${inputClass} ${border(errors.wilaya)}`}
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
          className={`${inputClass} ${border(errors.address)}`}
        />
      </Field>
    </>
  );
}
