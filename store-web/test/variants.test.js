import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  allSoldOut,
  isBadQty,
  isLow,
  isSoldOut,
  sizeAfterColor,
  sizesFor,
  splitList,
  toQty,
  variantOf,
  variantsFrom,
} from '../src/lib/variants.js';

const look = (variants) => ({
  variants,
  sizes: [...new Set(variants.flatMap((v) => v.sizes))],
});

test('وثيقة قديمة: لكل لون كل المقاسات وكميته غير محدّدة', () => {
  const v = variantsFrom({ colors: ['أسود', 'بنّي'], sizes: ['38', '40'] });
  assert.deepEqual(v, [
    { name: 'أسود', qty: null, sizes: ['38', '40'] },
    { name: 'بنّي', qty: null, sizes: ['38', '40'] },
  ]);
});

test('وثيقة قديمة بمقاسات بلا ألوان: خيار واحد بلا اسم', () => {
  assert.deepEqual(variantsFrom({ sizes: ['S', 'M'] }), [{ name: '', qty: null, sizes: ['S', 'M'] }]);
  assert.deepEqual(variantsFrom({}), []);
});

test('مقاسات قديمة محفوظة «46.48.50» قيمة واحدة تُفصل', () => {
  const v = variantsFrom({ colors: ['أسود'], sizes: ['46.48.50'] });
  assert.deepEqual(v[0].sizes, ['46', '48', '50']);
});

test('الخيارات الجديدة تُنظَّف: أسماء، أرقام عربية، تكرار', () => {
  const v = variantsFrom({
    variants: [
      { name: ' أسود ', qty: '٥', sizes: ['38، 40'] },
      { name: 'أسود', qty: 9, sizes: ['42'] },
      { name: 'بيج', qty: 0, sizes: [] },
      { name: '', qty: null, sizes: [] },
    ],
  });
  assert.deepEqual(v, [
    { name: 'أسود', qty: 5, sizes: ['38', '40'] },
    { name: 'بيج', qty: 0, sizes: [] },
  ]);
});

test('لون له صورة ولا خيار له: يُضاف بمقاسات الباقي', () => {
  const v = variantsFrom({
    variants: [{ name: 'أسود', qty: 2, sizes: ['38', '40'] }],
    figureColors: ['أسود', 'بنّي', ''],
  });
  assert.deepEqual(v[1], { name: 'بنّي', qty: null, sizes: ['38', '40'] });
  assert.equal(v.length, 2);
});

test('الكمية: عدد صحيح فقط', () => {
  assert.equal(toQty('12'), 12);
  assert.equal(toQty('١٢'), 12);
  assert.equal(toQty(''), null);
  assert.equal(toQty(null), null);
  assert.equal(toQty('0'), 0);
  assert.equal(toQty('-1'), null);
  assert.equal(toQty('2.5'), null);
  assert.equal(isBadQty('abc'), true);
  assert.equal(isBadQty('-3'), true);
  assert.equal(isBadQty(''), false);
  assert.equal(isBadQty('7'), false);
});

test('النفاد: الصفر ينفد، وغير المحدّد لا ينفد', () => {
  assert.equal(isSoldOut({ qty: 0 }), true);
  assert.equal(isSoldOut({ qty: null }), false);
  assert.equal(isSoldOut({ qty: 4 }), false);
  assert.equal(isLow({ qty: 2 }), true);
  assert.equal(isLow({ qty: 0 }), false);
  assert.equal(isLow({ qty: 10 }), false);
  assert.equal(allSoldOut([{ qty: 0 }, { qty: 0 }]), true);
  assert.equal(allSoldOut([{ qty: 0 }, { qty: null }]), false);
  assert.equal(allSoldOut([]), false);
});

test('مقاسات اللون المختار، وقبل الاختيار كل المقاسات', () => {
  const l = look([
    { name: 'أسود', qty: 3, sizes: ['38', '40'] },
    { name: 'بيج', qty: 1, sizes: ['42'] },
  ]);
  assert.deepEqual(sizesFor(l, ''), ['38', '40', '42']);
  assert.deepEqual(sizesFor(l, 'بيج'), ['42']);
  assert.equal(variantOf(l, 'أسود').qty, 3);
  assert.equal(variantOf(l, 'غير موجود'), null);
});

test('تغيير اللون: المقاس يبقى إن توفّر، وإلا الوحيد أو فارغ', () => {
  const l = look([
    { name: 'أسود', qty: 3, sizes: ['38', '40'] },
    { name: 'بيج', qty: 1, sizes: ['42'] },
    { name: 'رمادي', qty: 1, sizes: ['38', '42'] },
    { name: 'فضي', qty: 1, sizes: [] },
  ]);
  assert.equal(sizeAfterColor(l, 'رمادي', '38'), '38');
  assert.equal(sizeAfterColor(l, 'بيج', '38'), '42');
  assert.equal(sizeAfterColor(l, 'رمادي', '40'), '');
  // لون بلا مقاسات: لا مقاس يُطلب.
  assert.equal(sizeAfterColor(l, 'فضي', '38'), '');
});

test('splitList كما كانت', () => {
  assert.deepEqual(splitList('38، 40'), ['38', '40']);
  assert.deepEqual(splitList('فار ميليتار _ نوار'), ['فار ميليتار', 'نوار']);
  assert.deepEqual(splitList('38.5'), ['38.5']);
});

// ── المخزون الحيّ ─────────────────────────────────────────────────────────

import { stockId, stockNeeds, withStock } from '../src/lib/variants.js';

test('معرّف وثيقة المخزون ثابت ولا يحوي مائلة', () => {
  assert.equal(stockId('abc', 'أسود'), `abc__${encodeURIComponent('أسود')}`);
  assert.ok(!stockId('abc', 'أسود/رمادي').includes('/'));
  assert.equal(stockId('abc', ''), 'abc___');
});

test('الكمية المتبقّية الحيّة تغلب المكتوبة، وغيرها يبقى', () => {
  const variants = [
    { name: 'أسود', qty: 5, sizes: ['38'] },
    { name: 'بنّي', qty: 3, sizes: ['40'] },
    { name: 'رمادي', qty: null, sizes: ['42'] },
  ];
  const stock = new Map([[stockId('x', 'أسود'), 0], [stockId('x', 'رمادي'), 4]]);
  const merged = withStock(variants, 'x', stock);
  assert.deepEqual(merged.map((v) => v.qty), [0, 3, 4]);
  assert.equal(withStock(variants, 'x', new Map()), variants);
  assert.equal(withStock(variants, 'x', null), variants);
});

test('احتياج السلة: سطر لكل (موديل، لون) بمجموع المقاسات', () => {
  const needs = stockNeeds([
    { productId: 'a', name: 'معطف', color: 'أسود', size: '38', qty: 1 },
    { productId: 'a', name: 'معطف', color: 'أسود', size: '40', qty: 2 },
    { productId: 'a', name: 'معطف', color: 'بنّي', size: '40', qty: 1 },
    { productId: 'b', name: 'روب', color: '', size: '', qty: 3 },
  ]);
  assert.equal(needs.length, 3);
  assert.equal(needs.find((n) => n.id === stockId('a', 'أسود')).qty, 3);
  assert.equal(needs.find((n) => n.id === stockId('b', '')).qty, 3);
});
