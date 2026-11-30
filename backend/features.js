// Araç raporu linkleri (/rapor/:id), doğrulanmış çözümler ve servis teklif istekleri.
// Hepsi aynı SQLite veritabanını kullanır; tablolar burada oluşturulur.
import crypto from 'node:crypto';
import fs from 'node:fs';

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

const LOGO = (c = '#0f1b2d') => `<svg width="26" height="26" viewBox="0 0 28 28" aria-hidden="true"><circle cx="14" cy="14" r="12" fill="none" stroke="${c}" stroke-width="1.6"/><path d="M14 14 L20 8" stroke="#f5a623" stroke-width="2.2" stroke-linecap="round"/><circle cx="14" cy="14" r="2" fill="${c}"/></svg>`;

/** Müşteriye / alıcıya gösterilen rapor sayfası. [demo] true ise üstte "örnek" bandı çıkar. */
export function renderReport(r, { demo = false } = {}) {
  const v = r.vehicle || {};
  const title = v.name || 'Araç';
  const plate = v.plate ? `${esc(v.plate.slice(0, 2))} *** ${esc(v.plate.slice(-2))}` : '-';
  const kmKnown = v.km && v.ecuKm;
  const kmWarn = kmKnown && Math.abs(v.km - v.ecuKm) > 1000;
  const entries = r.entries || [];
  const level = (e) => (['urgent', 'watch', 'info'].includes(e.level) ? e.level : 'ok');
  const urgent = entries.filter((e) => level(e) === 'urgent').length;
  const watch = entries.filter((e) => level(e) === 'watch').length + (kmWarn ? 1 : 0);
  const okCount = entries.length - urgent - entries.filter((e) => level(e) === 'watch').length;
  const status = urgent
    ? ['urgent', '!', `Acil ilgilenilmesi gereken ${urgent} konu var`, 'Aşağıda kırmızı işaretli kayıtlar güvenliği veya motoru etkileyebilir.']
    : watch
      ? ['watch', '!', `Takip edilmesi gereken ${watch} konu var`, 'Acil değil ama yakın zamanda kontrol ettirilmesi önerilir.']
      : ['ok', '✓', 'Önemli bir sorun görünmüyor', 'Yapılan kontrollerde acil veya takip gerektiren bir kayıt yok.'];
  const rows = entries.map((e) => `
    <div class="row"><span class="dot lv-${level(e)}"></span>
      <div><strong>${esc(e.title)}</strong><small>${esc(fmtDate(e.at))}${e.km ? ' · ' + esc(fmtKm(e.km)) : ''}</small>
      ${e.detail ? `<p>${esc(e.detail).replace(/\n/g, '<br>')}</p>` : ''}</div></div>`).join('');
  const reportDate = fmtDate(new Date(r.createdAt || Date.now()).toISOString());
  return `<!doctype html>
<html lang="tr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)} · ${r.by ? esc(r.by) : 'Göstergem'} araç raporu</title>
<meta name="robots" content="noindex">
<link rel="stylesheet" href="/rapor.css">
</head><body><div class="wrap">
${demo ? '<div class="demo">ÖRNEK RAPOR · Bilgiler temsilidir</div>' : ''}
<div class="top">
  <div class="by">${LOGO()}<div><div class="name">${r.by ? esc(r.by) : 'Göstergem'}</div><div class="sub">Araç sağlık raporu · ${esc(reportDate)}</div></div></div>
</div>
<section class="hero">
  <div class="k">Araç</div>
  <h1>${esc(title)}</h1>
  <div class="meta">${[v.year, v.fuel].filter(Boolean).map(esc).join(' · ')}</div>
  <div class="grid">
    <div class="cell"><div class="l">Plaka</div><div class="v">${plate}</div></div>
    <div class="cell"><div class="l">Kilometre</div><div class="v">${esc(fmtKm(v.km) || '-')}</div></div>
    <div class="cell"><div class="l">Rapor tarihi</div><div class="v">${esc(reportDate)}</div></div>
  </div>
</section>
<div class="status ${status[0]}"><span class="ic">${status[1]}</span><div><div class="t">${status[2]}</div><div class="d">${status[3]}</div></div></div>
<div class="counts">
  <div class="count urgent"><div class="n">${urgent}</div><div class="l">Acil</div></div>
  <div class="count watch"><div class="n">${watch}</div><div class="l">Takip</div></div>
  <div class="count ok"><div class="n">${Math.max(0, okCount)}</div><div class="l">Sorunsuz / bilgi</div></div>
</div>
<section class="card">
  <h2>Kilometre kontrolü</h2>
  <div class="kv"><span>Gösterge</span><span>${esc(fmtKm(v.km) || '-')}</span></div>
  <div class="kv"><span>Motor beyni kaydı</span><span>${esc(fmtKm(v.ecuKm) || 'okunamadı')}</span></div>
  <div class="kv"><span>Sonuç</span><span>${kmKnown ? (kmWarn ? '<span class="pill bad">Tutmuyor</span>' : '<span class="pill good">Tutarlı</span>') : 'Karşılaştırılamadı'}</span></div>
</section>
<section class="card">
  <h2>Kontrol ve onarım kayıtları</h2>
  ${rows || '<div class="row">Kayıt yok.</div>'}
</section>
<div class="foot">
  ${r.by
    ? `Bu rapor ${esc(r.by)} tarafından Göstergem ile yapılan kontrollerden oluşturulmuştur. Arıza kodları ve ölçümler aracın beyninden okunmuştur; sonuçlar ön bilgilendirme amaçlıdır, kesin teşhis ve fiyat servis tarafından verilir.`
    : 'Bu rapor araç sahibinin telefonundaki Göstergem kayıtlarından oluşturulmuştur. Kayıtlar araç sahibi tarafından seçilebilir; ekspertiz raporu yerine geçmez. Satın almadan önce bağımsız bir ekspertiz yaptırmanız önerilir.'}
  <div class="made">${LOGO('#5b6779')}<span>Göstergem ile oluşturuldu</span></div>
</div>
</div></body></html>`;
}

/** /rapor/ornek adresinde gösterilen örnek (usta modunda müşteriye giden rapor). */
export const SAMPLE_REPORT = {
  createdAt: Date.UTC(2026, 10, 30, 9, 0),
  by: 'Usta Oto Elektrik',
  vehicle: { name: 'Fiat Egea 1.3 Multijet', year: 2019, fuel: 'Dizel', km: 85400, ecuKm: 85412, plate: '34ABC123' },
  entries: [
    { at: '2026-11-30T09:20:00Z', km: 85400, level: 'urgent', title: 'P0401 · EGR akışı yetersiz',
      detail: 'EGR valfi kurum nedeniyle yeterli açılmıyor. Çekişte düşme ve siyah duman yapabilir; uzun süre böyle kullanmak DPF\'yi tıkar.' },
    { at: '2026-11-30T09:20:00Z', km: 85400, level: 'watch', title: 'P2002 · DPF verimi eşik altında',
      detail: 'Partikül filtresi doluluğu yüksek. Rejenerasyon (yanma) yapıldı; 300 km sonra tekrar kontrol önerilir.' },
    { at: '2026-11-30T09:35:00Z', km: 85400, level: 'ok', title: 'Akü testi · 12,5 V dinlenme, 14,1 V şarj',
      detail: 'Akü iyi durumda. Şarj sistemi normal çalışıyor.' },
    { at: '2026-11-30T09:40:00Z', km: 85400, level: 'ok', title: 'Muayene ön kontrolü · 1 uyarı',
      detail: 'Arıza lambası EGR arızası giderilince sönecek. Emisyon hazırlık testlerinden 1 tanesi tamamlanmamış (kod silindiği için normal).' },
    { at: '2026-11-30T10:30:00Z', km: 85412, level: 'info', title: 'Onarım · EGR valfi temizlendi, DPF rejenerasyonu yapıldı',
      detail: 'Arıza kodları silindi. Test sürüşünde motor sıcaklığı 92 °C, şarj voltajı normal.' },
  ],
};

/** /rapor/:id sayfasını sunar. İşlediyse true döner. */
export function handleReportPage(req, res, urlPath, features) {
  if (urlPath === '/rapor.css' && (req.method === 'GET' || req.method === 'HEAD')) {
    res.writeHead(200, { 'Content-Type': 'text/css; charset=utf-8', 'Cache-Control': 'public, max-age=300', ...securityHeaders(req) });
    res.end(req.method === 'HEAD' ? undefined : fs.readFileSync(new URL('./web/rapor.css', import.meta.url), 'utf8'));
    return true;
  }
  const m = /^\/rapor\/([A-Za-z0-9_-]{5,30})\/?$/.exec(urlPath);
  if (!m || (req.method !== 'GET' && req.method !== 'HEAD')) return false;
  const sample = m[1] === 'ornek';
  const r = sample ? SAMPLE_REPORT : features.getReport(m[1]);
  const html = r
    ? renderReport(r, { demo: sample })
    : '<!doctype html><html lang="tr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Rapor bulunamadı</title><link rel="stylesheet" href="/rapor.css"></head><body><div class="wrap"><h1>Rapor bulunamadı</h1><p>Linkin süresi dolmuş ya da hatalı olabilir.</p></div></body></html>';
  res.writeHead(r ? 200 : 404, { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store', ...securityHeaders(req) });
  res.end(req.method === 'HEAD' ? undefined : html);
  return true;
}
