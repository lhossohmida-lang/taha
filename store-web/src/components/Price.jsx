/** السعر، ومعه السعر قبل التخفيض مشطوباً ونسبة الخصم إن وُجد. */
import { formatPrice } from '../lib/catalog';
import { discountPercent } from '../lib/delivery';

export default function Price({ price, oldPrice }) {
  const percent = discountPercent(price, oldPrice);
  if (!percent) return formatPrice(price);
  return (
    <span className="inline-flex flex-wrap items-baseline gap-x-2">
      <span>{formatPrice(price)}</span>
      <s className="text-[0.75em] font-normal text-muted" aria-label={`السعر قبل التخفيض ${formatPrice(oldPrice)}`}>
        {formatPrice(oldPrice)}
      </s>
      <span className="rounded-sm bg-red-600 px-1.5 text-[11px] font-bold text-white" dir="ltr">
        -{percent}%
      </span>
    </span>
  );
}
