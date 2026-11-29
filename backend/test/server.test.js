// MOCK modunda uç noktaları dener: node --test test/
process.env.MOCK = '1';
process.env.RATE_LIMIT = '1000';

import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';

const { server, TtlCache } = await import('../server.js');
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

test('servis listesi pahalı alanları içermez, id taşır', async () => {
  const j = await (await post('/api/services', { lat: 41.0, lng: 29.0 })).json();
  assert.ok(j.places[0].id);
  assert.equal(j.places[0].phone, undefined);
});

test('aynı bölgede ikinci arama önbellekten gelir', async () => {
  const before = (await (await fetch(base + '/health')).json()).cache.places;
  await post('/api/services', { lat: 40.5, lng: 30.0, category: 'turbo' });
  await post('/api/services', { lat: 40.5011, lng: 30.0012, category: 'turbo' });
  const after = (await (await fetch(base + '/health')).json()).cache.places;
  assert.equal(after - before, 1);
});

test('servis detayı telefon ve açık/kapalı döner', async () => {
  const j = await (await post('/api/service-details', { id: 'ornek_servis_dpf_0001' })).json();
  assert.equal(j.phone, '0212 000 00 00');
  assert.equal(j.openNow, true);
});

test('geçersiz servis id reddedilir', async () => {
  assert.equal((await post('/api/service-details', { id: '../x' })).status, 400);
});

test('varsayılan model Haiku', async () => {
  const j = await (await fetch(base + '/health')).json();
  assert.match(j.model, /haiku/);
});

test('TtlCache: süresi dolan kayıt silinir, kapasite aşılınca en eski gider', async () => {
  const c = new TtlCache(2, 20);
  c.set('a', 1); c.set('b', 2); c.set('c', 3);
  assert.equal(c.get('a'), undefined);
  assert.equal(c.get('c'), 3);
  await new Promise((r) => setTimeout(r, 30));
  assert.equal(c.get('c'), undefined);
});

test('geçersiz konum', async () => {
  assert.equal((await post('/api/services', { lat: 'x', lng: 29 })).status, 400);
});

test('bilinmeyen yol', async () => {
  assert.equal((await post('/api/yok', {})).status, 404);
});
