// Araç raporu linkleri (/rapor/:id), doğrulanmış çözümler ve servis teklif istekleri.
// Hepsi aynı SQLite veritabanını kullanır; tablolar burada oluşturulur.
import crypto from 'node:crypto';

import { securityHeaders } from './legal.js';

const SCHEMA = `
CREATE TABLE IF NOT EXISTS reports (
  id TEXT PRIMARY KEY,
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  data TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS fixes (
  id INTEGER PRIMARY KEY,
  ts INTEGER NOT NULL,
  code TEXT NOT NULL,
  fix TEXT NOT NULL,
  device TEXT
);
CREATE INDEX IF NOT EXISTS fixes_code ON fixes(code);
CREATE TABLE IF NOT EXISTS quotes (
  id INTEGER PRIMARY KEY,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'new',   -- new | sent | done | cancelled
  kind TEXT NOT NULL DEFAULT 'quote',   -- quote (teklif) | price (fiyat kontrolü) | ask (ustaya sor) | order (adaptör siparişi)
  name TEXT,
  phone TEXT NOT NULL,
  city TEXT,
  district TEXT,
  vehicle TEXT,
  subject TEXT NOT NULL,
  detail TEXT,
  price_try INTEGER,
  device TEXT,
  admin_note TEXT
);
CREATE INDEX IF NOT EXISTS quotes_status ON quotes(status);
`;

const clip = (v, n) => (v == null ? '' : String(v).slice(0, n));
const CODE_RE = /^[PCBU][0-3][0-9A-F]{3}$/;
const DAY = 24 * 3600 * 1000;

/** Teşhiste önerilecek sabit çözüm listesi (kullanıcı serbest metin de yazabilir). */
export const FIX_OPTIONS = [
  'Buji', 'Ateşleme bobini', 'Enjektör', 'Sensör değişimi', 'Kablo / soket onarımı', 'Vakum / hava kaçağı',
  'Termostat', 'Katalizör', 'DPF temizliği / rejenerasyon', 'EGR temizliği', 'Turbo hortumu', 'Akü',
  'Alternatör', 'Yazılım güncelleme', 'Sadece kod silindi', 'Diğer',
];

export class FeatureError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

export function initFeatures(db) {
  db.exec(SCHEMA);
  const st = {
    addReport: db.prepare('INSERT INTO reports (id, created_at, expires_at, data) VALUES (?, ?, ?, ?)'),
    getReport: db.prepare('SELECT * FROM reports WHERE id = ? AND expires_at > ?'),
    purge: db.prepare('DELETE FROM reports WHERE expires_at <= ?'),
    addFix: db.prepare('INSERT INTO fixes (ts, code, fix, device) VALUES (?, ?, ?, ?)'),
    fixStats: db.prepare('SELECT fix, COUNT(*) AS n FROM fixes WHERE code = ? GROUP BY fix ORDER BY n DESC LIMIT 6'),
    fixTotal: db.prepare('SELECT COUNT(*) AS n FROM fixes WHERE code = ?'),
    addQuote: db.prepare(`INSERT INTO quotes (created_at, updated_at, kind, name, phone, city, district, vehicle, subject, detail,
      price_try, device) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`),
    listQuotes: db.prepare('SELECT * FROM quotes ORDER BY CASE status WHEN \'new\' THEN 0 ELSE 1 END, created_at DESC LIMIT 300'),
    countNewQuotes: db.prepare("SELECT COUNT(*) AS n FROM quotes WHERE status = 'new'"),
  };

  return {
    // ---------------------------------------------------------------- rapor linki
    createReport(body) {
      const v = body?.vehicle || {};
      const entries = Array.isArray(body?.entries) ? body.entries.slice(0, 40) : [];
      const data = {
        vehicle: {
          name: clip(v.name, 80),
          year: Number.isInteger(v.year) ? v.year : null,
          fuel: clip(v.fuel, 30),
          km: Number.isFinite(v.km) ? Math.round(v.km) : null,
          ecuKm: Number.isFinite(v.ecuKm) ? Math.round(v.ecuKm) : null,
          plate: clip(v.plate, 12),
        },
        by: clip(body?.by, 80), // usta modunda servis adı
        entries: entries.map((e) => ({
          at: clip(e?.at, 30),
          title: clip(e?.title, 140),
          detail: clip(e?.detail, 600),
          km: Number.isFinite(e?.km) ? Math.round(e.km) : null,
          level: ['urgent', 'watch', 'info', 'ok'].includes(e?.level) ? e.level : 'ok',
        })),
      };
      if (JSON.stringify(data).length > 60000) throw new FeatureError(413, 'Rapor çok büyük.');
      const id = crypto.randomBytes(9).toString('base64url');
      const now = Date.now();
      st.purge.run(now);
      st.addReport.run(id, now, now + 180 * DAY, JSON.stringify(data));
      return { ok: true, id, path: `/rapor/${id}`, expiresInDays: 180 };
    },

    getReport(id) {
      const row = st.getReport.get(String(id), Date.now());
      return row ? { createdAt: row.created_at, ...JSON.parse(row.data) } : null;
    },

    // ---------------------------------------------------------------- doğrulanmış çözümler
    addFix(body) {
      const code = String(body?.code || '').toUpperCase();
      if (!CODE_RE.test(code)) throw new FeatureError(400, 'Geçersiz arıza kodu.');
      const fix = clip(body?.fix, 60).trim();
      if (fix.length < 2) throw new FeatureError(400, 'Çözümü yazın.');
      st.addFix.run(Date.now(), code, fix, clip(body?.device, 64));
      return { ok: true };
    },

    fixStats(body) {
      const code = String(body?.code || '').toUpperCase();
      if (!CODE_RE.test(code)) throw new FeatureError(400, 'Geçersiz arıza kodu.');
      const total = Number(st.fixTotal.get(code).n);
      // Az sayıda kayıtla yüzde göstermek yanıltıcı olur.
      if (total < 5) return { code, total, fixes: [], options: FIX_OPTIONS };
      const fixes = st.fixStats.all(code).map((r) => ({ fix: r.fix, count: Number(r.n), pct: Math.round((Number(r.n) * 100) / total) }));
      return { code, total, fixes, options: FIX_OPTIONS };
    },

    // ---------------------------------------------------------------- teklif istekleri
    addQuote(body) {
      const kind = ['quote', 'price', 'ask', 'order'].includes(body?.kind) ? body.kind : 'quote';
      const phone = String(body?.phone || '').replace(/[^\d+ ]/g, '').trim();
      if (phone.replace(/\D/g, '').length < 10) throw new FeatureError(400, 'Geçerli bir telefon numarası yazın.');
      const subject = clip(body?.subject, 200).trim();
      if (subject.length < 3) throw new FeatureError(400, 'Konuyu yazın.');
      if (body?.website) return { ok: true }; // bot tuzağı
      const price = Number(body?.priceTry);
      const now = Date.now();
      const r = st.addQuote.run(now, now, kind, clip(body?.name, 80), phone.slice(0, 30), clip(body?.city, 40), clip(body?.district, 60),
        clip(body?.vehicle, 120), subject, clip(body?.detail, 2000), Number.isFinite(price) && price > 0 ? Math.round(price) : null,
        clip(body?.device, 64));
      return { ok: true, id: Number(r.lastInsertRowid) };
    },

    listQuotes() {
      return st.listQuotes.all().map((r) => ({
        id: r.id, createdAt: r.created_at, updatedAt: r.updated_at, status: r.status, kind: r.kind, name: r.name, phone: r.phone,
        city: r.city, district: r.district, vehicle: r.vehicle, subject: r.subject, detail: r.detail, priceTry: r.price_try,
        adminNote: r.admin_note,
      }));
    },

    newQuoteCount() {
      return Number(st.countNewQuotes.get().n);
    },

    updateQuote(id, patch) {
      const status = ['new', 'sent', 'done', 'cancelled'].includes(patch?.status) ? patch.status : null;
      const note = patch?.adminNote === undefined ? null : clip(patch.adminNote, 1000);
      const r = db
        .prepare('UPDATE quotes SET updated_at = ?, status = COALESCE(?, status), admin_note = COALESCE(?, admin_note) WHERE id = ?')
        .run(Date.now(), status, note, Number(id));
      return { ok: r.changes > 0 };
    },
  };
}

// ------------------------------------------------------------------ rapor sayfası

function esc(s) {
  return String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
}

const fmtKm = (n) => (n == null ? '' : `${String(n).replace(/\B(?=(\d{3})+(?!\d))/g, '.')} km`);
const fmtDate = (iso) => {
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? '' : d.toLocaleDateString('tr-TR', { timeZone: 'Europe/Istanbul' });
};

export function renderReport(r) {
  const v = r.vehicle || {};
  const title = [v.name || 'Araç', v.year].filter(Boolean).join(' ');
  const plate = v.plate ? `${esc(v.plate.slice(0, 2))} *** ${esc(v.plate.slice(-2))}` : '';
  const kmWarn = v.km && v.ecuKm && Math.abs(v.km - v.ecuKm) > 1000;
  // CSP satır içi stile izin vermez; renkler sınıfla verilir.
  const rows = (r.entries || []).map((e) => `
    <li><span class="dot lv-${['urgent', 'watch', 'info'].includes(e.level) ? e.level : 'ok'}"></span>
      <div><strong>${esc(e.title)}</strong><small>${esc(fmtDate(e.at))}${e.km ? ' · ' + esc(fmtKm(e.km)) : ''}</small>
      ${e.detail ? `<p>${esc(e.detail).replace(/\n/g, '<br>')}</p>` : ''}</div></li>`).join('');
  return `<!doctype html>
<html lang="tr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)} · Göstergem araç raporu</title>
<meta name="robots" content="noindex">
<link rel="stylesheet" href="/yasal.css">
</head><body>
<header class="top"><a class="brand" href="/yasal"><span>Göstergem</span></a></header>
<div class="layout"><main class="doc">
<p class="lead">Araç sağlık raporu${r.by ? ` · ${esc(r.by)}` : ''}</p>
<h1>${esc(title)}</h1>
<dl class="kunye">
<dt>Yakıt</dt><dd>${esc(v.fuel || '-')}</dd>
${plate ? `<dt>Plaka</dt><dd>${plate}</dd>` : ''}
<dt>Gösterge km</dt><dd>${esc(fmtKm(v.km) || '-')}</dd>
<dt>Motor beyni km</dt><dd>${esc(fmtKm(v.ecuKm) || 'okunamadı')}${kmWarn ? ' <mark class="todo">göstergeyle tutmuyor</mark>' : ''}</dd>
<dt>Rapor tarihi</dt><dd>${esc(fmtDate(new Date(r.createdAt).toISOString()))}</dd>
</dl>
<h2>Kayıtlar</h2>
<ul class="report">${rows || '<li>Kayıt yok.</li>'}</ul>
<p class="note">Bu rapor araç sahibinin telefonundaki Göstergem kayıtlarından oluşturuldu. Kayıtlar araç sahibi tarafından seçilebilir;
ekspertiz raporu yerine geçmez. Satın almadan önce bağımsız bir ekspertiz yaptırmanız önerilir.</p>
</main></div>
</body></html>`;
}

/** /rapor/:id sayfasını sunar. İşlediyse true döner. */
export function handleReportPage(req, res, urlPath, features) {
  const m = /^\/rapor\/([A-Za-z0-9_-]{6,30})\/?$/.exec(urlPath);
  if (!m || (req.method !== 'GET' && req.method !== 'HEAD')) return false;
  const r = features.getReport(m[1]);
  const html = r
    ? renderReport(r)
    : '<!doctype html><html lang="tr"><head><meta charset="utf-8"><title>Rapor bulunamadı</title><link rel="stylesheet" href="/yasal.css"></head><body><div class="layout"><main class="doc"><h1>Rapor bulunamadı</h1><p>Linkin süresi dolmuş ya da hatalı olabilir.</p></main></div></body></html>';
  res.writeHead(r ? 200 : 404, { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store', ...securityHeaders(req) });
  res.end(req.method === 'HEAD' ? undefined : html);
  return true;
}
