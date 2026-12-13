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

// ── المخزون الحيّ وكمية كل مقاس ───────────────────────────────────────────

import {
  countsBySize,
  isSizeSoldOut,
  sizeLeft,
  stockCandidates,
  stockEntries,
  stockId,
  stockNeeds,
  withStock,
} from '../src/lib/variants.js';

const perSize = () =>
  variantsFrom({ variants: [{ name: 'أسود', sizes: ['38', '40', '42'], sizeQty: { 38: 3, 40: 0, 42: 1 } }] })[0];

test('كمية لكل مقاس: اللون مجموعها، والمقاس الصفر نافد وحده', () => {
  const v = perSize();
  assert.equal(countsBySize(v), true);
  assert.equal(v.qty, 4);
  assert.equal(sizeLeft(v, '38'), 3);
  assert.equal(isSizeSoldOut(v, '40'), true);
  assert.equal(isSizeSoldOut(v, '42'), false);
  assert.equal(isSoldOut(v), false);
  assert.equal(isLow(v, '42'), true);
  assert.equal(isLow(v), false);
});

test('نفد اللون حين تنفد كل مقاساته، ومقاس بلا عدّ يبقيه متوفّراً', () => {
  const gone = variantsFrom({ variants: [{ name: 'أ', sizes: ['38', '40'], sizeQty: { 38: 0, 40: 0 } }] })[0];
  assert.equal(isSoldOut(gone), true);
  const open = variantsFrom({ variants: [{ name: 'أ', sizes: ['38', '40'], sizeQty: { 38: 0 } }] })[0];
  assert.equal(isSoldOut(open), false);
  assert.equal(open.qty, null);
  assert.equal(sizeLeft(open, '40'), null);
});

test('الكمية القديمة على مستوى اللون تبقى تعمل', () => {
  const v = variantsFrom({ variants: [{ name: 'أ', sizes: ['38'], qty: 0 }] })[0];
  assert.equal(countsBySize(v), false);
  assert.equal(isSoldOut(v), true);
  assert.equal(isSizeSoldOut(v, '38'), true);
});

test('المقاس النافد لا يبقى مختاراً بعد تغيير اللون', () => {
  const look = { sizes: ['38', '40', '42'], variants: [perSize()] };
  assert.equal(sizeAfterColor(look, 'أسود', '40'), '');
  assert.equal(sizeAfterColor(look, 'أسود', '38'), '38');
});

test('معرّف وثيقة المخزون ثابت ولا يحوي مائلة', () => {
  assert.equal(stockId('abc', 'أسود'), `abc__${encodeURIComponent('أسود')}`);
  assert.equal(stockId('abc', 'أسود', '38'), `abc__${encodeURIComponent('أسود')}__38`);
  assert.ok(!stockId('abc', 'أسود/رمادي', '38/40').includes('/'));
  assert.equal(stockId('abc', ''), 'abc___');
});

test('وثائق المخزون: مقاس لكل وثيقة، واللون بلا مقاسات وثيقة واحدة', () => {
  const entries = stockEntries('x', [
    perSize(),
    { name: 'بنّي', sizes: [], sizeQty: {}, qty: 5 },
    { name: 'رمادي', sizes: ['38'], sizeQty: {}, qty: null },
  ]);
  assert.deepEqual(entries.map((e) => e.data.remaining), [3, 0, 1, 5]);
  assert.equal(entries[0].data.size, '38');
  assert.ok(!('size' in entries[3].data));
});

test('المتبقّي الحيّ يغلب المكتوب لكل مقاس', () => {
  const stock = new Map([[stockId('x', 'أسود', '38'), 0], [stockId('x', 'أسود', '42'), 9]]);
  const [v] = withStock([perSize()], 'x', stock);
  assert.deepEqual(v.sizeQty, { 38: 0, 40: 0, 42: 9 });
  assert.equal(v.qty, 9);
});

test('احتياج السلة: وثيقة المقاس أولاً، وإلا وثيقة اللون مجموعةً، وإلا لا شيء', () => {
  const items = [
    { productId: 'a', name: 'معطف', color: 'أسود', size: '38', qty: 1 },
    { productId: 'a', name: 'معطف', color: 'أسود', size: '38', qty: 2 },
    { productId: 'b', name: 'روب', color: 'بنّي', size: '38', qty: 1 },
    { productId: 'b', name: 'روب', color: 'بنّي', size: '40', qty: 1 },
    { productId: 'c', name: 'حر', color: '', size: '', qty: 1 },
  ];
  const have = new Set([stockId('a', 'أسود', '38'), stockId('b', 'بنّي')]);
  const needs = stockNeeds(items, (id) => have.has(id));
  assert.equal(needs.length, 2);
  assert.deepEqual(needs.map((n) => [n.qty, n.size]), [[3, '38'], [2, '']]);
  assert.ok(stockCandidates(items).includes(stockId('a', 'أسود', '38')));
  assert.ok(stockCandidates(items).includes(stockId('c', '')));
});
