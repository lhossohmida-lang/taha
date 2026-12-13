/**
 * أسعار التوصيل من منصة شركة التوصيل (ECOTRACK). ملف صِرف بلا Firebase ولا React.
 *
 * تُجلب من لوحة الإدارة بـ token صاحب المحل، وتُحفظ الأسعار وحدها (بلا token)
 * في webStore/{storeId}/meta/delivery، فيقرؤها المتجر حين تختار الزبونة ولايتها.
 */
import { WILAYAS } from './wilayas.js';

export const DEFAULT_DELIVERY_URL = 'https://khotwaexpress.ecotrack.dz';

export const DELIVERY_LABEL = { home: 'للمنزل', desk: 'لمكتب التوصيل' };

/**
 * عنوان المنصة كما يكتبه صاحب المحل → أصل https فقط، أو null. الـ token يُرسَل
 * إلى هذا العنوان، فلا نقبل غير https.
 */
export function platformOrigin(text) {
  const typed = String(text || '').trim();
  if (!typed) return null;
  try {
    const url = new URL(/^[a-z]+:\/\//i.test(typed) ? typed : `https://${typed}`);
    return url.protocol === 'https:' && url.hostname.includes('.') ? url.origin : null;
  } catch {
    return null;
  }
}

const money = (v) => {
  const n = Number(v);
  return Number.isFinite(n) && n > 0 ? Math.round(n) : null;
};

/**
 * ردّ GET /api/v1/get/fees → {'16': {home: 450, desk: 300}, …}.
 * سعر 0 = الخدمة غير متوفّرة هناك (مثل مكتب غير موجود).
 */
export function parseFees(body) {
  const fees = {};
  (Array.isArray(body?.livraison) ? body.livraison : []).forEach((row) => {
    const code = Number(row?.wilaya_id);
    if (!Number.isInteger(code) || code < 1 || code > WILAYAS.length) return;
    const home = money(row.tarif);
    const desk = money(row.tarif_stopdesk);
    if (home === null && desk === null) return;
    fees[String(code)] = { ...(home !== null ? { home } : {}), ...(desk !== null ? { desk } : {}) };
  });
  return fees;
}

/** خيارات التوصيل لولاية باسمها: [{type:'home', fee}, {type:'desk', fee}]. */
export function deliveryOptions(fees, wilaya) {
  const code = WILAYAS.indexOf(wilaya) + 1;
  const row = code > 0 ? fees?.[String(code)] : null;
  if (!row) return [];
  return ['home', 'desk'].filter((type) => row[type] > 0).map((type) => ({ type, fee: row[type] }));
}

/** الخيار المعتمد: ما اختارته الزبونة إن كان متوفّراً، وإلا الأول. null بلا أسعار. */
export function chosenDelivery(fees, wilaya, type) {
  const options = deliveryOptions(fees, wilaya);
  return options.find((o) => o.type === type) || options[0] || null;
}

/** نسبة الخصم المقرّبة، أو 0 إن لم يكن هناك تخفيض حقيقي. */
export function discountPercent(price, oldPrice) {
  const now = Number(price) || 0;
  const before = Number(oldPrice) || 0;
  return now > 0 && before > now ? Math.max(1, Math.round((1 - now / before) * 100)) : 0;
}
