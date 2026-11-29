// MOCK modunda uç noktaları dener: node --test test/
process.env.MOCK = '1';
process.env.RATE_LIMIT = '1000';
process.env.DB_PATH = ':memory:';
process.env.ADMIN_PASSWORD = 'test-sifresi-123';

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

// ------------------------------------------------------------------ kayıtlar ve panel

const admin = (path, { method = 'GET', body, cookie, header = true } = {}) =>
  fetch(base + '/admin/api/' + path, {
    method,
    headers: { 'Content-Type': 'application/json', ...(header ? { 'X-Admin': '1' } : {}), ...(cookie ? { Cookie: cookie } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });

async function login() {
  const r = await admin('login', { method: 'POST', body: { password: 'test-sifresi-123' } });
  assert.equal(r.status, 200);
  const c = r.headers.get('set-cookie');
  assert.match(c, /HttpOnly/);
  assert.match(c, /SameSite=Strict/);
  return c.split(';')[0];
}

test('olaylar kaydedilir, geçersizler atlanır', async () => {
  const r = await post('/api/events', {
    device: 'test-cihaz-0001', platform: 'android',
    events: [{ type: 'app_open' }, { type: 'code_lookup', code: 'p0420' }, { type: 'kotu_tip' }],
  });
  assert.equal((await r.json()).saved, 2);
});

test('geri bildirim: boş olan reddedilir, dolu olan kaydedilir', async () => {
  assert.equal((await post('/api/feedback', { kind: 'code' })).status, 400);
  const r = await post('/api/feedback', { kind: 'code', code: 'P0420', helpful: false, comment: 'Sorun lambda sensörüymüş' });
  assert.equal(r.status, 200);
});

test('panel: şifresiz erişilemez, yanlış şifre reddedilir', async () => {
  assert.equal((await admin('summary')).status, 401);
  assert.equal((await admin('login', { method: 'POST', body: { password: 'yanlis' } })).status, 401);
});

test('panel: X-Admin başlığı olmadan değişiklik yapılamaz (CSRF)', async () => {
  const cookie = await login();
  assert.equal((await admin('services', { method: 'POST', body: { name: 'X' }, cookie, header: false })).status, 403);
});

test('panel sayfası ve başvuru formu güvenlik başlıklarıyla sunulur', async () => {
  const r = await fetch(base + '/admin');
  assert.equal(r.status, 200);
  assert.match(r.headers.get('content-security-policy'), /default-src 'self'/);
  assert.equal(r.headers.get('access-control-allow-origin'), null);
  const f = await fetch(base + '/servis-basvuru');
  assert.equal(f.status, 200);
  assert.match(await f.text(), /Servisinizi/);
});

test('servis başvurusu → panelde onay → uygulamada öne çıkan olarak görünür', async () => {
  const bad = await post('/api/service-applications', { name: 'A', phone: '12' });
  assert.equal(bad.status, 400);
  const ok = await post('/api/service-applications', {
    name: 'Usta Oto DPF', phone: '0532 000 00 00', city: 'İstanbul', categories: ['dpf', 'kotu'], lat: 41.0, lng: 29.0,
  });
  assert.equal(ok.status, 200);

  const cookie = await login();
  const pending = (await (await admin('services?status=pending', { cookie })).json()).services;
  const svc = pending.find((s) => s.name === 'Usta Oto DPF');
  assert.ok(svc);
  assert.deepEqual(svc.categories, ['dpf']);

  // Onaylanmadan uygulamada görünmez
  let places = (await (await post('/api/services', { lat: 41.001, lng: 29.001, category: 'dpf' })).json()).places;
  assert.ok(!places.some((p) => p.partner));

  assert.equal((await admin('services/' + svc.id, { method: 'PATCH', body: { status: 'approved', featured: true }, cookie })).status, 200);
  places = (await (await post('/api/services', { lat: 41.001, lng: 29.001, category: 'dpf' })).json()).places;
  assert.equal(places[0].name, 'Usta Oto DPF');
  assert.equal(places[0].featured, true);
  assert.equal(places[0].phone, '0532 000 00 00');

  // Farklı kategoride görünmez
  places = (await (await post('/api/services', { lat: 41.001, lng: 29.001, category: 'sanziman' })).json()).places;
  assert.ok(!places.some((p) => p.partner));

  // Anlaşmalı servisin ayrıntısı Google'a gitmeden döner
  const d = await (await post('/api/service-details', { id: places.length ? 'partner_' + svc.id : 'partner_' + svc.id })).json();
  assert.equal(d.phone, '0532 000 00 00');
});

test('panel özeti olayları, geri bildirimi ve servisleri sayar', async () => {
  const cookie = await login();
  const s = await (await admin('summary?days=7', { cookie })).json();
  assert.ok(s.users.today >= 1);
  assert.ok(s.topCodes.some((c) => c.code === 'P0420'));
  assert.ok(s.feedback.no >= 1);
  assert.ok(s.services.approved >= 1);
  assert.ok(s.costs.some((c) => c.kind === 'places_search'));
});

test('panel: geri bildirim tamamlandı olarak işaretlenir', async () => {
  const cookie = await login();
  const list = (await (await admin('feedback?status=new', { cookie })).json()).feedback;
  assert.ok(list.length >= 1);
  assert.equal((await admin('feedback/' + list[0].id, { method: 'PATCH', body: { status: 'done' }, cookie })).status, 200);
  const after = (await (await admin('feedback?status=new', { cookie })).json()).feedback;
  assert.equal(after.length, list.length - 1);
});
