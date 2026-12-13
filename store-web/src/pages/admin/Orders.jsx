/** طلبيات المتجر: الزبونة تطلب من الموقع، وصاحب المحل يتابعها من هنا. */
import { MessageCircle, Phone } from 'lucide-react';
import { useState } from 'react';
import { cancelOrder, setDepositPaid, setOrderStatus } from '../../lib/adminOrders';
import { formatPrice, optimizedImage } from '../../lib/catalog';
import { DELIVERY_LABEL } from '../../lib/delivery';
import {
  byStatus,
  NEXT_LABEL,
  nextStatus,
  STATUS_FLOW,
  statusLabel,
  waNumber,
} from '../../lib/orderView';

const BADGE = {
  pending: 'bg-amber-100 text-amber-800',
  confirmed: 'bg-sky-100 text-sky-800',
  preparing: 'bg-indigo-100 text-indigo-800',
  shipped: 'bg-violet-100 text-violet-800',
  delivered: 'bg-green-100 text-green-800',
  cancelled: 'bg-red-100 text-red-700',
};

const FILTERS = ['all', ...STATUS_FLOW, 'cancelled'];

// الأرقام لاتينية دائماً، كما في بقية الموقع.
const dateFormat = new Intl.DateTimeFormat('ar-DZ-u-nu-latn', { dateStyle: 'medium', timeStyle: 'short' });

function Line({ label, value, strong }) {
  return (
    <div className={`flex justify-between gap-3 text-sm ${strong ? 'font-bold text-ink' : 'text-muted'}`}>
      <span>{label}</span>
      <span>{value}</span>
    </div>
  );
}

function OrderCard({ order }) {
  const [open, setOpen] = useState(order.status === 'pending');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [askCancel, setAskCancel] = useState(false);
  const next = nextStatus(order.status);
  const { customer, deposit } = order;

  const run = async (work) => {
    setBusy(true);
    setError('');
    try {
      await work();
      setAskCancel(false);
    } catch (err) {
      console.error(err);
      setError(`تعذّر الحفظ: ${err.message}`);
    } finally {
      setBusy(false);
    }
  };

  const action = 'min-h-11 rounded px-4 text-sm font-bold disabled:opacity-50';

  return (
    <li className="rounded-lg bg-white p-3 shadow-sm" data-order={order.number}>
      <button
        type="button"
        onClick={() => setOpen((v) => !v)}
        aria-expanded={open}
        className="flex w-full items-center gap-3 text-start"
      >
        <div className="min-w-0 flex-1">
          <p className="flex flex-wrap items-center gap-2 text-sm font-bold text-ink">
            <span dir="ltr">{order.number}</span>
            <span className={`rounded px-2 py-0.5 text-[11px] font-bold ${BADGE[order.status] || 'bg-ink/10 text-ink'}`}>
              {statusLabel(order.status)}
            </span>
            {order.inquiry && <span className="rounded bg-ink/10 px-2 py-0.5 text-[11px]">استفسار</span>}
          </p>
          <p className="mt-0.5 truncate text-sm text-ink">{customer.fullName}</p>
          <p className="text-xs text-muted">
            {order.createdAt ? dateFormat.format(order.createdAt) : '—'}
          </p>
        </div>
        <span className="shrink-0 text-sm font-bold text-ink">{formatPrice(order.total)}</span>
      </button>

      {open && (
        <div className="mt-3 space-y-3 border-t border-ink/10 pt-3">
          <div className="space-y-1 text-sm text-ink">
            <p className="font-bold">{customer.fullName}</p>
            <p dir="ltr" className="text-end text-muted">{customer.phone}</p>
            <p className="text-muted">
              {[customer.wilaya, customer.address].filter(Boolean).join(' — ')}
            </p>
            {customer.notes && (
              <p className="rounded bg-ivory p-2 text-xs leading-relaxed text-ink">ملاحظة: {customer.notes}</p>
            )}
            <div className="flex flex-wrap gap-2 pt-1">
              <a
                href={`tel:${customer.phone}`}
                className="inline-flex min-h-11 items-center gap-2 rounded border border-ink/20 px-4 text-sm"
              >
                <Phone size={16} /> اتصال
              </a>
              <a
                href={`https://wa.me/${waNumber(customer.phone)}`}
                target="_blank"
                rel="noreferrer noopener"
                className="inline-flex min-h-11 items-center gap-2 rounded border border-green-300 px-4 text-sm text-green-700"
              >
                <MessageCircle size={16} /> واتساب
              </a>
            </div>
          </div>

          <ul className="divide-y divide-ink/10 rounded border border-ink/10">
            {order.items.map((item, i) => (
              <li key={i} className="flex items-center gap-3 p-2">
                <div className="h-16 w-12 shrink-0 overflow-hidden rounded bg-ivory">
                  {item.image && (
                    <img src={optimizedImage(item.image, 120)} alt="" className="h-full w-full object-contain" />
                  )}
                </div>
                <div className="min-w-0 flex-1 text-sm">
                  <p className="font-bold text-ink">{item.name}</p>
                  <p className="text-xs text-muted">
                    {[item.color, item.size && `مقاس ${item.size}`].filter(Boolean).join(' — ') || 'بلا لون ولا مقاس'}
                  </p>
                </div>
                <div className="shrink-0 text-end text-xs text-muted">
                  <p>
                    {item.qty} × {formatPrice(item.price)}
                  </p>
                  <p className="font-bold text-ink">{formatPrice(item.qty * item.price)}</p>
                </div>
              </li>
            ))}
          </ul>

          <div className="space-y-1">
            {order.deliveryFee > 0 && (
              <Line
                label={`التوصيل ${DELIVERY_LABEL[customer.delivery] || ''}`.trim()}
                value={formatPrice(order.deliveryFee)}
              />
            )}
            <Line label="المجموع" value={formatPrice(order.total)} strong />
            {deposit.required > 0 && (
              <Line
                label="العربون المطلوب"
                value={`${formatPrice(deposit.required)} — ${deposit.paid ? 'مدفوع' : 'غير مدفوع'}`}
              />
            )}
          </div>

          {error && <p className="rounded bg-red-50 p-2 text-sm text-red-700" role="alert">{error}</p>}

          <div className="flex flex-wrap gap-2">
            {next && (
              <button
                type="button"
                disabled={busy}
                onClick={() => run(() => setOrderStatus(order.id, next))}
                className={`${action} bg-ink text-white`}
              >
                {NEXT_LABEL[order.status]}
              </button>
            )}
            {deposit.required > 0 && order.status !== 'cancelled' && (
              <button
                type="button"
                disabled={busy}
                onClick={() => run(() => setDepositPaid(order.id, deposit, !deposit.paid))}
                className={`${action} border border-ink/20`}
              >
                {deposit.paid ? 'إلغاء تسجيل العربون' : 'تم دفع العربون'}
              </button>
            )}
            {order.status !== 'cancelled' && order.status !== 'delivered' &&
              (askCancel ? (
                <button
                  type="button"
                  disabled={busy}
                  onClick={() => run(() => cancelOrder(order))}
                  className={`${action} bg-red-600 text-white`}
                >
                  تأكيد الإلغاء
                </button>
              ) : (
                <button
                  type="button"
                  onClick={() => setAskCancel(true)}
                  className={`${action} border border-red-300 text-red-600`}
                >
                  إلغاء الطلبية
                </button>
              ))}
          </div>
        </div>
      )}
    </li>
  );
}

export default function Orders({ orders, loading, error }) {
  const [filter, setFilter] = useState('all');
  const visible = byStatus(orders, filter);

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap gap-2" role="group" aria-label="تصفية الطلبيات بالحالة">
        {FILTERS.map((status) => {
          const count = status === 'all' ? orders.length : byStatus(orders, status).length;
          return (
            <button
              key={status}
              type="button"
              onClick={() => setFilter(status)}
              aria-pressed={filter === status}
              className={`min-h-10 rounded-full border px-4 text-sm ${
                filter === status ? 'border-ink bg-ink text-white' : 'border-ink/20 text-ink'
              }`}
            >
              {status === 'all' ? 'الكل' : statusLabel(status)} <span className="opacity-70">{count}</span>
            </button>
          );
        })}
      </div>

      {loading && <p className="text-sm text-muted">جارٍ التحميل…</p>}
      {error && <p className="text-sm text-red-600">تعذّر تحميل الطلبيات: {error}</p>}
      {!loading && !error && !visible.length && (
        <p className="rounded-lg bg-white p-6 text-center text-sm text-muted shadow-sm">
          {orders.length ? 'لا طلبيات بهذه الحالة.' : 'لا توجد طلبيات بعد.'}
        </p>
      )}

      <ul className="space-y-2">
        {visible.map((order) => (
          <OrderCard key={order.id} order={order} />
        ))}
      </ul>
    </div>
  );
}
