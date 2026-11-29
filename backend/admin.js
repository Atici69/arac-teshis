// Yönetim paneli: giriş, oturum ve /admin/api/* uçları.
// Şifre: ADMIN_PASSWORD (en az 10 karakter). Tanımlı değilse panel kapalıdır.
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const WEB_DIR = path.join(path.dirname(fileURLToPath(import.meta.url)), 'web');
const SESSION_HOURS = 12;
const COOKIE = 'at_admin';

// Oturum imza anahtarı: ADMIN_SESSION_SECRET verilmezse her açılışta yeni üretilir
// (sunucu yeniden başlayınca tekrar giriş gerekir).
const SECRET = process.env.ADMIN_SESSION_SECRET || crypto.randomBytes(32).toString('hex');

const sha = (s) => crypto.createHash('sha256').update(String(s)).digest();
const sign = (v) => crypto.createHmac('sha256', SECRET).update(v).digest('base64url');

function adminPassword() {
  const p = process.env.ADMIN_PASSWORD || '';
  return p.length >= 10 ? p : null;
}

function passwordOk(given) {
  const real = adminPassword();
  if (!real) return false;
  return crypto.timingSafeEqual(sha(given), sha(real));
}

function makeToken() {
  const exp = String(Date.now() + SESSION_HOURS * 3600 * 1000);
  return `${exp}.${sign(exp)}`;
}

function tokenOk(token) {
  if (!token || !token.includes('.')) return false;
  const [exp, mac] = token.split('.');
  const good = sign(exp);
  if (mac.length !== good.length || !crypto.timingSafeEqual(Buffer.from(mac), Buffer.from(good))) return false;
  return Number(exp) > Date.now();
}

function getCookie(req, name) {
  const raw = req.headers.cookie || '';
  for (const part of raw.split(';')) {
    const [k, ...v] = part.trim().split('=');
    if (k === name) return decodeURIComponent(v.join('='));
  }
  return null;
}

function isHttps(req) {
  return req.socket.encrypted || String(req.headers['x-forwarded-proto'] || '').split(',')[0].trim() === 'https';
}

// Giriş denemesi sınırı: IP başına 15 dakikada 8 yanlış deneme.
const fails = new Map();
function loginBlocked(ip) {
  const now = Date.now();
  const list = (fails.get(ip) || []).filter((t) => now - t < 15 * 60 * 1000);
  fails.set(ip, list);
  return list.length >= 8;
}

const SECURITY_HEADERS = {
  'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY',
  'Referrer-Policy': 'same-origin',
  'Cache-Control': 'no-store',
  'Content-Security-Policy':
    "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'",
};

const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8' };

/** web/ klasöründen yalnızca adı listede olan dosyaları sunar. */
export function serveStatic(res, file) {
  const allowed = new Set(['admin.html', 'admin.js', 'style.css', 'servis-basvuru.html', 'basvuru.js']);
  if (!allowed.has(file)) return false;
  const body = fs.readFileSync(path.join(WEB_DIR, file));
  res.writeHead(200, { 'Content-Type': MIME[path.extname(file)], ...SECURITY_HEADERS });
  res.end(body);
  return true;
}

function json(res, status, data, extra = {}) {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', ...SECURITY_HEADERS, ...extra });
  res.end(JSON.stringify(data));
}

/**
 * /admin ve /admin/api/* isteklerini işler. İşlediyse true döner.
 * readJson: gövdeyi okuyan fonksiyon; ip: istemci IP'si.
 */
export async function handleAdmin(req, res, urlPath, { store, readJson, ip, features }) {
  if (urlPath === '/admin' || urlPath === '/admin/') {
    if (!adminPassword()) {
      res.writeHead(503, { 'Content-Type': 'text/plain; charset=utf-8', ...SECURITY_HEADERS });
      res.end('Yönetim paneli kapalı: sunucuda ADMIN_PASSWORD (en az 10 karakter) tanımlanmalı.');
      return true;
    }
    return serveStatic(res, 'admin.html');
  }
  if (urlPath === '/admin/admin.js') return serveStatic(res, 'admin.js');
  if (urlPath === '/admin/style.css') return serveStatic(res, 'style.css');
  if (!urlPath.startsWith('/admin/api/')) return false;

  const route = urlPath.slice('/admin/api/'.length);
  const method = req.method;

  // CSRF koruması: SameSite=Strict çerez + JSON gövde + özel başlık zorunlu.
  if (method !== 'GET' && req.headers['x-admin'] !== '1') {
    json(res, 403, { error: 'Geçersiz istek.' });
    return true;
  }

  if (route === 'login' && method === 'POST') {
    if (!adminPassword()) return json(res, 503, { error: 'Panel kapalı.' }), true;
    if (loginBlocked(ip)) return json(res, 429, { error: 'Çok fazla deneme. 15 dakika sonra tekrar deneyin.' }), true;
    const body = await readJson(req);
    if (!passwordOk(String(body.password || ''))) {
      fails.get(ip).push(Date.now());
      json(res, 401, { error: 'Şifre yanlış.' });
      return true;
    }
    fails.delete(ip);
    const cookie = `${COOKIE}=${makeToken()}; HttpOnly; SameSite=Strict; Path=/admin; Max-Age=${SESSION_HOURS * 3600}${isHttps(req) ? '; Secure' : ''}`;
    json(res, 200, { ok: true }, { 'Set-Cookie': cookie });
    return true;
  }

  if (route === 'logout' && method === 'POST') {
    json(res, 200, { ok: true }, { 'Set-Cookie': `${COOKIE}=; HttpOnly; SameSite=Strict; Path=/admin; Max-Age=0` });
    return true;
  }

  if (!tokenOk(getCookie(req, COOKIE))) {
    json(res, 401, { error: 'Oturum yok veya süresi doldu.' });
    return true;
  }

  // -------------------------------------------------------------- oturum açık
  const url = new URL(req.url, 'http://x');

  if (route === 'session' && method === 'GET') return json(res, 200, { ok: true }), true;

  if (route === 'summary' && method === 'GET') {
    const days = Math.min(Math.max(Number(url.searchParams.get('days')) || 30, 1), 365);
    json(res, 200, store.summary(days));
    return true;
  }

  if (route === 'services' && method === 'GET') {
    const status = url.searchParams.get('status');
    json(res, 200, { services: store.listServices(['pending', 'approved', 'rejected'].includes(status) ? status : null) });
    return true;
  }

  if (route === 'services' && method === 'POST') {
    const b = await readJson(req);
    if (!String(b.name || '').trim()) return json(res, 400, { error: 'Servis adı gerekli.' }), true;
    const id = store.addService(b, { source: 'admin', status: b.status || 'approved' });
    json(res, 200, { id });
    return true;
  }

  const svc = route.match(/^services\/(\d+)$/);
  if (svc && method === 'PATCH') {
    const ok = store.updateService(svc[1], await readJson(req));
    json(res, ok ? 200 : 404, ok ? { ok: true } : { error: 'Servis bulunamadı.' });
    return true;
  }

  if (route === 'feedback' && method === 'GET') {
    const status = url.searchParams.get('status');
    json(res, 200, { feedback: store.listFeedback(['new', 'done'].includes(status) ? status : null) });
    return true;
  }

  const fb = route.match(/^feedback\/(\d+)$/);
  if (fb && method === 'PATCH') {
    const ok = store.setFeedbackStatus(fb[1], (await readJson(req)).status);
    json(res, ok ? 200 : 404, ok ? { ok: true } : { error: 'Kayıt bulunamadı.' });
    return true;
  }

  // Teklif istekleri, fiyat kontrolleri ve "ustaya sor" mesajları
  if (route === 'quotes' && method === 'GET' && features) {
    json(res, 200, { quotes: features.listQuotes(), open: features.newQuoteCount() });
    return true;
  }
  const qt = route.match(/^quotes\/(\d+)$/);
  if (qt && method === 'PATCH' && features) {
    const r = features.updateQuote(qt[1], await readJson(req));
    json(res, r.ok ? 200 : 404, r.ok ? r : { error: 'Kayıt bulunamadı.' });
    return true;
  }

  json(res, 404, { error: 'Bulunamadı.' });
  return true;
}
