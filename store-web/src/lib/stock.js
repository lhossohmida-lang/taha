/**
 * مخزون الموديلات الحيّ (للوحة الإدارة): وثيقة لكل (موديل، لون) فيها الكمية
 * المتبقّية. تُنقصها الطلبيات (orders.js) وتُرجعها الإلغاءات (adminOrders.js).
 * الكمية المكتوبة في المحرّر هي المتبقّية الآن، فحفظها يضبط الوثيقة عليها.
 */
import { doc } from 'firebase/firestore';
import { stockRef } from './catalog';
import { stockId } from './variants';

export const stockDoc = (lookId, color) => doc(stockRef(), stockId(lookId, color));

/**
 * يكتب في [batch] وثائق مخزون ألوان الموديل (الكميات المحدَّدة فقط)، ويحذف
 * وثائق الألوان التي حُذفت أو لم تعد لها كمية. [previous] ألوانه قبل الحفظ.
 */
export function writeStock(batch, lookId, variants, previous = []) {
  const kept = new Set();
  variants.forEach((v) => {
    if (v.qty === null || v.qty === undefined) return;
    kept.add(stockId(lookId, v.name));
    batch.set(stockDoc(lookId, v.name), { lookId, color: v.name, remaining: v.qty });
  });
  previous.forEach((v) => {
    if (!kept.has(stockId(lookId, v.name))) batch.delete(stockDoc(lookId, v.name));
  });
}
