import assert from 'node:assert/strict';
import { test } from 'node:test';
import { chosenDelivery, deliveryOptions, parseFees, platformOrigin } from '../src/lib/delivery.js';

// الشكل كما في توثيق ECOTRACK: الأسعار نصوص، و0 = غير متوفّر.
const body = {
  livraison: [
    { wilaya_id: 1, tarif: '1300', tarif_stopdesk: '900' },
    { wilaya_id: 12, tarif: '900', tarif_stopdesk: '0' },
    { wilaya_id: 16, tarif: '450', tarif_stopdesk: '300' },
    { wilaya_id: 99, tarif: '100', tarif_stopdesk: '50' },
  ],
  retour: [{ wilaya_id: 1, tarif: '9999' }],
};

test('الأسعار تُقرأ من «livraison» وحدها، بأرقام الولايات', () => {
  assert.deepEqual(parseFees(body), {
    1: { home: 1300, desk: 900 },
    12: { home: 900 },
    16: { home: 450, desk: 300 },
  });
  assert.deepEqual(parseFees({}), {});
  assert.deepEqual(parseFees(null), {});
});

test('خيارات الولاية باسمها، والمكتب غير المتوفّر لا يظهر', () => {
  const fees = parseFees(body);
  assert.deepEqual(deliveryOptions(fees, 'الجزائر'), [
    { type: 'home', fee: 450 },
    { type: 'desk', fee: 300 },
  ]);
  assert.deepEqual(deliveryOptions(fees, 'تبسة'), [{ type: 'home', fee: 900 }]);
  assert.deepEqual(deliveryOptions(fees, 'وهران'), []);
  assert.deepEqual(deliveryOptions(fees, ''), []);
});

test('اختيار الزبونة يبقى إن توفّر، وإلا الأول', () => {
  const fees = parseFees(body);
  assert.equal(chosenDelivery(fees, 'الجزائر', 'desk').fee, 300);
  assert.equal(chosenDelivery(fees, 'تبسة', 'desk').fee, 900);
  assert.equal(chosenDelivery(fees, 'وهران', 'home'), null);
});

test('عنوان المنصة: https فقط', () => {
  assert.equal(platformOrigin('khotwaexpress.ecotrack.dz/'), 'https://khotwaexpress.ecotrack.dz');
  assert.equal(platformOrigin(' https://x.ecotrack.dz/api/v1 '), 'https://x.ecotrack.dz');
  assert.equal(platformOrigin('http://x.ecotrack.dz'), null);
  assert.equal(platformOrigin('nonsense'), null);
  assert.equal(platformOrigin(''), null);
});
