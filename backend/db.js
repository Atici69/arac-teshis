// Veritabanı: Node'un yerleşik SQLite'ı (ek paket gerekmez, tek dosya).
// Yol: DB_PATH (varsayılan ./data/arac-teshis.db). Testlerde ':memory:'.
import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';

const SCHEMA = `
CREATE TABLE IF NOT EXISTS events (
  id INTEGER PRIMARY KEY,
  ts INTEGER NOT NULL,            -- ms
  day TEXT NOT NULL,              -- YYYY-MM-DD (Türkiye saati)
  type TEXT NOT NULL,
  device TEXT,
  platform TEXT,
  code TEXT,
  category TEXT
);
CREATE INDEX IF NOT EXISTS events_day ON events(day);
CREATE INDEX IF NOT EXISTS events_type_day ON events(type, day);

CREATE TABLE IF NOT EXISTS usage (
  id INTEGER PRIMARY KEY,
  ts INTEGER NOT NULL,
  day TEXT NOT NULL,
  kind TEXT NOT NULL,             -- ai | places_search | places_details
  input_tokens INTEGER DEFAULT 0,
  output_tokens INTEGER DEFAULT 0,
  cost_usd REAL NOT NULL DEFAULT 0,
  cached INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS usage_day ON usage(day);

CREATE TABLE IF NOT EXISTS services (
  id INTEGER PRIMARY KEY,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',   -- pending | approved | rejected
  featured INTEGER NOT NULL DEFAULT 0,
  source TEXT NOT NULL DEFAULT 'application', -- application | admin
  name TEXT NOT NULL,
  contact_name TEXT,
  phone TEXT,
  address TEXT,
  city TEXT,
  district TEXT,
  lat REAL,
  lng REAL,
  categories TEXT NOT NULL DEFAULT 'genel', -- virgülle ayrılmış
  brands TEXT,
  note TEXT,
  admin_note TEXT
);
CREATE INDEX IF NOT EXISTS services_status ON services(status);

CREATE TABLE IF NOT EXISTS feedback (
  id INTEGER PRIMARY KEY,
  ts INTEGER NOT NULL,
  day TEXT NOT NULL,
  device TEXT,
  kind TEXT NOT NULL,             -- code | photo | symptom | app
  code TEXT,
  helpful INTEGER,                -- 1 evet, 0 hayır, NULL yok
  comment TEXT,
  status TEXT NOT NULL DEFAULT 'new' -- new | done
);
CREATE INDEX IF NOT EXISTS feedback_status ON feedback(status);
`;

/** Türkiye saatine göre gün (UTC+3, yaz saati yok). */
export function trDay(ms = Date.now()) {
  return new Date(ms + 3 * 3600 * 1000).toISOString().slice(0, 10);
}

export function openDb(file = process.env.DB_PATH || './data/arac-teshis.db') {
  if (file !== ':memory:') fs.mkdirSync(path.dirname(path.resolve(file)), { recursive: true });
  const db = new DatabaseSync(file);
  db.exec('PRAGMA journal_mode = WAL; PRAGMA busy_timeout = 3000;');
  db.exec(SCHEMA);
  return db;
}

const clip = (v, n) => (v == null ? null : String(v).slice(0, n));

export function makeStore(db) {
  const st = {
    event: db.prepare('INSERT INTO events (ts, day, type, device, platform, code, category) VALUES (?, ?, ?, ?, ?, ?, ?)'),
    usage: db.prepare('INSERT INTO usage (ts, day, kind, input_tokens, output_tokens, cost_usd, cached) VALUES (?, ?, ?, ?, ?, ?, ?)'),
    feedback: db.prepare('INSERT INTO feedback (ts, day, device, kind, code, helpful, comment) VALUES (?, ?, ?, ?, ?, ?, ?)'),
  };

  return {
    db,

    addEvent({ type, device, platform, code, category }) {
      const now = Date.now();
      st.event.run(now, trDay(now), clip(type, 40), clip(device, 64), clip(platform, 16), clip(code, 8), clip(category, 20));
    },

    addUsage({ kind, inputTokens = 0, outputTokens = 0, costUsd = 0, cached = false }) {
      const now = Date.now();
      st.usage.run(now, trDay(now), kind, inputTokens, outputTokens, costUsd, cached ? 1 : 0);
    },

    addFeedback({ device, kind, code, helpful, comment }) {
      const now = Date.now();
      const h = helpful === true ? 1 : helpful === false ? 0 : null;
      return st.feedback.run(now, trDay(now), clip(device, 64), kind, clip(code, 8), h, clip(comment, 1000)).lastInsertRowid;
    },

    // ------------------------------------------------------------ servisler

    addService(s, { source = 'application', status = 'pending' } = {}) {
      const now = Date.now();
      const r = db
        .prepare(`INSERT INTO services (created_at, updated_at, status, featured, source, name, contact_name, phone, address,
                  city, district, lat, lng, categories, brands, note)
                  VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`)
        .run(now, now, status, s.featured ? 1 : 0, source, clip(s.name, 120), clip(s.contactName, 80), clip(s.phone, 30),
          clip(s.address, 300), clip(s.city, 40), clip(s.district, 60), s.lat ?? null, s.lng ?? null,
          clip(s.categories || 'genel', 200), clip(s.brands, 200), clip(s.note, 1000));
      return Number(r.lastInsertRowid);
    },

    updateService(id, patch) {
      const allowed = {
        status: 'status', featured: 'featured', name: 'name', contactName: 'contact_name', phone: 'phone',
        address: 'address', city: 'city', district: 'district', lat: 'lat', lng: 'lng', categories: 'categories',
        brands: 'brands', adminNote: 'admin_note',
      };
      const sets = [];
      const vals = [];
      for (const [k, col] of Object.entries(allowed)) {
        if (patch[k] === undefined) continue;
        let v = patch[k];
        if (k === 'featured') v = v ? 1 : 0;
        if (k === 'status' && !['pending', 'approved', 'rejected'].includes(v)) continue;
        if ((k === 'lat' || k === 'lng') && v !== null && !Number.isFinite(Number(v))) continue;
        if (k === 'lat' || k === 'lng') v = v === null || v === '' ? null : Number(v);
        sets.push(`${col} = ?`);
        vals.push(typeof v === 'string' ? v.slice(0, 1000) : v);
      }
      if (!sets.length) return false;
      sets.push('updated_at = ?');
      vals.push(Date.now(), Number(id));
      return db.prepare(`UPDATE services SET ${sets.join(', ')} WHERE id = ?`).run(...vals).changes > 0;
    },

    listServices(status) {
      const rows = status
        ? db.prepare('SELECT * FROM services WHERE status = ? ORDER BY featured DESC, created_at DESC').all(status)
        : db.prepare('SELECT * FROM services ORDER BY created_at DESC').all();
      return rows.map(serviceOut);
    },

    /** Uygulamada gösterilecek onaylı servisler (konumu olanlar). */
    approvedServices() {
      return db
        .prepare("SELECT * FROM services WHERE status = 'approved' AND lat IS NOT NULL AND lng IS NOT NULL")
        .all()
        .map(serviceOut);
    },

    // ------------------------------------------------------------ geri bildirim

    listFeedback(status) {
      const q = status
        ? db.prepare('SELECT * FROM feedback WHERE status = ? ORDER BY ts DESC LIMIT 200').all(status)
        : db.prepare('SELECT * FROM feedback ORDER BY ts DESC LIMIT 200').all();
      return q.map((f) => ({ ...f, helpful: f.helpful === null ? null : f.helpful === 1 }));
    },

    setFeedbackStatus(id, status) {
      if (!['new', 'done'].includes(status)) return false;
      return db.prepare('UPDATE feedback SET status = ? WHERE id = ?').run(status, Number(id)).changes > 0;
    },

    // ------------------------------------------------------------ özet

    summary(days = 30) {
      const today = trDay();
      const since = trDay(Date.now() - (days - 1) * 86400000);
      const one = (sql, ...a) => db.prepare(sql).get(...a);
      const all = (sql, ...a) => db.prepare(sql).all(...a);
      const activeSince = (d) =>
        one('SELECT COUNT(DISTINCT device) n FROM events WHERE day >= ? AND device IS NOT NULL', d).n;

      const daily = all(
        `SELECT day, COUNT(DISTINCT device) users,
                SUM(type = 'scan') scans,
                SUM(type IN ('photo_analysis', 'symptom_analysis', 'code_lookup')) analyses,
                SUM(type = 'service_contact') contacts
         FROM events WHERE day >= ? GROUP BY day ORDER BY day`,
        since,
      );
      const byType = Object.fromEntries(
        all('SELECT type, COUNT(*) n FROM events WHERE day >= ? GROUP BY type', since).map((r) => [r.type, r.n]),
      );
      const topCodes = all(
        `SELECT code, COUNT(*) n FROM events WHERE day >= ? AND code IS NOT NULL AND code != ''
         GROUP BY code ORDER BY n DESC LIMIT 10`,
        since,
      );
      const costs = all(
        `SELECT kind, COUNT(*) calls, SUM(cached) cached, ROUND(SUM(cost_usd), 4) usd
         FROM usage WHERE day >= ? GROUP BY kind`,
        since,
      );
      const fb = one(
        `SELECT COUNT(*) total, SUM(helpful = 1) yes, SUM(helpful = 0) no, SUM(status = 'new') open
         FROM feedback WHERE day >= ?`,
        since,
      );
      const svc = one(
        `SELECT SUM(status = 'pending') pending, SUM(status = 'approved') approved, SUM(featured = 1 AND status = 'approved') featured
         FROM services`,
      );

      return {
        days,
        since,
        today,
        users: { today: activeSince(today), d7: activeSince(trDay(Date.now() - 6 * 86400000)), d30: activeSince(since) },
        daily,
        byType,
        topCodes,
        costs,
        totalCostUsd: Math.round(costs.reduce((a, c) => a + (c.usd || 0), 0) * 100) / 100,
        feedback: { total: fb.total || 0, yes: fb.yes || 0, no: fb.no || 0, open: fb.open || 0 },
        services: { pending: svc.pending || 0, approved: svc.approved || 0, featured: svc.featured || 0 },
      };
    },
  };
}

function serviceOut(r) {
  return {
    id: r.id,
    status: r.status,
    featured: r.featured === 1,
    source: r.source,
    name: r.name,
    contactName: r.contact_name,
    phone: r.phone,
    address: r.address,
    city: r.city,
    district: r.district,
    lat: r.lat,
    lng: r.lng,
    categories: (r.categories || 'genel').split(',').map((c) => c.trim()).filter(Boolean),
    brands: r.brands,
    note: r.note,
    adminNote: r.admin_note,
    createdAt: r.created_at,
    updatedAt: r.updated_at,
  };
}
