/**
 * معلومات الزبونة للطلبيات: تُكتب مرة واحدة وتُحفظ على جهازها فقط
 * (localStorage)، فلا تعيد كتابتها مع كل منتج. لا تُرسل إلى أي مكان إلا مع
 * الطلبية نفسها.
 */
import { WILAYAS, isValidAlgerianPhone } from './wilayas';

const KEY = 'taha_customer_v1';

export const EMPTY_CUSTOMER = { fullName: '', phone: '', wilaya: '', address: '' };

/** الأخطاء حسب الحقل؛ كائن فارغ = المعلومات صالحة. */
export function validateCustomer(c) {
  const errors = {};
  if (c.fullName.trim().length < 2) errors.fullName = 'الرجاء كتابة الاسم الكامل';
  if (!isValidAlgerianPhone(c.phone)) {
    errors.phone = 'رقم غير صالح — الصيغة: 0XXXXXXXXX (يبدأ بـ 05 أو 06 أو 07)';
  }
  if (!c.wilaya) errors.wilaya = 'اختاري الولاية';
  if (c.address.trim().length < 3) errors.address = 'الرجاء كتابة البلدية أو العنوان';
  return errors;
}

/** المعلومات المحفوظة إن كانت كاملة وصالحة، وإلا null. */
export function loadCustomer() {
  try {
    const raw = JSON.parse(localStorage.getItem(KEY) || 'null');
    if (!raw || typeof raw !== 'object') return null;
    const c = Object.fromEntries(
      Object.keys(EMPTY_CUSTOMER).map((k) => [k, typeof raw[k] === 'string' ? raw[k] : '']),
    );
    if (!WILAYAS.includes(c.wilaya)) return null;
    return Object.keys(validateCustomer(c)).length ? null : c;
  } catch {
    return null;
  }
}

export function saveCustomer(c) {
  try {
    const clean = Object.fromEntries(
      Object.keys(EMPTY_CUSTOMER).map((k) => [k, String(c[k] || '').trim()]),
    );
    localStorage.setItem(KEY, JSON.stringify(clean));
  } catch {
    /* التخزين محظور: تكتبها الزبونة من جديد في المرة القادمة */
  }
}
