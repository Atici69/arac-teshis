// Rapor linki, doğrulanmış çözümler, talepler ve fiyat tahmini: node --test test/
process.env.MOCK = '1';
process.env.RATE_LIMIT = '1000';
process.env.DB_PATH = ':memory:';
process.env.ADMIN_PASSWORD = 'test-sifresi-123';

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

test('rapor oluşturulur ve sayfası açılır, HTML kaçışlanır', async () => {
  const r = await post('/api/reports', {
    vehicle: { name: 'Fiat <Egea>', year: 2019, fuel: 'Dizel', km: 85000, ecuKm: 97000, plate: '34ABC123' },
    entries: [{ at: new Date().toISOString(), title: 'Tarama · 1 kod', detail: 'P0301', level: 'watch', km: 85000 }],
  });
  assert.equal(r.status, 200);
  const j = await r.json();
  assert.match(j.path, /^\/rapor\//);
  const page = await fetch(base + j.path);
  assert.equal(page.status, 200);
  const html = await page.text();
  assert.match(html, /Fiat &lt;Egea&gt;/);
  assert.match(html, /göstergeyle tutmuyor/);
  assert.doesNotMatch(html, /34ABC123/); // plaka maskelenir
  assert.equal((await fetch(base + '/rapor/yokboyle123')).status, 404);
});

test('doğrulanmış çözümler: 5 kayıttan önce yüzde yok', async () => {
  for (let i = 0; i < 4; i++) await post('/api/fixes', { code: 'P0301', fix: 'Buji' });
  let s = await (await post('/api/fix-stats', { code: 'P0301' })).json();
  assert.equal(s.total, 4);
  assert.equal(s.fixes.length, 0);
  await post('/api/fixes', { code: 'P0301', fix: 'Ateşleme bobini' });
  s = await (await post('/api/fix-stats', { code: 'P0301' })).json();
  assert.equal(s.fixes[0].fix, 'Buji');
  assert.equal(s.fixes[0].pct, 80);
  assert.equal((await post('/api/fixes', { code: 'XYZ', fix: 'a' })).status, 400);
});

test('teklif isteği kaydedilir ve panelde görünür', async () => {
  assert.equal((await post('/api/quotes', { phone: '123', subject: 'P0301' })).status, 400);
  const r = await post('/api/quotes', { kind: 'price', phone: '0532 000 00 00', subject: 'P0301 · buji', priceTry: 3500, city: 'İstanbul' });
  assert.equal(r.status, 200);
  const login = await fetch(base + '/admin/api/login', {
    method: 'POST', headers: { 'Content-Type': 'application/json', 'x-admin': '1' }, body: JSON.stringify({ password: 'test-sifresi-123' }),
  });
  const cookie = login.headers.get('set-cookie').split(';')[0];
  const list = await (await fetch(base + '/admin/api/quotes', { headers: { cookie } })).json();
  assert.equal(list.open, 1);
  assert.equal(list.quotes[0].priceTry, 3500);
  const upd = await fetch(base + `/admin/api/quotes/${list.quotes[0].id}`, {
    method: 'PATCH', headers: { cookie, 'Content-Type': 'application/json', 'x-admin': '1' }, body: JSON.stringify({ status: 'done' }),
  });
  assert.equal(upd.status, 200);
});

test('fiyat tahmini (deneme modu)', async () => {
  const j = await (await post('/api/cost-estimate', { code: 'P0301', vehicle: 'Fiat Egea 2019' })).json();
  assert.ok(j.max >= j.min && j.min > 0);
  assert.equal((await post('/api/cost-estimate', {})).status, 400);
});
