// MOCK modunda uç noktaları dener: node --test test/
process.env.MOCK = '1';
process.env.RATE_LIMIT = '1000';

import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';

const { server } = await import('../server.js');
let base;

before(async () => {
  await new Promise((r) => server.listen(0, r));
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => server.close());

const post = (path, body) =>
  fetch(base + path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });

test('health', async () => {
  const r = await fetch(base + '/health');
  assert.equal(r.status, 200);
  assert.equal((await r.json()).mock, true);
});

test('fotoğraf analizi', async () => {
  const r = await post('/api/analyze-photo', { image: 'A'.repeat(200), mimeType: 'image/jpeg' });
  const j = await r.json();
  assert.equal(r.status, 200);
  assert.ok(j.findings.length > 0);
  assert.ok(['urgent', 'watch', 'info'].includes(j.findings[0].severity));
});

test('desteklenmeyen fotoğraf türü reddedilir', async () => {
  const r = await post('/api/analyze-photo', { image: 'A'.repeat(200), mimeType: 'image/gif' });
  assert.equal(r.status, 400);
});

test('geçersiz kod reddedilir', async () => {
  const r = await post('/api/explain-code', { code: 'X1234' });
  assert.equal(r.status, 400);
  assert.match((await r.json()).error, /Geçersiz/);
});

test('kod açıklaması', async () => {
  const r = await post('/api/explain-code', { code: 'p1234' });
  assert.equal(r.status, 200);
  assert.ok((await r.json()).title.includes('P1234'));
});

test('belirti analizi kısa metni reddeder', async () => {
  assert.equal((await post('/api/analyze-symptom', { text: 'ab' })).status, 400);
});

test('yakın servisler', async () => {
  const r = await post('/api/services', { lat: 41.0, lng: 29.0, category: 'dpf' });
  const j = await r.json();
  assert.equal(r.status, 200);
  assert.ok(j.places[0].distanceKm <= j.places[1].distanceKm);
});

test('geçersiz konum', async () => {
  assert.equal((await post('/api/services', { lat: 'x', lng: 29 })).status, 400);
});

test('bilinmeyen yol', async () => {
  assert.equal((await post('/api/yok', {})).status, 404);
});
