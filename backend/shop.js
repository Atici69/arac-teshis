// Göstergem mağazası: ürünler, siparişler, ödeme (iyzico Ortak Ödeme Formu) ve havale/EFT.
//
// Fiyatlar kuruş cinsinden tam sayı tutulur ve KDV DAHİLDİR. İstemciden gelen fiyata asla
// güvenilmez; tutar her zaman veritabanındaki ürün fiyatından hesaplanır.
// Kart bilgisi bu sunucuya hiç gelmez: kart iyzico'nun güvenli sayfasında girilir.
//
// Ortam değişkenleri:
//   PUBLIC_URL                 Backend'in dış adresi (ör. https://api.gostergem.com.tr) — ödeme dönüşü için
//   IYZICO_API_KEY, IYZICO_SECRET_KEY
//   IYZICO_BASE_URL            Varsayılan sandbox: https://sandbox-api.iyzipay.com (canlı: https://api.iyzipay.com)
//   IYZICO_IDENTITY_NUMBER     iyzico'nun zorunlu tuttuğu alıcı kimlik alanı için varsayılan değer
//   SHIPPING_FEE_KURUS         Kargo ücreti (varsayılan 0)
//   FREE_SHIPPING_KURUS        Bu tutar ve üstü kargo bedava (varsayılan 0 = kapalı)
//   BANK_NAME, BANK_HOLDER, BANK_IBAN   Doluysa havale/EFT seçeneği açılır
//   PAYMENT_MOCK=1             Gerçek ödeme olmadan test (MOCK=1 iken otomatik açık)
import crypto from 'node:crypto';

export const SHOP_SCHEMA = `
CREATE TABLE IF NOT EXISTS products (
  id INTEGER PRIMARY KEY,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  active INTEGER NOT NULL DEFAULT 1,
  sort INTEGER NOT NULL DEFAULT 0,
  sku TEXT,
  name TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT 'adaptor',
  description TEXT,
  compat_note TEXT,
  price_kurus INTEGER NOT NULL,        -- KDV dahil
  stock INTEGER NOT NULL DEFAULT 0,
  image_url TEXT
);
CREATE INDEX IF NOT EXISTS products_active ON products(active, sort);

CREATE TABLE IF NOT EXISTS orders (
  id INTEGER PRIMARY KEY,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  public_token TEXT NOT NULL,          -- müşterinin siparişini sorgulaması için
  status TEXT NOT NULL,                -- awaiting_payment | paid | preparing | shipped | delivered | cancelled | payment_failed
  payment_method TEXT NOT NULL,        -- card | transfer
  payment_token TEXT,                  -- iyzico ödeme formu token'ı
  payment_id TEXT,                     -- iyzico paymentId
  name TEXT NOT NULL,
  phone TEXT NOT NULL,
  email TEXT NOT NULL,
  city TEXT NOT NULL,
  district TEXT,
  address TEXT NOT NULL,
  items TEXT NOT NULL,                 -- JSON: [{id, name, qty, unitKurus}]
  subtotal_kurus INTEGER NOT NULL,
  shipping_kurus INTEGER NOT NULL,
  total_kurus INTEGER NOT NULL,
  consent_at INTEGER NOT NULL,         -- ön bilgilendirme + mesafeli satış onayı
  tracking_no TEXT,
  cargo_company TEXT,
  invoice_no TEXT,
  admin_note TEXT,
  device TEXT
);
CREATE INDEX IF NOT EXISTS orders_status ON orders(status, created_at);
`;

// iyzico ödeme formu belirli bir süre geçerlidir; bundan uzun bekleyen kart siparişi iptal edilir.
const EXPIRED_NOTE = 'Ödeme tamamlanmadı (süre doldu)';
const STALE_CARD_ORDER_MS = Number(process.env.STALE_CARD_ORDER_MIN || 60) * 60 * 1000;

export const ORDER_STATUSES = ['awaiting_payment', 'paid', 'preparing', 'shipped', 'delivered', 'cancelled', 'payment_failed'];
export const PRODUCT_CATEGORIES = ['adaptor', 'bakim', 'elektrik', 'aksesuar'];

const env = (k, d = '') => process.env[k] ?? d;
const int = (v, d = 0) => (Number.isFinite(Number(v)) ? Math.round(Number(v)) : d);
const clip = (v, n) => (v == null ? null : String(v).trim().slice(0, n));

export class ShopError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

/** 12345 kuruş → "123.45" (iyzico tutar biçimi) */
export const kurusToStr = (k) => (k / 100).toFixed(2);

// -------------------------------------------------------------------- veri

export function makeShopStore(db) {
  db.exec(SHOP_SCHEMA);

  const productRow = (r) => r && ({
    id: r.id, active: !!r.active, sort: r.sort, sku: r.sku, name: r.name, category: r.category,
    description: r.description, compatNote: r.compat_note, priceKurus: r.price_kurus, stock: r.stock,
    imageUrl: r.image_url, updatedAt: r.updated_at,
  });

  const orderRow = (r) => r && ({
    id: r.id, createdAt: r.created_at, updatedAt: r.updated_at, status: r.status, paymentMethod: r.payment_method,
    paymentId: r.payment_id, name: r.name, phone: r.phone, email: r.email, city: r.city, district: r.district,
    address: r.address, items: JSON.parse(r.items), subtotalKurus: r.subtotal_kurus, shippingKurus: r.shipping_kurus,
    totalKurus: r.total_kurus, trackingNo: r.tracking_no, cargoCompany: r.cargo_company, invoiceNo: r.invoice_no,
    adminNote: r.admin_note, publicToken: r.public_token, paymentToken: r.payment_token,
  });

  return {
    listProducts({ onlyActive = true } = {}) {
      const sql = `SELECT * FROM products ${onlyActive ? 'WHERE active = 1' : ''} ORDER BY sort, id`;
      return db.prepare(sql).all().map(productRow);
    },

    getProduct(id) {
      return productRow(db.prepare('SELECT * FROM products WHERE id = ?').get(int(id)));
    },

    saveProduct(p, id = null) {
      const name = clip(p.name, 160);
      const price = int(p.priceKurus, -1);
      if (!name) throw new ShopError(400, 'Ürün adı gerekli.');
      if (price <= 0) throw new ShopError(400, 'Fiyat (KDV dahil) sıfırdan büyük olmalı.');
      const cat = PRODUCT_CATEGORIES.includes(p.category) ? p.category : 'aksesuar';
      const now = Date.now();
      const vals = [p.active === false ? 0 : 1, int(p.sort), clip(p.sku, 60), name, cat, clip(p.description, 4000),
        clip(p.compatNote, 300), price, Math.max(0, int(p.stock)), clip(p.imageUrl, 500)];
      if (id) {
        const r = db.prepare(`UPDATE products SET updated_at = ?, active = ?, sort = ?, sku = ?, name = ?, category = ?,
          description = ?, compat_note = ?, price_kurus = ?, stock = ?, image_url = ? WHERE id = ?`).run(now, ...vals, int(id));
        if (!r.changes) throw new ShopError(404, 'Ürün bulunamadı.');
        return int(id);
      }
      const r = db.prepare(`INSERT INTO products (created_at, updated_at, active, sort, sku, name, category, description,
        compat_note, price_kurus, stock, image_url) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).run(now, now, ...vals);
      return Number(r.lastInsertRowid);
    },

    /** Sepeti veritabanı fiyatlarıyla hesaplar ve stoğu düşerek siparişi oluşturur (tek işlem). */
    createOrder({ items, customer, paymentMethod, device }, { shippingFee, freeShippingFrom }) {
      db.exec('BEGIN IMMEDIATE');
      try {
        const lines = [];
        for (const it of items) {
          const p = productRow(db.prepare('SELECT * FROM products WHERE id = ? AND active = 1').get(int(it.id)));
          if (!p) throw new ShopError(400, 'Sepetteki bir ürün artık satışta değil.');
          const qty = int(it.qty);
          if (qty < 1 || qty > 20) throw new ShopError(400, 'Geçersiz adet.');
          if (p.stock < qty) throw new ShopError(409, `"${p.name}" için stok yetersiz (kalan ${p.stock}).`);
          lines.push({ id: p.id, name: p.name, category: p.category, qty, unitKurus: p.priceKurus });
        }
        const subtotal = lines.reduce((s, l) => s + l.unitKurus * l.qty, 0);
        const shipping = freeShippingFrom > 0 && subtotal >= freeShippingFrom ? 0 : shippingFee;
        const now = Date.now();
        const token = crypto.randomBytes(16).toString('hex');
        const r = db.prepare(`INSERT INTO orders (created_at, updated_at, public_token, status, payment_method, name, phone,
          email, city, district, address, items, subtotal_kurus, shipping_kurus, total_kurus, consent_at, device)
          VALUES (?, ?, ?, 'awaiting_payment', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).run(
          now, now, token, paymentMethod, customer.name, customer.phone, customer.email, customer.city,
          customer.district, customer.address, JSON.stringify(lines), subtotal, shipping, subtotal + shipping, now,
          clip(device, 64));
        // Stok, ödeme beklenirken ayrılır; ödeme başarısız olursa geri verilir.
        const dec = db.prepare('UPDATE products SET stock = stock - ?, updated_at = ? WHERE id = ?');
        for (const l of lines) dec.run(l.qty, now, l.id);
        db.exec('COMMIT');
        return this.getOrder(Number(r.lastInsertRowid));
      } catch (e) {
        db.exec('ROLLBACK');
        throw e;
      }
    },

    getOrder(id) {
      return orderRow(db.prepare('SELECT * FROM orders WHERE id = ?').get(int(id)));
    },

    getOrderByPaymentToken(token) {
      return orderRow(db.prepare('SELECT * FROM orders WHERE payment_token = ?').get(String(token)));
    },

    setPaymentToken(id, token) {
      db.prepare('UPDATE orders SET payment_token = ?, updated_at = ? WHERE id = ?').run(token, Date.now(), int(id));
    },

    /** Ödeme sonucu: başarılıysa 'paid', değilse stok iade + 'payment_failed'. Sadece bekleyen siparişi değiştirir. */
    settlePayment(id, { ok, paymentId = null }) {
      const o = this.getOrder(id);
      if (!o) return o;
      const now = Date.now();
      // Süre dolduğu için iptal edilmiş siparişin ödemesi geç onaylandıysa: para alındı, siparişi geri getir
      if (ok && o.status === 'cancelled' && o.paymentMethod === 'card' && (o.adminNote || '').startsWith(EXPIRED_NOTE)) {
        const dec = db.prepare('UPDATE products SET stock = MAX(stock - ?, 0), updated_at = ? WHERE id = ?');
        for (const l of o.items) dec.run(l.qty, now, l.id);
        db.prepare("UPDATE orders SET status = 'paid', payment_id = ?, admin_note = ?, updated_at = ? WHERE id = ?")
          .run(paymentId, 'Ödeme süre dolduktan sonra onaylandı, stoğu kontrol edin', now, o.id);
        return this.getOrder(id);
      }
      if (o.status !== 'awaiting_payment') return o;
      if (ok) {
        db.prepare("UPDATE orders SET status = 'paid', payment_id = ?, updated_at = ? WHERE id = ?").run(paymentId, now, o.id);
      } else {
        this.restock(o);
        db.prepare("UPDATE orders SET status = 'payment_failed', updated_at = ? WHERE id = ?").run(now, o.id);
      }
      return this.getOrder(id);
    },

    restock(o) {
      const inc = db.prepare('UPDATE products SET stock = stock + ?, updated_at = ? WHERE id = ?');
      for (const l of o.items) inc.run(l.qty, Date.now(), l.id);
    },

    /** Ödeme sayfası yarım bırakılan kart siparişlerini iptal edip stoğu geri verir. */
    expireStaleCardOrders(maxAgeMs = STALE_CARD_ORDER_MS) {
      const cutoff = Date.now() - maxAgeMs;
      const stale = db.prepare(`SELECT id FROM orders WHERE status = 'awaiting_payment' AND payment_method = 'card'
        AND created_at < ?`).all(cutoff);
      for (const { id } of stale) {
        const o = this.getOrder(id);
        this.restock(o);
        db.prepare("UPDATE orders SET status = 'cancelled', admin_note = ?, updated_at = ? WHERE id = ?")
          .run(EXPIRED_NOTE, Date.now(), id);
      }
      return stale.length;
    },

    listOrders(status = null) {
      const rows = status
        ? db.prepare('SELECT * FROM orders WHERE status = ? ORDER BY id DESC LIMIT 300').all(status)
        : db.prepare('SELECT * FROM orders ORDER BY id DESC LIMIT 300').all();
      return rows.map(orderRow);
    },

    updateOrder(id, patch) {
      const o = this.getOrder(id);
      if (!o) return false;
      const sets = [];
      const vals = [];
      if (patch.status !== undefined) {
        if (!ORDER_STATUSES.includes(patch.status)) throw new ShopError(400, 'Geçersiz durum.');
        // Ödeme beklerken/başarısızken iptal edilen siparişin stoğu iade edilir
        if (patch.status === 'cancelled' && o.status === 'awaiting_payment') this.restock(o);
        sets.push('status = ?');
        vals.push(patch.status);
      }
      for (const [k, col] of [['trackingNo', 'tracking_no'], ['cargoCompany', 'cargo_company'], ['invoiceNo', 'invoice_no'], ['adminNote', 'admin_note']]) {
        if (patch[k] === undefined) continue;
        sets.push(`${col} = ?`);
        vals.push(clip(patch[k], 500));
      }
      if (!sets.length) return true;
      db.prepare(`UPDATE orders SET ${sets.join(', ')}, updated_at = ? WHERE id = ?`).run(...vals, Date.now(), o.id);
      return true;
    },

    orderCounts() {
      const r = {};
      for (const row of db.prepare('SELECT status, COUNT(*) n FROM orders GROUP BY status').all()) r[row.status] = row.n;
      return r;
    },
  };
}

// -------------------------------------------------------------------- iyzico

/** iyzico HMACSHA256 (IYZWSv2) yetkilendirme başlıkları. */
export function iyzicoHeaders(apiKey, secretKey, uriPath, bodyStr, randomKey = `${Date.now()}${crypto.randomInt(1e9)}`) {
  const signature = crypto.createHmac('sha256', secretKey).update(randomKey + uriPath + bodyStr).digest('hex');
  const auth = Buffer.from(`apiKey:${apiKey}&randomKey:${randomKey}&signature:${signature}`).toString('base64');
  return { Authorization: `IYZWSv2 ${auth}`, 'x-iyzi-rnd': randomKey, 'Content-Type': 'application/json', Accept: 'application/json' };
}

async function iyzicoPost(uriPath, body) {
  const bodyStr = JSON.stringify(body);
  const base = env('IYZICO_BASE_URL', 'https://sandbox-api.iyzipay.com');
  const r = await fetch(base + uriPath, {
    method: 'POST',
    headers: iyzicoHeaders(env('IYZICO_API_KEY'), env('IYZICO_SECRET_KEY'), uriPath, bodyStr),
    body: bodyStr,
    signal: AbortSignal.timeout(20000),
  });
  return r.json();
}

function splitName(full) {
  const parts = String(full).trim().split(/\s+/);
  const surname = parts.length > 1 ? parts.pop() : parts[0];
  return { name: parts.join(' ') || surname, surname };
}

/** Ortak Ödeme Formunu başlatır → kullanıcının açacağı ödeme sayfası adresi. */
async function iyzicoInitialize(order, { publicUrl, ip }) {
  const { name, surname } = splitName(order.name);
  const addr = { contactName: order.name, city: order.city, country: 'Turkey', address: `${order.address} ${order.district || ''}`.trim() };
  // Sepet kalemleri tutarı = price olmalı. Kargo ücreti ayrı kalem olarak eklenir.
  const basketItems = order.items.map((l) => ({
    id: String(l.id), name: l.name.slice(0, 100), category1: l.category || 'Oto', itemType: 'PHYSICAL',
    price: kurusToStr(l.unitKurus * l.qty),
  }));
  if (order.shippingKurus > 0) {
    basketItems.push({ id: 'kargo', name: 'Kargo', category1: 'Kargo', itemType: 'PHYSICAL', price: kurusToStr(order.shippingKurus) });
  }
  const res = await iyzicoPost('/payment/iyzipos/checkoutform/initialize/auth/ecom', {
    locale: 'tr',
    conversationId: String(order.id),
    price: kurusToStr(order.totalKurus),
    paidPrice: kurusToStr(order.totalKurus),
    currency: 'TRY',
    basketId: `G${order.id}`,
    paymentGroup: 'PRODUCT',
    callbackUrl: `${publicUrl}/odeme/sonuc`,
    enabledInstallments: [1, 2, 3, 6, 9],
    buyer: {
      id: `G${order.id}`, name, surname, gsmNumber: order.phone, email: order.email,
      identityNumber: env('IYZICO_IDENTITY_NUMBER', '11111111111'),
      registrationAddress: addr.address, ip: ip || '127.0.0.1', city: order.city, country: 'Turkey',
    },
    shippingAddress: addr,
    billingAddress: addr,
    basketItems,
  });
  if (res.status !== 'success' || !res.token) {
    throw new ShopError(502, 'Ödeme sayfası açılamadı: ' + (res.errorMessage || 'bilinmeyen hata'));
  }
  return { token: res.token, url: res.paymentPageUrl };
}

async function iyzicoRetrieve(token) {
  const res = await iyzicoPost('/payment/iyzipos/checkoutform/auth/ecom/detail', { locale: 'tr', token });
  return {
    ok: res.status === 'success' && res.paymentStatus === 'SUCCESS',
    orderId: Number(String(res.basketId || '').replace(/^G/, '')) || null,
    // price = sepet tutarı; paidPrice taksit farkı yansıtılırsa daha yüksek olabilir
    priceKurus: res.price != null ? Math.round(Number(res.price) * 100) : null,
    paidKurus: res.paidPrice != null ? Math.round(Number(res.paidPrice) * 100) : null,
    paymentId: res.paymentId || null,
  };
}

// -------------------------------------------------------------------- HTTP

export function shopConfig(mock) {
  const iyzico = !!(env('IYZICO_API_KEY') && env('IYZICO_SECRET_KEY'));
  const paymentMock = mock || env('PAYMENT_MOCK') === '1';
  const bank = env('BANK_IBAN') ? { name: env('BANK_NAME'), holder: env('BANK_HOLDER'), iban: env('BANK_IBAN') } : null;
  return {
    paymentMock,
    cardEnabled: paymentMock || iyzico,
    bank,
    shippingFee: Math.max(0, int(env('SHIPPING_FEE_KURUS', '0'))),
    freeShippingFrom: Math.max(0, int(env('FREE_SHIPPING_KURUS', '0'))),
  };
}

function publicBase(req) {
  if (env('PUBLIC_URL')) return env('PUBLIC_URL').replace(/\/$/, '');
  const proto = String(req.headers['x-forwarded-proto'] || 'http').split(',')[0].trim();
  return `${proto}://${req.headers.host}`;
}

const publicOrder = (o) => ({
  id: o.id, token: o.publicToken, status: o.status, paymentMethod: o.paymentMethod, items: o.items,
  subtotalKurus: o.subtotalKurus, shippingKurus: o.shippingKurus, totalKurus: o.totalKurus,
  trackingNo: o.trackingNo, cargoCompany: o.cargoCompany, createdAt: o.createdAt,
});

function validateCustomer(c = {}) {
  const out = {
    name: clip(c.name, 120), phone: String(c.phone || '').replace(/[^\d+]/g, '').slice(0, 20),
    email: clip(c.email, 160), city: clip(c.city, 40), district: clip(c.district, 60), address: clip(c.address, 400),
  };
  if (!out.name || out.name.split(/\s+/).length < 2) throw new ShopError(400, 'Ad ve soyadınızı yazın.');
  if (out.phone.replace(/\D/g, '').length < 10) throw new ShopError(400, 'Geçerli bir telefon numarası yazın.');
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(out.email || '')) throw new ShopError(400, 'Geçerli bir e-posta yazın.');
  if (!out.city) throw new ShopError(400, 'İl seçin.');
  if (!out.address || out.address.length < 10) throw new ShopError(400, 'Teslimat adresini eksiksiz yazın.');
  return out;
}

/**
 * Uygulamanın kullandığı uçlar (hepsi POST, JSON):
 *   /api/shop/products   {}                                    → ürünler + ödeme seçenekleri
 *   /api/shop/orders     {items, customer, paymentMethod, consent} → sipariş + ödeme adresi / IBAN
 *   /api/shop/order      {id, token}                           → sipariş durumu
 */
export function shopRoutes(shop, { mock }) {
  return {
    '/api/shop/products': () => {
      shop.expireStaleCardOrders();
      const cfg = shopConfig(mock);
      return {
        products: shop.listProducts().map(({ active, sort, updatedAt, ...p }) => ({ ...p, inStock: p.stock > 0 })),
        shippingKurus: cfg.shippingFee,
        freeShippingFromKurus: cfg.freeShippingFrom,
        payment: { card: cfg.cardEnabled, transfer: !!cfg.bank },
      };
    },

    '/api/shop/orders': async (body, req) => {
      const cfg = shopConfig(mock);
      if (body.consent !== true) throw new ShopError(400, 'Ön bilgilendirme formu ve mesafeli satış sözleşmesini onaylayın.');
      const method = body.paymentMethod === 'transfer' ? 'transfer' : 'card';
      if (method === 'card' && !cfg.cardEnabled) throw new ShopError(503, 'Kartla ödeme henüz açık değil.');
      if (method === 'transfer' && !cfg.bank) throw new ShopError(503, 'Havale/EFT henüz açık değil.');
      const items = Array.isArray(body.items) ? body.items.slice(0, 20) : [];
      if (!items.length) throw new ShopError(400, 'Sepetiniz boş.');
      const customer = validateCustomer(body.customer);
      shop.expireStaleCardOrders(); // yarım kalan siparişlerin ayırdığı stoğu serbest bırak

      const order = shop.createOrder({ items, customer, paymentMethod: method, device: body.device }, cfg);
      if (method === 'transfer') {
        return { order: publicOrder(order), transfer: { ...cfg.bank, reference: `G${order.id}` } };
      }
      const base = publicBase(req);
      try {
        if (cfg.paymentMock) {
          const token = `mock-${order.id}-${crypto.randomBytes(6).toString('hex')}`;
          shop.setPaymentToken(order.id, token);
          return { order: publicOrder(order), paymentUrl: `${base}/odeme/test?token=${token}` };
        }
        const ip = String(req.headers['x-forwarded-for'] || req.socket.remoteAddress || '').split(',')[0].trim();
        const { token, url } = await iyzicoInitialize(order, { publicUrl: base, ip });
        shop.setPaymentToken(order.id, token);
        return { order: publicOrder(order), paymentUrl: url };
      } catch (e) {
        shop.settlePayment(order.id, { ok: false }); // stoğu geri ver
        throw e;
      }
    },

    '/api/shop/order': (body) => {
      const o = shop.getOrder(body.id);
      const given = Buffer.from(String(body.token || ''));
      const real = Buffer.from(o?.publicToken || '');
      if (!o || given.length !== real.length || !crypto.timingSafeEqual(given, real)) {
        throw new ShopError(404, 'Sipariş bulunamadı.');
      }
      const bank = shopConfig(mock).bank;
      const transfer = o.paymentMethod === 'transfer' && o.status === 'awaiting_payment' && bank
        ? { ...bank, reference: `G${o.id}` }
        : undefined;
      return { order: publicOrder(o), transfer };
    },
  };
}

// iyzico ödeme dönüşü (tarayıcı formu) ve test sayfası — HTML döner.
const page = (title, body) => `<!doctype html><html lang="tr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><meta name="robots" content="noindex">
<title>${title} — Göstergem</title><link rel="stylesheet" href="/style.css"></head>
<body><main class="wrap narrow"><div class="panel">${body}</div></main></body></html>`;

const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

function readForm(req) {
  return new Promise((resolve, reject) => {
    let data = '';
    req.on('data', (c) => {
      data += c;
      if (data.length > 10000) req.destroy();
    });
    req.on('end', () => resolve(Object.fromEntries(new URLSearchParams(data))));
    req.on('error', reject);
  });
}

function sendHtml(res, status, html) {
  res.writeHead(status, {
    'Content-Type': 'text/html; charset=utf-8',
    'X-Content-Type-Options': 'nosniff',
    'Content-Security-Policy': "default-src 'self'; style-src 'self'; form-action 'self'",
    'Cache-Control': 'no-store',
  });
  res.end(html);
}

/** /odeme/... sayfalarını işler; işlediyse true döner. */
export async function handlePaymentPages(req, res, path, shop, { mock }) {
  const cfg = shopConfig(mock);

  if (path === '/odeme/test' && req.method === 'GET') {
    if (!cfg.paymentMock) return false;
    const token = new URL(req.url, 'http://x').searchParams.get('token') || '';
    const o = shop.getOrderByPaymentToken(token);
    if (!o) return sendHtml(res, 404, page('Bulunamadı', '<h1>Sipariş bulunamadı</h1>')), true;
    sendHtml(res, 200, page('Test ödemesi', `<h1>Test ödemesi</h1>
      <p class="muted">Bu sayfa sadece test modunda görünür; gerçek para çekilmez.</p>
      <p><strong>Sipariş #${o.id}</strong> · ${esc(kurusToStr(o.totalKurus))} TL</p>
      <form method="post" action="/odeme/sonuc"><input type="hidden" name="token" value="${esc(token)}">
      <button class="btn primary" type="submit">Ödemeyi tamamla (test)</button></form>
      <form method="post" action="/odeme/sonuc" class="section"><input type="hidden" name="token" value="${esc(token)}">
      <input type="hidden" name="fail" value="1"><button class="btn" type="submit">Ödemeyi başarısız yap (test)</button></form>`));
    return true;
  }

  if (path === '/odeme/sonuc' && req.method === 'POST') {
    const form = await readForm(req);
    const token = String(form.token || '');
    const o = shop.getOrderByPaymentToken(token);
    if (!o) return sendHtml(res, 404, page('Bulunamadı', '<h1>Sipariş bulunamadı</h1>')), true;

    let result;
    if (token.startsWith('mock-')) {
      if (!cfg.paymentMock) return sendHtml(res, 400, page('Hata', '<h1>Geçersiz ödeme</h1>')), true;
      result = { ok: form.fail !== '1', paymentId: 'TEST' };
    } else {
      // Sonuca tarayıcıdan gelen veriyle değil, iyzico'ya sorarak karar verilir.
      let r;
      try {
        r = await iyzicoRetrieve(token);
      } catch {
        // iyzico'ya ulaşılamadı: ödeme olmuş olabilir, siparişi başarısız sayma
        sendHtml(res, 200, page('Kontrol ediliyor', `<h1>Ödemeniz kontrol ediliyor</h1>
          <p>Sipariş numaranız <strong>#${o.id}</strong>. Birkaç dakika içinde uygulamada durum güncellenir.</p>`));
        return true;
      }
      const matches = r.orderId === o.id && r.priceKurus === o.totalKurus && r.paidKurus >= o.totalKurus;
      if (r.ok && !matches) console.error(`Ödeme tutarı/sipariş uyuşmuyor: sipariş ${o.id}, iyzico ${JSON.stringify(r)}`);
      result = { ok: r.ok && matches, paymentId: r.paymentId };
    }
    const after = shop.settlePayment(o.id, result);
    const ok = ['paid', 'preparing', 'shipped', 'delivered'].includes(after.status);
    sendHtml(res, 200, page(ok ? 'Ödeme alındı' : 'Ödeme alınamadı', ok
      ? `<h1>Ödemeniz alındı</h1><p>Sipariş numaranız <strong>#${after.id}</strong>. Kargoya verilince bildireceğiz.</p>
         <p class="muted">Bu sayfayı kapatıp Göstergem uygulamasına dönebilirsiniz.</p>`
      : `<h1>Ödeme alınamadı</h1><p>Kartınızdan para çekilmedi. Uygulamaya dönüp tekrar deneyebilirsiniz.</p>`));
    return true;
  }

  return false;
}

// -------------------------------------------------------------------- yönetim paneli

/** /admin/api/shop/... uçları. İşlediyse true döner. */
export async function handleShopAdmin(route, method, req, res, { shop, readJson, json }) {
  if (route === 'shop/products' && method === 'GET') {
    json(res, 200, { products: shop.listProducts({ onlyActive: false }), categories: PRODUCT_CATEGORIES });
    return true;
  }
  if (route === 'shop/products' && method === 'POST') {
    json(res, 200, { id: shop.saveProduct(await readJson(req)) });
    return true;
  }
  const pm = route.match(/^shop\/products\/(\d+)$/);
  if (pm && method === 'PUT') {
    json(res, 200, { id: shop.saveProduct(await readJson(req), pm[1]) });
    return true;
  }
  if (route === 'shop/orders' && method === 'GET') {
    shop.expireStaleCardOrders();
    const status = new URL(req.url, 'http://x').searchParams.get('status');
    json(res, 200, {
      orders: shop.listOrders(ORDER_STATUSES.includes(status) ? status : null).map(({ publicToken, paymentToken, ...o }) => o),
      counts: shop.orderCounts(),
    });
    return true;
  }
  const om = route.match(/^shop\/orders\/(\d+)$/);
  if (om && method === 'PATCH') {
    const ok = shop.updateOrder(om[1], await readJson(req));
    json(res, ok ? 200 : 404, ok ? { ok: true } : { error: 'Sipariş bulunamadı.' });
    return true;
  }
  return false;
}
