// Mağaza uçları (MOCK modu: gerçek ödeme yok). node --test test/
process.env.MOCK = '1';
process.env.RATE_LIMIT = '1000';
process.env.DB_PATH = ':memory:';
process.env.ADMIN_PASSWORD = 'test-sifresi-123';
process.env.SHIPPING_FEE_KURUS = '4990';
process.env.FREE_SHIPPING_KURUS = '100000';
process.env.BANK_IBAN = 'TR00 0000 0000 0000 0000 0000 00';
process.env.BANK_NAME = 'Test Bankası';
process.env.BANK_HOLDER = 'Göstergem Test';

import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';

const { server } = await import('../server.js');
const { iyzicoHeaders, kurusToStr } = await import('../shop.js');
let base;
let cookie = '';

before(async () => {
  await new Promise((r) => server.listen(0, r));
  base = `http://127.0.0.1:${server.address().port}`;
  const r = await fetch(base + '/admin/api/login', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Admin': '1' },
    body: JSON.stringify({ password: 'test-sifresi-123' }),
  });
  cookie = r.headers.get('set-cookie').split(';')[0];
});
after(() => server.close());

const post = (path, body) =>
  fetch(base + path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
const admin = (path, method = 'GET', body) =>
  fetch(base + '/admin/api/' + path, {
    method,
    headers: { 'Content-Type': 'application/json', 'X-Admin': '1', Cookie: cookie },
    body: body ? JSON.stringify(body) : undefined,
  });

const customer = {
  name: 'Ayşe Yılmaz', phone: '0555 111 22 33', email: 'ayse@example.com',
  city: 'İstanbul', district: 'Kadıköy', address: 'Örnek Mah. Deneme Sok. No 1 D 2',
};

let adapterId;
let cheapId;

test('yönetim paneli ürün ekler, uygulama listeler', async () => {
  let r = await admin('shop/products', 'POST', { name: 'Göstergem BLE OBD Adaptörü', category: 'adaptor', priceKurus: 89900, stock: 3 });
  assert.equal(r.status, 200);
  adapterId = (await r.json()).id;
  r = await admin('shop/products', 'POST', { name: 'Telefon tutucu', category: 'aksesuar', priceKurus: 15000, stock: 10 });
  cheapId = (await r.json()).id;
  await admin('shop/products', 'POST', { name: 'Gizli ürün', priceKurus: 100, stock: 5, active: false });

  r = await post('/api/shop/products', {});
  const j = await r.json();
  assert.equal(r.status, 200);
  assert.equal(j.products.length, 2, 'pasif ürün listelenmez');
  assert.deepEqual(j.payment, { card: true, transfer: true });
  assert.equal(j.shippingKurus, 4990);
});

test('fiyatsız ürün reddedilir', async () => {
  const r = await admin('shop/products', 'POST', { name: 'Bozuk', priceKurus: 0 });
  assert.equal(r.status, 400);
});

test('sözleşme onayı olmadan sipariş alınmaz', async () => {
  const r = await post('/api/shop/orders', { items: [{ id: adapterId, qty: 1 }], customer, paymentMethod: 'card' });
  assert.equal(r.status, 400);
  assert.match((await r.json()).error, /sözleşme/);
});

test('eksik müşteri bilgisi reddedilir', async () => {
  const r = await post('/api/shop/orders', {
    items: [{ id: adapterId, qty: 1 }], customer: { ...customer, email: 'yok' }, paymentMethod: 'card', consent: true,
  });
  assert.equal(r.status, 400);
});

test('kartla sipariş: tutar sunucuda hesaplanır, test ödemesiyle "paid" olur', async () => {
  let r = await post('/api/shop/orders', {
    // istemcinin gönderdiği fiyat yok sayılır
    items: [{ id: cheapId, qty: 2, priceKurus: 1 }], customer, paymentMethod: 'card', consent: true,
  });
  let j = await r.json();
  assert.equal(r.status, 200);
  assert.equal(j.order.subtotalKurus, 30000);
  assert.equal(j.order.shippingKurus, 4990);
  assert.equal(j.order.totalKurus, 34990);
  assert.equal(j.order.status, 'awaiting_payment');
  assert.match(j.paymentUrl, /\/odeme\/test\?token=mock-/);
  const { id, token } = j.order;

  const page = await fetch(j.paymentUrl);
  assert.equal(page.status, 200);
  assert.match(await page.text(), /Test ödemesi/);

  const payToken = new URL(j.paymentUrl).searchParams.get('token');
  r = await fetch(base + '/odeme/sonuc', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ token: payToken }),
  });
  assert.match(await r.text(), /Ödemeniz alındı/);

  r = await post('/api/shop/order', { id, token });
  j = await r.json();
  assert.equal(j.order.status, 'paid');

  r = await post('/api/shop/order', { id, token: 'yanlis' });
  assert.equal(r.status, 404, 'yanlış anahtarla sipariş görülmez');
});

test('başarısız ödeme stoğu geri verir', async () => {
  const before = (await (await post('/api/shop/products', {})).json()).products.find((p) => p.id === adapterId).stock;
  const r = await post('/api/shop/orders', { items: [{ id: adapterId, qty: 2 }], customer, paymentMethod: 'card', consent: true });
  const j = await r.json();
  assert.equal(j.order.shippingKurus, 0, '1000 TL üstü kargo bedava');
  const mid = (await (await post('/api/shop/products', {})).json()).products.find((p) => p.id === adapterId).stock;
  assert.equal(mid, before - 2);

  const payToken = new URL(j.paymentUrl).searchParams.get('token');
  await fetch(base + '/odeme/sonuc', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ token: payToken, fail: '1' }),
  });
  const after = (await (await post('/api/shop/products', {})).json()).products.find((p) => p.id === adapterId).stock;
  assert.equal(after, before);
  const o = await (await post('/api/shop/order', { id: j.order.id, token: j.order.token })).json();
  assert.equal(o.order.status, 'payment_failed');
});

test('stok yetersizse sipariş alınmaz', async () => {
  const r = await post('/api/shop/orders', { items: [{ id: adapterId, qty: 50 }], customer, paymentMethod: 'card', consent: true });
  assert.ok([400, 409].includes(r.status));
});

test('havale/EFT siparişi IBAN ve referans döner', async () => {
  const r = await post('/api/shop/orders', { items: [{ id: cheapId, qty: 1 }], customer, paymentMethod: 'transfer', consent: true });
  const j = await r.json();
  assert.equal(r.status, 200);
  assert.equal(j.transfer.iban, process.env.BANK_IBAN);
  assert.equal(j.transfer.reference, `G${j.order.id}`);
  assert.equal(j.paymentUrl, undefined);
  const st = await (await post('/api/shop/order', { id: j.order.id, token: j.order.token })).json();
  assert.equal(st.transfer.iban, process.env.BANK_IBAN, 'IBAN sipariş sorgusunda da görünür');
});

test('panel siparişleri listeler ve kargo bilgisi girer', async () => {
  let r = await admin('shop/orders');
  const j = await r.json();
  assert.ok(j.orders.length >= 3);
  assert.equal(j.orders[0].publicToken, undefined, 'müşteri anahtarı panelde gösterilmez');
  const paid = j.orders.find((o) => o.status === 'paid');
  r = await admin('shop/orders/' + paid.id, 'PATCH', { status: 'shipped', trackingNo: '123456', cargoCompany: 'Test Kargo' });
  assert.equal(r.status, 200);
  r = await admin('shop/orders/' + paid.id, 'PATCH', { status: 'uydurma' });
  assert.equal(r.status, 400);
});

test('panel oturumsuz mağaza verisi vermez', async () => {
  const r = await fetch(base + '/admin/api/shop/orders');
  assert.equal(r.status, 401);
});

test('iyzico IYZWSv2 başlığı doğru biçimde', () => {
  const h = iyzicoHeaders('sandbox-anahtar', 'gizli', '/payment/bin/check', '{"a":1}', '123456789');
  assert.match(h.Authorization, /^IYZWSv2 /);
  const decoded = Buffer.from(h.Authorization.slice(8), 'base64').toString();
  assert.match(decoded, /^apiKey:sandbox-anahtar&randomKey:123456789&signature:[0-9a-f]{64}$/);
  assert.equal(h['x-iyzi-rnd'], '123456789');
  assert.equal(kurusToStr(34990), '349.90');
});

test('yarım kalan kart siparişi süre dolunca iptal edilir, stok döner', async () => {
  const { shop } = await import('../server.js');
  const stock = () => shop.getProduct(cheapId).stock;
  const before = stock();
  const r = await post('/api/shop/orders', { items: [{ id: cheapId, qty: 1 }], customer, paymentMethod: 'card', consent: true });
  const { order } = await r.json();
  assert.equal(stock(), before - 1);
  assert.equal(shop.expireStaleCardOrders(0 - 1000), 1, 'süresi dolmuş sayılır');
  assert.equal(stock(), before);
  assert.equal(shop.getOrder(order.id).status, 'cancelled');
});

test('süre dolduktan sonra gelen başarılı ödeme siparişi geri getirir', async () => {
  const { shop } = await import('../server.js');
  const r = await post('/api/shop/orders', { items: [{ id: cheapId, qty: 1 }], customer, paymentMethod: 'card', consent: true });
  const j = await r.json();
  shop.expireStaleCardOrders(-1000);
  assert.equal(shop.getOrder(j.order.id).status, 'cancelled');
  const payToken = new URL(j.paymentUrl).searchParams.get('token');
  const res = await fetch(base + '/odeme/sonuc', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ token: payToken }),
  });
  assert.match(await res.text(), /Ödemeniz alındı/);
  assert.equal(shop.getOrder(j.order.id).status, 'paid');
});
