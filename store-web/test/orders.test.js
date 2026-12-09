import assert from 'node:assert/strict';
import { test } from 'node:test';
import { byStatus, nextStatus, normalizeOrder, pendingCount, statusLabel, waNumber } from '../src/lib/orderView.js';

test('المسار: كل حالة إلى التي بعدها، والأخيرة والملغاة بلا تالية', () => {
  assert.equal(nextStatus('pending'), 'confirmed');
  assert.equal(nextStatus('confirmed'), 'preparing');
  assert.equal(nextStatus('preparing'), 'shipped');
  assert.equal(nextStatus('shipped'), 'delivered');
  assert.equal(nextStatus('delivered'), null);
  assert.equal(nextStatus('cancelled'), null);
  assert.equal(nextStatus('غريبة'), null);
});

test('نص الحالة كما في التطبيق، والمجهولة تبقى كما هي', () => {
  assert.equal(statusLabel('pending'), 'بانتظار التأكيد');
  assert.equal(statusLabel('cancelled'), 'ملغاة');
  assert.equal(statusLabel('x'), 'x');
});

test('رقم واتساب من رقم محلي أو دولي', () => {
  assert.equal(waNumber('0551234567'), '213551234567');
  assert.equal(waNumber('+213 551 23 45 67'), '213551234567');
  assert.equal(waNumber('00213551234567'), '213551234567');
  assert.equal(waNumber('213551234567'), '213551234567');
  assert.equal(waNumber('05-51-23-45-67'), '213551234567');
  assert.equal(waNumber(''), '');
});

test('طلبية ناقصة الحقول لا تكسر العرض', () => {
  const o = normalizeOrder('abcdef123', {});
  assert.equal(o.number, 'ABCDEF');
  assert.equal(o.status, 'pending');
  assert.deepEqual(o.items, []);
  assert.equal(o.total, 0);
  assert.equal(o.createdAt, null);
  assert.equal(o.deposit.paid, false);
});

test('طلبية كاملة', () => {
  const o = normalizeOrder('id1', {
    orderNumber: 'TB-2026-0007',
    type: 'purchase',
    status: 'confirmed',
    customer: { fullName: 'أمينة', phone: '0551234567', wilaya: 'باتنة', address: 'حي النصر', notes: 'بعد الظهر' },
    items: [{ name: 'روب', price: '4500', qty: 2, size: '44', color: 'أسود', image: 'x.jpg' }, null],
    subtotal: 9000,
    deliveryFee: 600,
    total: 9600,
    deposit: { required: 1000, status: 'paid', method: 'نقداً' },
    createdAt: { toDate: () => new Date('2026-12-09T10:00:00Z') },
  });
  assert.equal(o.number, 'TB-2026-0007');
  assert.equal(o.items.length, 1);
  assert.equal(o.items[0].price, 4500);
  assert.equal(o.items[0].color, 'أسود');
  assert.equal(o.deposit.paid, true);
  assert.equal(o.deposit.required, 1000);
  assert.equal(o.createdAt.getUTCHours(), 10);
  // تاريخ نصي (ISO) أيضاً.
  assert.equal(normalizeOrder('i', { createdAt: '2026-12-09T10:00:00Z' }).createdAt.getUTCDate(), 9);
  assert.equal(normalizeOrder('i', { createdAt: 'not a date' }).createdAt, null);
});

test('التصفية والعدّ', () => {
  const list = ['pending', 'pending', 'confirmed', 'cancelled'].map((status, i) =>
    normalizeOrder(`o${i}`, { status }),
  );
  assert.equal(pendingCount(list), 2);
  assert.equal(byStatus(list, 'all').length, 4);
  assert.equal(byStatus(list, 'confirmed').length, 1);
  assert.equal(byStatus(list, 'delivered').length, 0);
});
