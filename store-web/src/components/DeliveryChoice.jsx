/** سعر التوصيل لولاية الزبونة: للمنزل أو للمكتب. لا يظهر شيء بلا ولاية أو بلا أسعار. */
import { formatPrice } from '../lib/catalog';
import { chosenDelivery, DELIVERY_LABEL, deliveryOptions } from '../lib/delivery';

export default function DeliveryChoice({ fees, wilaya, value, onChange }) {
  const options = deliveryOptions(fees, wilaya);
  if (!options.length) return null;
  const chosen = chosenDelivery(fees, wilaya, value);

  return (
    <fieldset data-delivery>
      <legend className="mb-2 text-xs text-muted">التوصيل إلى {wilaya}</legend>
      <div className="flex gap-2">
        {options.map((option) => (
          <button
            key={option.type}
            type="button"
            onClick={() => onChange(option.type)}
            aria-pressed={chosen.type === option.type}
            className={`min-h-12 flex-1 rounded-sm border px-2 py-1 text-sm transition ${
              chosen.type === option.type
                ? 'border-gold bg-gold/10 text-gold'
                : 'border-ink/15 text-ink hover:border-mauve'
            }`}
          >
            <span className="block">{DELIVERY_LABEL[option.type]}</span>
            <span className="block text-xs font-bold">{formatPrice(option.fee)}</span>
          </button>
        ))}
      </div>
    </fieldset>
  );
}

/** بعد الإرسال: التوصيل المحسوب والمجموع النهائي. لا شيء إن لم يُحسب توصيل. */
export function DeliveryTotal({ delivery, total }) {
  if (!delivery) return null;
  return (
    <p className="mt-3 text-sm text-muted">
      التوصيل {DELIVERY_LABEL[delivery.type]}: {formatPrice(delivery.fee)}
      <span className="mt-1 block font-display text-lg text-gold">المجموع: {formatPrice(total)}</span>
    </p>
  );
}
