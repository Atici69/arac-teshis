// Yasal sayfalar (/yasal/...), çerez bildirimi (/cerez.js), security.txt ve güvenlik başlıkları.
//
// Şirket bilgileri koda yazılmaz; ortam değişkenlerinden okunur. Boş bırakılanlar sayfada
// sarı işaretli "[...]" olarak görünür ki yayından önce eksik kalmasın:
//   COMPANY_NAME      Şirket unvanı / şahıs şirketinde ad soyad
//   COMPANY_ADDRESS   Açık adres
//   COMPANY_TAX       Vergi dairesi ve numarası
//   COMPANY_MERSIS    MERSİS numarası (varsa)
//   COMPANY_EMAIL     Genel iletişim e-postası
//   COMPANY_PHONE     Telefon
//   COMPANY_KEP       KEP adresi (varsa)
//   KVKK_EMAIL        KVKK başvuruları için e-posta (boşsa COMPANY_EMAIL)
//   SECURITY_EMAIL    Güvenlik açığı bildirimi için e-posta (boşsa COMPANY_EMAIL)
//   SITE_URL          Örn. https://gostergem.com.tr
//   HOSTING_INFO      Örn. "Natro Bilişim (sunucular Türkiye'de)"

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const WEB_DIR = path.join(path.dirname(fileURLToPath(import.meta.url)), 'web');
const LEGAL_DIR = path.join(WEB_DIR, 'yasal');

export const LEGAL_UPDATED = '29 Kasım 2026';

/** Sayfa adresi → başlık. Sıra, yasal sayfalar listesindeki sıradır. */
export const LEGAL_PAGES = [
  ['kvkk', 'KVKK Aydınlatma Metni'],
  ['gizlilik', 'Gizlilik Politikası'],
  ['cerez', 'Çerez Politikası'],
  ['kullanim-kosullari', 'Kullanım Koşulları'],
  ['acik-riza', 'Açık Rıza Metni'],
  ['on-bilgilendirme', 'Ön Bilgilendirme Formu'],
  ['mesafeli-satis', 'Mesafeli Satış Sözleşmesi'],
  ['iade', 'İptal, İade ve Cayma'],
  ['guvenlik', 'Bilgi Güvenliği'],
];

const FIELDS = {
  COMPANY_NAME: 'Şirket unvanı',
  COMPANY_ADDRESS: 'Açık adres',
  COMPANY_TAX: 'Vergi dairesi / no',
  COMPANY_MERSIS: 'MERSİS no',
  COMPANY_EMAIL: 'E-posta',
  COMPANY_PHONE: 'Telefon',
  COMPANY_KEP: 'KEP adresi',
  KVKK_EMAIL: 'KVKK e-posta',
  SECURITY_EMAIL: 'Güvenlik e-posta',
  SITE_URL: 'Site adresi',
  HOSTING_INFO: 'Barındırma sağlayıcısı ve sunucu konumu',
};

function esc(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
}

/** Ortam değişkenlerinden şirket bilgileri; eksikler işaretli yer tutucu olur. */
export function companyValues(env = process.env) {
  const v = {};
  for (const [k, label] of Object.entries(FIELDS)) {
    let val = (env[k] || '').trim();
    if (!val && (k === 'KVKK_EMAIL' || k === 'SECURITY_EMAIL')) val = (env.COMPANY_EMAIL || '').trim();
    v[k] = val ? esc(val) : `<mark class="todo">[${esc(label)}]</mark>`;
  }
  v.UPDATED = LEGAL_UPDATED;
  return v;
}

export function missingCompanyFields(env = process.env) {
  return ['COMPANY_NAME', 'COMPANY_ADDRESS', 'COMPANY_TAX', 'COMPANY_EMAIL', 'COMPANY_PHONE'].filter(
    (k) => !(env[k] || '').trim(),
  );
}

export function fill(template, values) {
  return template.replace(/\{\{([A-Z_]+)\}\}/g, (m, k) => (k in values ? values[k] : m));
}

/** HTML sayfalarına eklenen güvenlik başlıkları. */
export function securityHeaders(req, extra = {}) {
  const h = {
    'X-Content-Type-Options': 'nosniff',
    'X-Frame-Options': 'DENY',
    'Referrer-Policy': 'strict-origin-when-cross-origin',
    'Permissions-Policy': 'camera=(), microphone=(), payment=(), usb=(), geolocation=(self)',
    'Cross-Origin-Opener-Policy': 'same-origin',
    'Content-Security-Policy':
      "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; " +
      "connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'",
    ...extra,
  };
  if (isHttps(req)) h['Strict-Transport-Security'] = 'max-age=31536000; includeSubDomains';
  return h;
}

function isHttps(req) {
  return req?.socket?.encrypted || String(req?.headers?.['x-forwarded-proto'] || '').split(',')[0].trim() === 'https';
}

function readWeb(file) {
  return fs.readFileSync(path.join(WEB_DIR, file), 'utf8');
}

export function renderPage(slug, env) {
  const values = companyValues(env);
  const layout = readWeb('yasal/_sablon.html');
  const nav = LEGAL_PAGES.map(([s, t]) =>
    `<a href="/yasal/${s}"${s === slug ? ' aria-current="page"' : ''}>${t}</a>`).join('\n');
  let title;
  let body;
  if (slug === '') {
    title = 'Yasal Bilgiler';
    body = `<h1>Yasal Bilgiler</h1>
<p class="lead">Göstergem'i kullanırken haklarını ve verilerinin nasıl işlendiğini anlatan metinler.</p>
<ul class="cards">${LEGAL_PAGES.map(([s, t]) => `<li><a href="/yasal/${s}">${t}</a></li>`).join('')}</ul>
<h2>Satıcı / Veri sorumlusu bilgileri</h2>
<dl class="kunye">
<dt>Unvan</dt><dd>{{COMPANY_NAME}}</dd>
<dt>Adres</dt><dd>{{COMPANY_ADDRESS}}</dd>
<dt>Vergi dairesi / no</dt><dd>{{COMPANY_TAX}}</dd>
<dt>MERSİS no</dt><dd>{{COMPANY_MERSIS}}</dd>
<dt>E-posta</dt><dd>{{COMPANY_EMAIL}}</dd>
<dt>Telefon</dt><dd>{{COMPANY_PHONE}}</dd>
<dt>KEP</dt><dd>{{COMPANY_KEP}}</dd>
</dl>`;
  } else {
    const page = LEGAL_PAGES.find(([s]) => s === slug);
    if (!page) return null;
    title = page[1];
    body = readWeb(`yasal/${slug}.html`);
  }
  return fill(fill(layout, { TITLE: esc(title), NAV: nav, CONTENT: body }), values);
}

/**
 * Yasal sayfaları ve ilgili dosyaları sunar. İşlediyse true döner.
 */
export function handleLegal(req, res, urlPath, env = process.env) {
  if (req.method !== 'GET' && req.method !== 'HEAD') return false;
  const send = (status, type, body, extra = {}) => {
    res.writeHead(status, { 'Content-Type': type, 'Cache-Control': 'public, max-age=300', ...securityHeaders(req, extra) });
    res.end(req.method === 'HEAD' ? undefined : body);
    return true;
  };

  if (urlPath === '/yasal.css') return send(200, 'text/css; charset=utf-8', readWeb('yasal.css'));
  // Çerez bildirimi başka bir alan adındaki Flutter web uygulamasından da yüklenebilsin.
  if (urlPath === '/cerez.js') {
    return send(200, 'text/javascript; charset=utf-8', readWeb('cerez.js'), {
      'Access-Control-Allow-Origin': '*',
      'Cross-Origin-Resource-Policy': 'cross-origin',
    });
  }
  if (urlPath === '/.well-known/security.txt') {
    const v = companyValues(env);
    const strip = (s) => s.replace(/<[^>]+>/g, '');
    const expires = new Date(Date.now() + 365 * 864e5).toISOString().slice(0, 10);
    const site = strip(v.SITE_URL).startsWith('http') ? strip(v.SITE_URL) : '';
    return send(200, 'text/plain; charset=utf-8', [
      `Contact: mailto:${strip(v.SECURITY_EMAIL)}`,
      `Expires: ${expires}T00:00:00.000Z`,
      'Preferred-Languages: tr, en',
      site ? `Policy: ${site}/yasal/guvenlik` : 'Policy: /yasal/guvenlik',
      '',
    ].join('\n'));
  }

  const m = /^\/yasal(?:\/([a-z-]*))?\/?$/.exec(urlPath);
  if (!m) return false;
  const html = renderPage(m[1] || '', env);
  if (html === null) return false;
  return send(200, 'text/html; charset=utf-8', html);
}
