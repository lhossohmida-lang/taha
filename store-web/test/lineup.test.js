import assert from 'node:assert/strict';
import { test } from 'node:test';
import { buildLineup, stageFor } from '../src/lib/lineup.js';

const fig = (url, extra = {}) => ({ url, w: 1, h: 2, color: '', anim: false, hide: false, ...extra });
const urls = (list) => list.map((f) => f.url);

test('موديل صوره «صور عرض» فقط يظهر في الواجهة بأول صورة', () => {
  assert.deepEqual(urls(stageFor([], ['a.jpg', 'b.jpg'], undefined)), ['a.jpg']);
});

test('القوامات تظهر إلا ما أُخفي، وصور العرض لا تُضاف وحدها', () => {
  const figures = [fig('1'), fig('2', { hide: true })];
  assert.deepEqual(urls(stageFor(figures, ['a.jpg'], undefined)), ['1']);
});

test('ما يختاره صاحب المحل من صور العرض يظهر، والمحذوفة تُهمَل', () => {
  const out = stageFor([fig('1')], ['a.jpg', 'b.jpg'], ['b.jpg', 'gone.jpg']);
  assert.deepEqual(urls(out), ['1', 'b.jpg']);
  assert.equal(out[1].photo, true);
});

test('اختيار «لا شيء» يُحترم: الموديل خارج الواجهة', () => {
  assert.deepEqual(stageFor([], ['a.jpg'], []), []);
  assert.deepEqual(buildLineup([{ id: 'x', figures: [], stage: [], pieces: [] }]).slots, []);
});

test('الواجهة تُبنى من الصور المختارة لا من القوامات كلها', () => {
  const look = { id: 'x', name: 'م', price: 1, pieces: [], figures: [fig('1')], stage: [fig('p', { photo: true })] };
  assert.equal(buildLineup([look]).slots[0].figure.url, 'p');
});
