/**
 * مخزون الموديلات الحيّ (للوحة الإدارة): وثيقة لكل (موديل، لون) فيها الكمية
 * المتبقّية. تُنقصها الطلبيات (orders.js) وتُرجعها الإلغاءات (adminOrders.js).
 * الكمية المكتوبة في المحرّر هي المتبقّية الآن، فحفظها يضبط الوثيقة عليها.
 */
import { doc } from 'firebase/firestore';
import { stockRef } from './catalog';
import { stockEntries, stockId } from './variants';

export const stockDoc = (id) => doc(stockRef(), id);

/**
 * يكتب في [batch] وثائق مخزون الموديل (مقاساً مقاساً)، ويحذف ما لم يعد له
 * عدّ. [previous] ألوانه كما فُتح بها المحرّر.
 *
 * ما لم يغيّره صاحب المحل لا يُكتب: طلبية وصلت والمحرّر مفتوح تبقى محسوبة.
 */
export function writeStock(batch, lookId, variants, previous = []) {
  const before = new Map(stockEntries(lookId, previous).map((e) => [e.id, e.data.remaining]));
  const kept = new Set();
  stockEntries(lookId, variants).forEach((e) => {
    kept.add(e.id);
    if (before.get(e.id) !== e.data.remaining) batch.set(stockDoc(e.id), e.data);
  });
  // وثيقة اللون كله تُحذف أيضاً حين يصير العدّ بالمقاس.
  const gone = new Set([...before.keys(), ...[...previous, ...variants].map((v) => stockId(lookId, v.name))]);
  gone.forEach((id) => {
    if (!kept.has(id)) batch.delete(stockDoc(id));
  });
}
