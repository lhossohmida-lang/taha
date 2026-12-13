/**
 * طلبيات المتجر كما تُعرض في لوحة الإدارة. ملف صِرف بلا Firebase ولا React.
 *
 * الطلبيات تكتبها الزبونات في publicOrders/{storeId}/orders، وتقرؤها لوحة
 * الإدارة وتطبيق المحل. حالاتها ونصوصها نفسها في التطبيق.
 */

/** المسار الطبيعي للطلبية. */
export const STATUS_FLOW = ['pending', 'confirmed', 'preparing', 'shipped', 'delivered'];

export const STATUS_LABEL = {
  pending: 'بانتظار التأكيد',
  confirmed: 'مؤكَّدة',
  preparing: 'قيد التحضير',
  shipped: 'أُرسلت',
  delivered: 'سُلّمت',
  cancelled: 'ملغاة',
};

/** نص زر الانتقال إلى الحالة التالية، بحسب الحالة الحالية. */
export const NEXT_LABEL = {
  pending: 'تأكيد الطلبية',
  confirmed: 'بدء التحضير',
  preparing: 'تم الإرسال',
  shipped: 'تم التسليم',
};

export const statusLabel = (status) => STATUS_LABEL[status] || status;

/** الحالة التالية في المسار، أو null إن كانت الأخيرة أو ملغاة. */
export function nextStatus(status) {
  const i = STATUS_FLOW.indexOf(status);
  return i < 0 || i === STATUS_FLOW.length - 1 ? null : STATUS_FLOW[i + 1];
}

/** رقم هاتف جزائري كما يكتبه الزبون → صيغة wa.me الدولية بلا +. */
export function waNumber(phone) {
  const digits = String(phone || '').replace(/\D/g, '');
  if (digits.startsWith('00')) return digits.slice(2);
  if (digits.startsWith('213')) return digits;
  if (digits.startsWith('0')) return `213${digits.slice(1)}`;
  return digits;
}

const number = (v) => {
  const n = Number(v);
  return Number.isFinite(n) ? n : 0;
};

/** Timestamp من Firestore أو نص ISO أو Date → Date، وإلا null. */
function toDate(raw) {
  if (!raw) return null;
  const date = typeof raw.toDate === 'function' ? raw.toDate() : new Date(raw);
  return Number.isNaN(date.getTime()) ? null : date;
}

export function normalizeOrder(id, d = {}) {
  const customer = d.customer || {};
  const deposit = d.deposit || {};
  return {
    id,
    number: d.orderNumber || id.slice(0, 6).toUpperCase(),
    inquiry: d.type === 'inquiry',
    status: d.status || 'pending',
    customer: {
      fullName: customer.fullName || '',
      phone: customer.phone || '',
      wilaya: customer.wilaya || '',
      address: customer.address || '',
      notes: customer.notes || '',
      delivery: customer.delivery || '',
    },
    items: (Array.isArray(d.items) ? d.items : [])
      .filter((i) => i && typeof i === 'object')
      .map((i) => ({
        productId: i.productId || '',
        name: i.name || '',
        price: number(i.price),
        qty: number(i.qty) || 1,
        size: i.size || '',
        color: i.color || '',
        image: i.image || '',
      })),
    subtotal: number(d.subtotal),
    deliveryFee: number(d.deliveryFee),
    total: number(d.total),
    deposit: {
      required: number(deposit.required),
      paid: deposit.status === 'paid',
      method: deposit.method || '',
    },
    // أُنقص مخزون ألوانها عند الطلب، وهل أُرجع بعد (الإلغاء يُرجعه مرة واحدة).
    stockDeducted: d.stockDeducted === true,
    stockRestored: d.stockRestored === true,
    createdAt: toDate(d.createdAt),
  };
}

/** عدد الطلبيات بانتظار التأكيد. */
export const pendingCount = (orders) => orders.filter((o) => o.status === 'pending').length;

/** الطلبيات بحسب الحالة المختارة ('all' = الكل). */
export const byStatus = (orders, status) =>
  status === 'all' ? orders : orders.filter((o) => o.status === status);
