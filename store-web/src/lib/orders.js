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

/**
 * ينشئ طلبية بحالة pending.
 * @returns {Promise<{id: string, orderNumber: string}>}
 */
export async function createOrder({ customer, items, type = 'purchase', depositRequired = 0 }) {
  if (!STORE_ID) throw new Error('المتجر غير مُعدّ بشكل صحيح');
  if (!items?.length) throw new Error('السلة فارغة');

  const orderNumber = await nextOrderNumber();
  const subtotal = items.reduce((sum, i) => sum + Number(i.price) * Number(i.qty), 0);

  const payload = {
    orderNumber,
    type,
    customer: {
      fullName: customer.fullName.trim(),
      phone: customer.phone.replace(/\s|-/g, ''),
      wilaya: customer.wilaya,
      address: (customer.address || '').trim(),
      ...(customer.notes?.trim() ? { notes: customer.notes.trim() } : {}),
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
    total: subtotal,
    deposit: { required: Number(depositRequired) || 0, status: 'unpaid' },
    status: 'pending',
    statusHistory: [{ status: 'pending', at: new Date().toISOString(), by: 'المتجر الإلكتروني' }],
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };

  const ref = doc(collection(db, 'publicOrders', STORE_ID, 'orders'));
  await setDoc(ref, payload);

  return { id: ref.id, orderNumber };
}

/** رسالة واتساب جاهزة تحوي رقم الطلبية. */
export function whatsappMessage({ orderNumber, customer, items, total, type }) {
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
    `المجموع: ${total} د.ج`,
  ];
  return lines.join('\n');
}

export function whatsappLink(number, message) {
  return `https://wa.me/${number}?text=${encodeURIComponent(message)}`;
}
