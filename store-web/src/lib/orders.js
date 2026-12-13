/**
 * إنشاء الطلبيات.
 *
 * أمان: لا نجمع ولا نخزّن أي بيانات دفع (بطاقات، حسابات بنكية). العربون
 * يُنسَّق هاتفياً/واتساب ويُسجَّل يدوياً من لوحة الطلبات في التطبيق.
 */
import {
  collection,
  doc,
  runTransaction,
  serverTimestamp,
  setDoc,
} from 'firebase/firestore';
import { db, STORE_ID } from '../firebase';
import { stockRef } from './catalog';
import { DELIVERY_LABEL } from './delivery';
import { stockCandidates, stockNeeds } from './variants';

/**
 * يولّد رقم طلبية تسلسلياً عبر عدّاد داخل transaction.
 *
 * العدّاد في publicOrders/{storeId}/meta/counter لأن الزبونة غير مسجّلة الدخول
 * ولا تستطيع الكتابة في stores/** الخاصة. قواعد Firestore تسمح بزيادة العدّاد
 * بواحد فقط لا أكثر.
 *
 * إن فشل العدّاد لأي سبب نرجع إلى رقم مرجعي عشوائي حتى لا نمنع الزبونة من
 * إتمام طلبها.
 */
async function nextOrderNumber() {
  const year = new Date().getFullYear();
  const counterRef = doc(db, 'publicOrders', STORE_ID, 'meta', 'counter');

  try {
    const value = await runTransaction(db, async (tx) => {
      const snap = await tx.get(counterRef);
      if (!snap.exists()) {
        tx.set(counterRef, { year, value: 1 });
        return 1;
      }
      const data = snap.data();
      const next = (data.year === year ? Number(data.value || 0) : 0) + 1;
      tx.update(counterRef, { year, value: next });
      return next;
    });
    return `TB-${year}-${String(value).padStart(4, '0')}`;
  } catch (err) {
    console.warn('order counter failed, using fallback reference', err);
    const random = Math.random().toString(36).slice(2, 7).toUpperCase();
    return `TB-${year}-${random}`;
  }
}

/** رسالة نفاد: بما بقي إن بقي شيء. */
function shortage(need, left) {
  const what = [need.color && `«${need.color}»`, need.size && `مقاس ${need.size}`].filter(Boolean).join(' ');
  const of = what ? `${what} من «${need.name}»` : `«${need.name}»`;
  return left <= 0
    ? `نفد ${of}، اختاري غيره`
    : `لم يبقَ من ${of} إلا ${left} ${left === 1 ? 'قطعة' : 'قطع'}، خفّضي الكمية`;
}

/**
 * يكتب الطلبية ويُنقص مخزون ألوانها ومقاساتها معاً. لا وثيقة مخزون = كمية غير
 * محدَّدة، لا عدّ.
 * @returns {Promise<boolean>} هل أُنقص شيء من المخزون.
 */
async function createWithStock(orderRef, payload, items) {
  const ids = stockCandidates(items);
  return runTransaction(db, async (tx) => {
    const snaps = await Promise.all(ids.map((id) => tx.get(doc(stockRef(), id))));
    const left = new Map();
    ids.forEach((id, i) => {
      if (snaps[i].exists()) left.set(id, Number(snaps[i].data().remaining));
    });
    const needs = stockNeeds(items, (id) => left.has(id));
    needs.forEach((need) => {
      const have = left.get(need.id);
      if (!Number.isFinite(have) || have < need.qty) throw new Error(shortage(need, have));
    });
    needs.forEach((need) => {
      tx.update(doc(stockRef(), need.id), { remaining: left.get(need.id) - need.qty, lastOrder: orderRef.id });
    });
    tx.set(orderRef, needs.length ? { ...payload, stockDeducted: true } : payload);
    return needs.length > 0;
  });
}

/**
 * ينشئ طلبية بحالة pending.
 * @returns {Promise<{id: string, orderNumber: string}>}
 */
export async function createOrder({ customer, items, type = 'purchase', depositRequired = 0, delivery = null }) {
  if (!STORE_ID) throw new Error('المتجر غير مُعدّ بشكل صحيح');
  if (!items?.length) throw new Error('السلة فارغة');

  const orderNumber = await nextOrderNumber();
  const subtotal = items.reduce((sum, i) => sum + Number(i.price) * Number(i.qty), 0);

  // الاستفسار بلا توصيل محسوب.
  const deliveryFee = type === 'purchase' && delivery ? Number(delivery.fee) || 0 : 0;

  const payload = {
    orderNumber,
    type,
    customer: {
      fullName: customer.fullName.trim(),
      phone: customer.phone.replace(/\s|-/g, ''),
      wilaya: customer.wilaya,
      address: (customer.address || '').trim(),
      ...(customer.notes?.trim() ? { notes: customer.notes.trim() } : {}),
      ...(deliveryFee ? { delivery: delivery.type } : {}),
    },
    items: items.map((i) => ({
      productId: i.productId,
      name: i.name,
      price: Number(i.price),
      qty: Number(i.qty),
      size: i.size || '',
      color: i.color || '',
      image: i.image || '',
    })),
    subtotal,
    ...(deliveryFee ? { deliveryFee } : {}),
    total: subtotal + deliveryFee,
    deposit: { required: Number(depositRequired) || 0, status: 'unpaid' },
    status: 'pending',
    statusHistory: [{ status: 'pending', at: new Date().toISOString(), by: 'المتجر الإلكتروني' }],
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };

  const ref = doc(collection(db, 'publicOrders', STORE_ID, 'orders'));

  // الاستفسار لا يحجز قطعاً. أما الشراء فيُنقص المخزون مع إنشاء الطلبية في عملية
  // واحدة: إن نفد لون بين فتح الصفحة والإرسال تفشل العملية كلها برسالة واضحة.
  if (type === 'purchase') {
    const held = await createWithStock(ref, payload, items);
    return { id: ref.id, orderNumber, stockDeducted: held };
  }

  await setDoc(ref, payload);
  return { id: ref.id, orderNumber };
}

/** رسالة واتساب جاهزة تحوي رقم الطلبية. */
export function whatsappMessage({ orderNumber, customer, items, total, type, delivery }) {
  const lines = [
    `السلام عليكم، طلبيتي رقم ${orderNumber}`,
    `الاسم: ${customer.fullName}`,
    `الولاية: ${customer.wilaya}`,
    '',
    type === 'inquiry' ? 'نوع الطلب: استفسار' : 'المنتجات:',
    ...items.map(
      (i) =>
        `• ${i.name}${i.size ? ` — مقاس ${i.size}` : ''}${i.color ? ` — ${i.color}` : ''} × ${i.qty}`,
    ),
    '',
    ...(type !== 'inquiry' && delivery
      ? [`التوصيل ${DELIVERY_LABEL[delivery.type]}: ${delivery.fee} د.ج`]
      : []),
    `المجموع: ${total} د.ج`,
  ];
  return lines.join('\n');
}

export function whatsappLink(number, message) {
  return `https://wa.me/${number}?text=${encodeURIComponent(message)}`;
}
