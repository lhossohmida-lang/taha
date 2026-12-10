/**
 * ألوان المنتج: لكل لون كميته والمقاسات المتوفّرة فيه.
 *
 * ملف صِرف بلا Firebase ولا React، حتى يُختبر مباشرة (npm test).
 *
 * الشكل المحفوظ في وثيقة الموديل:
 *   variants: [{ name: 'أسود', qty: 5, sizes: ['38', '40'] }]
 * qty = null تعني «لم تُحدَّد» (متوفّر دون عدّ). qty = 0 تعني نفد هذا اللون.
 * وثائق قديمة بلا variants تُقرأ من colors وsizes: لكل لون كل المقاسات.
 */

export const strings = (v) => (Array.isArray(v) ? v.filter((x) => typeof x === 'string' && x) : []);
export const unique = (list) => [...new Set(list.map((x) => String(x).trim()).filter(Boolean))];

const SIZE_LETTERS = /^(?:xs|s|m|l|xl|xxl|xxxl|\d?xl)$/i;
const NUMBER_SIZE = /^[\d٠-٩]{2,3}$/;

/** «46.48.50» و«38 40» و«S-M-L» مقاسات متعدّدة، أمّا «38.5» فمقاس واحد. */
function splitSizes(part) {
  const bits = part.split(/[./\\ –-]+/).filter(Boolean);
  const all = bits.length > 1 && bits.every((b) => NUMBER_SIZE.test(b) || SIZE_LETTERS.test(b));
  return all ? bits : [part];
}

/**
 * قائمة ألوان أو مقاسات كُتبت بأي فاصل: «38، 40» أو «نوار _ مارون» أو
 * «46.48.50». المسافة وحدها لا تفصل، فالاسم قد يكون كلمتين «فار ميليتار».
 */
export function splitList(text) {
  return unique(
    String(text || '')
      // نقطة ليست بين رقمين = فاصل بين لونين.
      .replace(/([^\d٠-٩\s])\./g, '$1,')
      .replace(/\.(?=[^\d٠-٩])/g, ',')
      .split(/[,،;؛_|+\r\n\t]|\s[-–]\s|\s{2,}/)
      .map((s) => s.trim())
      .flatMap(splitSizes),
  );
}

const arabicDigits = (text) => text.replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660));

/** كمية مكتوبة: عدد صحيح ≥ 0 (يقبل الأرقام العربية)، وفارغ = غير محدّدة. */
export function toQty(value) {
  if (value === null || value === undefined) return null;
  const text = arabicDigits(String(value)).replace(/\s/g, '');
  if (text === '') return null;
  const n = Number(text);
  return Number.isInteger(n) && n >= 0 ? n : null;
}

/** كُتب شيء في خانة الكمية ولا يُقرأ عدداً صحيحاً. */
export const isBadQty = (value) => String(value ?? '').trim() !== '' && toQty(value) === null;

const cleanVariant = (v) => ({
  name: typeof v?.name === 'string' ? v.name.trim() : '',
  qty: toQty(v?.qty),
  sizes: unique(
    (Array.isArray(v?.sizes) ? v.sizes : typeof v?.sizes === 'string' ? [v.sizes] : [])
      .filter((s) => typeof s === 'string')
      .flatMap(splitList),
  ),
});

const sizesUnion = (variants) => unique(variants.flatMap((v) => v.sizes));

/**
 * خيارات الألوان من وثيقة موديل.
 *
 * [figureColors] ألوان صور القوامات: لون له صورة لا يضيع حتى لو لم يُكتب بين
 * الخيارات (يأخذ مقاسات الباقي وكميّته غير محدّدة).
 */
export function variantsFrom({ variants, colors, sizes, figureColors = [] } = {}) {
  const seen = new Set();
  const listed = (Array.isArray(variants) ? variants : [])
    .map(cleanVariant)
    .filter((v) => v.name || v.sizes.length || v.qty !== null)
    .filter((v) => {
      if (seen.has(v.name)) return false;
      seen.add(v.name);
      return true;
    });

  const imageColors = unique(figureColors);
  if (listed.length) {
    const rest = sizesUnion(listed);
    imageColors
      .filter((name) => !seen.has(name))
      .forEach((name) => listed.push({ name, qty: null, sizes: rest }));
    return listed;
  }

  // وثيقة قديمة: ألوان ومقاسات منفصلة.
  const names = unique([...strings(colors).flatMap(splitList), ...imageColors]);
  const all = unique(strings(sizes).flatMap(splitList));
  if (names.length) return names.map((name) => ({ name, qty: null, sizes: all }));
  return all.length ? [{ name: '', qty: null, sizes: all }] : [];
}

/** نفد هذا اللون (كميته صفر). غير المحدّدة لا تنفد. */
export const isSoldOut = (variant) => variant.qty !== null && variant.qty <= 0;

/** بقيت قطع قليلة من هذا اللون. */
export const isLow = (variant) => variant.qty !== null && variant.qty > 0 && variant.qty <= 3;

/** نفدت كل الألوان. */
export const allSoldOut = (variants) => variants.length > 0 && variants.every(isSoldOut);

/**
 * المخزون الحيّ: وثيقة لكل (موديل، لون) فيها الكمية المتبقّية، تنقص مع كل طلبية.
 * الزبونة لا تكتب في وثيقة الموديل نفسها (قواعد الأمان تمنعها)، فالعدّ هنا.
 * اللون بلا اسم (موديل بلا ألوان) يُرمز له بـ «_».
 */
export const stockId = (lookId, color) => `${lookId}__${encodeURIComponent(color || '_')}`;

/**
 * الكمية المتبقّية فوق الألوان: حيث توجد وثيقة مخزون تُعتمد، وإلا تبقى الكمية
 * المكتوبة في الموديل. [stock] خريطة {معرّف الوثيقة: المتبقّي}.
 */
export function withStock(variants, lookId, stock) {
  if (!stock || !stock.size) return variants;
  return variants.map((v) => {
    const left = stock.get(stockId(lookId, v.name));
    return Number.isInteger(left) ? { ...v, qty: Math.max(0, left) } : v;
  });
}

/** ما تحتاجه سلّة من المخزون: سطر لكل (موديل، لون) بمجموع كمياته عبر المقاسات. */
export function stockNeeds(items) {
  const needs = new Map();
  items.forEach((item) => {
    const id = stockId(item.productId, item.color);
    const found = needs.get(id) || { id, lookId: item.productId, color: item.color || '', name: item.name, qty: 0 };
    found.qty += Number(item.qty) || 0;
    needs.set(id, found);
  });
  return [...needs.values()];
}

/** خيار اللون المختار، أو null. */
export const variantOf = (look, color) =>
  (color && look.variants.find((v) => v.name === color)) || null;

/** مقاسات اللون المختار، وقبل اختياره كل مقاسات المنتج. */
export const sizesFor = (look, color) => variantOf(look, color)?.sizes ?? look.sizes;

/** المقاس بعد تغيير اللون: يبقى إن كان متوفّراً في اللون الجديد، وإلا يُختار الوحيد أو يُفرَّغ. */
export function sizeAfterColor(look, color, size) {
  const list = sizesFor(look, color);
  if (list.includes(size)) return size;
  return list.length === 1 ? list[0] : '';
}
