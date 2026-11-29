// Yasal sayfalar, çerez bildirimi ve güvenlik başlıkları: node --test test/
process.env.MOCK = '1';
process.env.DB_PATH = ':memory:';
process.env.ADMIN_PASSWORD = 'test-sifresi-123';
process.env.COMPANY_NAME = 'Örnek <Ltd>';
delete process.env.COMPANY_ADDRESS;

import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';

const { server } = await import('../server.js');
const { LEGAL_PAGES, fill, companyValues } = await import('../legal.js');
let base;

before(async () => {
  await new Promise((r) => server.listen(0, r));
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => server.close());

test('tüm yasal sayfalar açılıyor ve yer tutucu kalmıyor', async () => {
  for (const slug of ['', ...LEGAL_PAGES.map(([s]) => s)]) {
    const r = await fetch(`${base}/yasal/${slug}`);
    assert.equal(r.status, 200, slug);
    const html = await r.text();
    assert.doesNotMatch(html, /\{\{[A-Z_]+\}\}/, `doldurulmamış alan: ${slug}`);
    assert.match(html, /<h1>/);
    assert.match(r.headers.get('content-security-policy'), /frame-ancestors 'none'/);
    assert.equal(r.headers.get('x-frame-options'), 'DENY');
  }
});

test('şirket bilgisi kaçışlanıyor, eksik alan işaretleniyor', async () => {
  const html = await (await fetch(`${base}/yasal/on-bilgilendirme`)).text();
  assert.match(html, /Örnek &lt;Ltd&gt;/);
  assert.match(html, /<mark class="todo">\[Açık adres\]<\/mark>/);
});

test('olmayan yasal sayfa 404', async () => {
  const r = await fetch(`${base}/yasal/yok-boyle-sayfa`);
  assert.equal(r.status, 404);
});

test('çerez betiği ve security.txt', async () => {
  const js = await fetch(`${base}/cerez.js`);
  assert.equal(js.status, 200);
  assert.equal(js.headers.get('access-control-allow-origin'), '*');
  assert.match(await js.text(), /gostergem_cerez/);
  const sec = await fetch(`${base}/.well-known/security.txt`);
  assert.match(await sec.text(), /^Contact: mailto:/m);
});

test('API cevaplarında güvenlik başlıkları', async () => {
  const r = await fetch(`${base}/health`);
  assert.equal(r.headers.get('x-frame-options'), 'DENY');
  assert.equal(r.headers.get('cache-control'), 'no-store');
});

test('fill bilinmeyen alanı bozmuyor', () => {
  assert.equal(fill('{{X_Y}} {{UPDATED}}', companyValues({})).startsWith('{{X_Y}} '), true);
});
