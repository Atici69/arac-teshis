// Üyelik: e-posta kaydı/girişi, oturum, yedek, hesap silme ve deneme modunda Google girişi.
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

const call = (method, path, body, token) =>
  fetch(base + path, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
    redirect: 'manual',
  });

test('e-posta ile kayıt, giriş, yedek ve hesap silme', async () => {
  assert.equal((await call('POST', '/api/auth/register', { email: 'x', password: '12345678' })).status, 400);
  assert.equal((await call('POST', '/api/auth/register', { email: 'ali@ornek.com', password: '123' })).status, 400);
  const r = await call('POST', '/api/auth/register', { email: 'Ali@Ornek.com', password: 'gizli-sifre-1', name: 'Ali' });
  assert.equal(r.status, 200);
  const { token, user } = await r.json();
  assert.equal(user.email, 'ali@ornek.com');
  assert.equal((await call('POST', '/api/auth/register', { email: 'ali@ornek.com', password: 'gizli-sifre-1' })).status, 409);
  assert.equal((await call('POST', '/api/auth/login', { email: 'ali@ornek.com', password: 'yanlis-sifre' })).status, 401);
  const l = await (await call('POST', '/api/auth/login', { email: 'ali@ornek.com', password: 'gizli-sifre-1' })).json();
  assert.ok(l.token);

  assert.equal((await call('GET', '/api/me')).status, 401);
  assert.equal((await (await call('GET', '/api/me', undefined, token)).json()).user.name, 'Ali');

  const empty = await (await call('GET', '/api/me/garage', undefined, token)).json();
  assert.equal(empty.data, null);
  assert.equal((await call('PUT', '/api/me/garage', { data: { vehicles: [{ id: 'a', name: 'Egea' }] } }, token)).status, 200);
  const g = await (await call('GET', '/api/me/garage', undefined, l.token)).json();
  assert.equal(g.data.vehicles[0].name, 'Egea');

  assert.equal((await call('POST', '/api/auth/logout', {}, token)).status, 200);
  assert.equal((await call('GET', '/api/me', undefined, token)).status, 401);

  assert.equal((await call('DELETE', '/api/me', undefined, l.token)).status, 200);
  assert.equal((await call('POST', '/api/auth/login', { email: 'ali@ornek.com', password: 'gizli-sifre-1' })).status, 401);
});

test('Google ile giriş (deneme modu) uygulamaya ve web e jetonla döner', async () => {
  const app = await call('GET', '/auth/google/start?r=app');
  assert.equal(app.status, 302);
  const loc = app.headers.get('location');
  assert.match(loc, /^gostergem:\/\/auth\?auth_token=/);
  const token = new URL(loc.replace('gostergem://', 'http://x/')).searchParams.get('auth_token');
  const me = await (await call('GET', '/api/me', undefined, token)).json();
  assert.equal(me.user.google, true);
  const web = await call('GET', '/auth/google/start?r=web');
  assert.match(web.headers.get('location'), /#auth_token=/);
});

test('sahte Google geri dönüşü reddedilir', async () => {
  const r = await call('GET', '/auth/google/callback?state=sahte.imza&code=x');
  assert.equal(r.status, 400);
});
