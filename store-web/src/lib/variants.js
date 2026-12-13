/**
 * ألوان المنتج: لكل لون مقاساته المتوفّرة، ولكل مقاس كميته.
 *
 * ملف صِرف بلا Firebase ولا React، حتى يُختبر مباشرة (npm test).
 *
 * الشكل المحفوظ في وثيقة الموديل:
 *   variants: [{ name: 'أسود', sizes: ['38', '40'], sizeQty: { '38': 3, '40': 0 } }]
 * مقاس غير مذكور في sizeQty = كميته غير محدّدة (متوفّر دون عدّ)، و0 = نفد.
 * qty كمية اللون كله: للون بلا مقاسات، وللوثائق القديمة التي عُدّت بالألوان.
 * وحين توجد sizeQty تصير qty مجموعها (أو null إن بقي مقاس بلا عدّ).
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

/** مقاسات هذا اللون تُعدّ واحداً واحداً. */
export const countsBySize = (variant) =>
  variant.sizes?.length > 0 && Object.keys(variant.sizeQty || {}).length > 0;

/** مجموع كميات المقاسات، أو null إن بقي مقاس بلا عدّ. */
const total = (sizes, sizeQty) =>
  sizes.every((s) => Number.isInteger(sizeQty[s])) ? sizes.reduce((n, s) => n + sizeQty[s], 0) : null;

const cleanVariant = (v) => {
  const sizes = unique(
    (Array.isArray(v?.sizes) ? v.sizes : typeof v?.sizes === 'string' ? [v.sizes] : [])
      .filter((s) => typeof s === 'string')
      .flatMap(splitList),
  );
  const sizeQty = {};
  sizes.forEach((size) => {
    const qty = toQty(v?.sizeQty?.[size]);
    if (qty !== null) sizeQty[size] = qty;
  });
  const counted = Object.keys(sizeQty).length > 0;
  return {
    name: typeof v?.name === 'string' ? v.name.trim() : '',
    qty: counted ? total(sizes, sizeQty) : toQty(v?.qty),
    sizes,
    ...(counted ? { sizeQty } : {}),
  };
};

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

/** المتبقّي من هذا المقاس، أو null إن كان بلا عدّ. */
export function sizeLeft(variant, size) {
  if (countsBySize(variant)) return Number.isInteger(variant.sizeQty[size]) ? variant.sizeQty[size] : null;
  return variant.qty;
}

/** نفد هذا المقاس من هذا اللون. */
export const isSizeSoldOut = (variant, size) => {
  const left = sizeLeft(variant, size);
  return left !== null && left <= 0;
};

/** نفد هذا اللون: كل مقاساته، أو كميته إن كان يُعدّ باللون. */
export const isSoldOut = (variant) =>
  countsBySize(variant)
    ? variant.sizes.every((size) => isSizeSoldOut(variant, size))
    : variant.qty !== null && variant.qty <= 0;

/** بقيت قطع قليلة: من المقاس إن ذُكر، وإلا من اللون كله إن كان يُعدّ باللون. */
export const isLow = (variant, size) => {
  if (countsBySize(variant) && !size) return false;
  const left = size ? sizeLeft(variant, size) : variant.qty;
  return left !== null && left > 0 && left <= 3;
};

/** نفدت كل الألوان. */
export const allSoldOut = (variants) => variants.length > 0 && variants.every(isSoldOut);

/**
 * المخزون الحيّ: وثيقة لكل (موديل، لون، مقاس) فيها المتبقّي، تنقص مع كل طلبية.
 * الزبونة لا تكتب في وثيقة الموديل نفسها (قواعد الأمان تمنعها)، فالعدّ هنا.
 * لون بلا مقاسات له وثيقة واحدة بلا مقاس. اللون بلا اسم يُرمز له بـ «_».
 */
export const stockId = (lookId, color, size) =>
  `${lookId}__${encodeURIComponent(color || '_')}${size ? `__${encodeURIComponent(size)}` : ''}`;

/** وثائق المخزون التي يجب أن توجد لألوان موديل (الكميات المحدَّدة فقط). */
export function stockEntries(lookId, variants) {
  return variants.flatMap((v) => {
    if (countsBySize(v)) {
      return v.sizes
        .filter((size) => Number.isInteger(v.sizeQty[size]))
        .map((size) => ({
          id: stockId(lookId, v.name, size),
          data: { lookId, color: v.name, size, remaining: v.sizeQty[size] },
        }));
    }
    return v.qty === null
      ? []
      : [{ id: stockId(lookId, v.name), data: { lookId, color: v.name, remaining: v.qty } }];
  });
}

/**
 * المتبقّي الحيّ فوق الألوان: حيث توجد وثيقة مخزون تُعتمد، وإلا تبقى الكمية
 * المكتوبة في الموديل. [stock] خريطة {معرّف الوثيقة: المتبقّي}.
 */
export function withStock(variants, lookId, stock) {
  if (!stock || !stock.size) return variants;
  const live = (id, fallback) => {
    const left = stock.get(id);
    return Number.isInteger(left) ? Math.max(0, left) : fallback;
  };
  return variants.map((v) => {
    if (!countsBySize(v)) return { ...v, qty: live(stockId(lookId, v.name), v.qty) };
    const sizeQty = {};
    v.sizes.forEach((size) => {
      const left = live(stockId(lookId, v.name, size), v.sizeQty[size]);
      if (Number.isInteger(left)) sizeQty[size] = left;
    });
    return { ...v, sizeQty, qty: total(v.sizes, sizeQty) };
  });
}

/**
 * من أي وثائق مخزون تُؤخذ قطع سلّة (أو تُرجَع). لكل سطر وثيقة مقاسه إن وُجدت،
 * وإلا وثيقة لونه، وإلا فلا عدّ. [has] يقول هل الوثيقة موجودة.
 * يرجع سطراً لكل وثيقة بمجموع القطع.
 */
export function stockNeeds(items, has) {
  const needs = new Map();
  items.forEach((item) => {
    const bySize = item.size ? stockId(item.productId, item.color, item.size) : null;
    const byColor = stockId(item.productId, item.color);
    let id = null;
    let size = '';
    if (bySize && has(bySize)) {
      id = bySize;
      size = item.size;
    } else if (has(byColor)) {
      id = byColor;
    }
    if (!id) return;
    const found = needs.get(id) || { id, color: item.color || '', size, name: item.name, qty: 0 };
    found.qty += Number(item.qty) || 0;
    needs.set(id, found);
  });
  return [...needs.values()].filter((n) => n.qty > 0);
}

/** كل وثائق المخزون التي قد تخصّ سلّة، لقراءتها قبل stockNeeds. */
export const stockCandidates = (items) =>
  unique(
    items.flatMap((item) => [
      stockId(item.productId, item.color),
      ...(item.size ? [stockId(item.productId, item.color, item.size)] : []),
    ]),
  );

/** خيار اللون المختار، أو null. موديل بلا ألوان له خيار واحد بلا اسم. */
export const variantOf = (look, color) => {
  if (color) return look.variants.find((v) => v.name === color) || null;
  return look.variants.length === 1 && !look.variants[0].name ? look.variants[0] : null;
};

/** مقاسات اللون المختار، وقبل اختياره كل مقاسات المنتج. */
export const sizesFor = (look, color) => variantOf(look, color)?.sizes ?? look.sizes;

/**
 * المقاس بعد تغيير اللون: يبقى إن كان متوفّراً في اللون الجديد، وإلا يُختار
 * الوحيد المتوفّر أو يُفرَّغ.
 */
export function sizeAfterColor(look, color, size) {
  const variant = variantOf(look, color);
  const list = sizesFor(look, color).filter((s) => !variant || !isSizeSoldOut(variant, s));
  if (list.includes(size)) return size;
  return list.length === 1 ? list[0] : '';
}
