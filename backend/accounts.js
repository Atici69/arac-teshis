// Üyelik: e-posta ile kayıt/giriş, Google ile giriş, oturumlar, hesap silme ve garaj yedeği.
//
// Google girişi tarayıcı üzerinden yapılır (OAuth "web" istemcisi), böylece Android, iPhone ve web aynı
// yolu kullanır; Android imza parmak izi (SHA-1) gerekmez:
//   uygulama → GET /auth/google/start?r=app → Google → GET /auth/google/callback → gostergem://auth#token=…
//   web      → GET /auth/google/start?r=web → Google → … → WEB_APP_URL#auth_token=…
//
// Ortam değişkenleri:
//   GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET  Google Cloud › Kimlik bilgileri › OAuth istemcisi (Web uygulaması)
//   PUBLIC_URL      Sunucunun dış adresi, örn. https://api.gostergem.com.tr (geri dönüş adresi bundan kurulur)
//   WEB_APP_URL     Web uygulamasının adresi (varsayılan https://atici69.github.io/arac-teshis/)
//   AUTH_SECRET     Google "state" imzası için gizli anahtar (boşsa her açılışta rastgele)
import crypto from 'node:crypto';

const SESSION_DAYS = 180;
const DAY = 24 * 3600 * 1000;
const MAX_GARAGE = 1024 * 1024; // 1 MB
const APP_CALLBACK = 'gostergem://auth';
const EMAIL_RE = /^[^\s@]{1,64}@[^\s@]{1,190}\.[^\s@]{2,24}$/;

const SCHEMA = `
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY,
  email TEXT UNIQUE,
  name TEXT,
  password_hash TEXT,
  google_sub TEXT UNIQUE,
  created_at INTEGER NOT NULL,
  last_login INTEGER
);
CREATE TABLE IF NOT EXISTS sessions (
  token_hash TEXT PRIMARY KEY,
  user_id INTEGER NOT NULL,
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS sessions_user ON sessions(user_id);
CREATE TABLE IF NOT EXISTS user_data (
  user_id INTEGER PRIMARY KEY,
  garage TEXT,
  updated_at INTEGER
);
`;

export class AuthError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

const sha256 = (s) => crypto.createHash('sha256').update(s).digest('hex');

function hashPassword(pw) {
  const salt = crypto.randomBytes(16);
  const key = crypto.scryptSync(pw, salt, 32, { N: 16384, r: 8, p: 1 });
  return `scrypt$${salt.toString('base64')}$${key.toString('base64')}`;
}

function checkPassword(pw, stored) {
  const [alg, salt, key] = String(stored || '').split('$');
  if (alg !== 'scrypt' || !salt || !key) return false;
  const want = Buffer.from(key, 'base64');
  const got = crypto.scryptSync(pw, Buffer.from(salt, 'base64'), want.length, { N: 16384, r: 8, p: 1 });
  return crypto.timingSafeEqual(want, got);
}

export function initAccounts(db, env = process.env) {
  db.exec(SCHEMA);
  const secret = env.AUTH_SECRET || crypto.randomBytes(32).toString('hex');
  const mock = env.MOCK === '1';
  const st = {
    byEmail: db.prepare('SELECT * FROM users WHERE email = ?'),
    byGoogle: db.prepare('SELECT * FROM users WHERE google_sub = ?'),
    byId: db.prepare('SELECT * FROM users WHERE id = ?'),
    addUser: db.prepare('INSERT INTO users (email, name, password_hash, google_sub, created_at, last_login) VALUES (?, ?, ?, ?, ?, ?)'),
    linkGoogle: db.prepare('UPDATE users SET google_sub = ?, name = COALESCE(name, ?), last_login = ? WHERE id = ?'),
    touch: db.prepare('UPDATE users SET last_login = ? WHERE id = ?'),
    addSession: db.prepare('INSERT INTO sessions (token_hash, user_id, created_at, expires_at) VALUES (?, ?, ?, ?)'),
    session: db.prepare('SELECT * FROM sessions WHERE token_hash = ? AND expires_at > ?'),
    delSession: db.prepare('DELETE FROM sessions WHERE token_hash = ?'),
    delSessions: db.prepare('DELETE FROM sessions WHERE user_id = ?'),
    purge: db.prepare('DELETE FROM sessions WHERE expires_at <= ?'),
    delUser: db.prepare('DELETE FROM users WHERE id = ?'),
    getGarage: db.prepare('SELECT garage, updated_at FROM user_data WHERE user_id = ?'),
    putGarage: db.prepare(`INSERT INTO user_data (user_id, garage, updated_at) VALUES (?, ?, ?)
      ON CONFLICT(user_id) DO UPDATE SET garage = excluded.garage, updated_at = excluded.updated_at`),
    delGarage: db.prepare('DELETE FROM user_data WHERE user_id = ?'),
    count: db.prepare('SELECT COUNT(*) AS n FROM users'),
  };

  const publicUser = (u) => ({ id: u.id, email: u.email, name: u.name || '', google: !!u.google_sub, password: !!u.password_hash });

  function newSession(userId) {
    const token = crypto.randomBytes(32).toString('base64url');
    const now = Date.now();
    st.purge.run(now);
    st.addSession.run(sha256(token), userId, now, now + SESSION_DAYS * DAY);
    return token;
  }

  function userFromReq(req) {
    const m = /^Bearer\s+([A-Za-z0-9_-]{20,100})$/.exec(String(req.headers.authorization || ''));
    if (!m) throw new AuthError(401, 'Giriş yapmalısın.');
    const s = st.session.get(sha256(m[1]), Date.now());
    if (!s) throw new AuthError(401, 'Oturumun sona erdi, tekrar giriş yap.');
    const u = st.byId.get(s.user_id);
    if (!u) throw new AuthError(401, 'Hesap bulunamadı.');
    return { user: u, tokenHash: sha256(m[1]) };
  }

  // ------------------------------------------------------------------ e-posta
  function register(body) {
    const email = String(body?.email || '').trim().toLowerCase();
    const password = String(body?.password || '');
    const name = String(body?.name || '').trim().slice(0, 80);
    if (!EMAIL_RE.test(email)) throw new AuthError(400, 'Geçerli bir e-posta adresi yaz.');
    if (password.length < 8) throw new AuthError(400, 'Şifre en az 8 karakter olmalı.');
    if (password.length > 200) throw new AuthError(400, 'Şifre çok uzun.');
    const existing = st.byEmail.get(email);
    if (existing) {
      throw new AuthError(409, existing.google_sub && !existing.password_hash
        ? 'Bu e-posta Google ile kayıtlı. "Google ile devam et"i kullan.'
        : 'Bu e-posta ile zaten üyelik var. Giriş yap.');
    }
    const now = Date.now();
    const r = st.addUser.run(email, name || null, hashPassword(password), null, now, now);
    const u = st.byId.get(Number(r.lastInsertRowid));
    return { token: newSession(u.id), user: publicUser(u) };
  }

  function login(body) {
    const email = String(body?.email || '').trim().toLowerCase();
    const password = String(body?.password || '');
    const u = st.byEmail.get(email);
    if (!u || !u.password_hash || !checkPassword(password, u.password_hash)) {
      if (u && u.google_sub && !u.password_hash) throw new AuthError(401, 'Bu hesap Google ile açılmış. "Google ile devam et"i kullan.');
      throw new AuthError(401, 'E-posta veya şifre hatalı.');
    }
    st.touch.run(Date.now(), u.id);
    return { token: newSession(u.id), user: publicUser(u) };
  }

  // ------------------------------------------------------------------ Google
  const callbackUrl = () => `${String(env.PUBLIC_URL || '').replace(/\/$/, '')}/auth/google/callback`;
  const webAppUrl = () => env.WEB_APP_URL || 'https://atici69.github.io/arac-teshis/';

  function signState(target) {
    const payload = Buffer.from(JSON.stringify({ r: target, n: crypto.randomBytes(8).toString('hex'), t: Date.now() })).toString('base64url');
    const sig = crypto.createHmac('sha256', secret).update(payload).digest('base64url');
    return `${payload}.${sig}`;
  }

  function readState(state) {
    const [payload, sig] = String(state || '').split('.');
    if (!payload || !sig) return null;
    const want = crypto.createHmac('sha256', secret).update(payload).digest('base64url');
    if (want.length !== sig.length || !crypto.timingSafeEqual(Buffer.from(want), Buffer.from(sig))) return null;
    const s = JSON.parse(Buffer.from(payload, 'base64url').toString('utf8'));
    if (Date.now() - s.t > 15 * 60 * 1000) return null;
    return s;
  }

  function finishUrl(target, params) {
    const q = new URLSearchParams(params).toString();
    return target === 'web' ? `${webAppUrl()}#${q}` : `${APP_CALLBACK}?${q}`;
  }

  function googleUser({ sub, email, name }) {
    const now = Date.now();
    let u = st.byGoogle.get(sub);
    if (!u && email) {
      u = st.byEmail.get(email);
      if (u) st.linkGoogle.run(sub, name || null, now, u.id); // aynı e-postalı hesaba bağla
    }
    if (!u) {
      const r = st.addUser.run(email || null, name || null, null, sub, now, now);
      u = st.byId.get(Number(r.lastInsertRowid));
    } else {
      st.touch.run(now, u.id);
      u = st.byId.get(u.id);
    }
    return u;
  }

  async function googleCallback(url) {
    const state = readState(url.searchParams.get('state'));
    if (!state) throw new AuthError(400, 'Giriş isteğinin süresi doldu, tekrar dene.');
    const target = state.r === 'web' ? 'web' : 'app';
    const error = url.searchParams.get('error');
    if (error) return finishUrl(target, { auth_error: error === 'access_denied' ? 'Giriş iptal edildi.' : 'Google girişi başarısız.' });
    const code = url.searchParams.get('code');
    if (!code) return finishUrl(target, { auth_error: 'Google girişi başarısız.' });
    const r = await fetch('https://oauth2.googleapis.com/token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        code,
        client_id: env.GOOGLE_CLIENT_ID,
        client_secret: env.GOOGLE_CLIENT_SECRET,
        redirect_uri: callbackUrl(),
        grant_type: 'authorization_code',
      }),
    });
    const j = await r.json().catch(() => ({}));
    if (!r.ok || !j.id_token) return finishUrl(target, { auth_error: 'Google girişi doğrulanamadı.' });
    // Kimlik jetonu doğrudan Google'ın jeton adresinden (TLS) alındı; içeriğini kontrol etmek yeterli.
    const p = JSON.parse(Buffer.from(j.id_token.split('.')[1], 'base64url').toString('utf8'));
    const issOk = p.iss === 'https://accounts.google.com' || p.iss === 'accounts.google.com';
    if (!issOk || p.aud !== env.GOOGLE_CLIENT_ID || p.exp * 1000 < Date.now() || !p.sub) {
      return finishUrl(target, { auth_error: 'Google girişi doğrulanamadı.' });
    }
    const u = googleUser({ sub: String(p.sub), email: p.email_verified ? String(p.email).toLowerCase() : null, name: p.name });
    return finishUrl(target, { auth_token: newSession(u.id) });
  }

  // ------------------------------------------------------------------ HTTP
  /**
   * Üyelik adreslerini işler. İşlediyse true döner.
   * helpers: { send, readJson, rateLimit }
   */
  async function handle(req, res, path, { send, readJson, rateLimit }) {
    const url = new URL(req.url, 'http://x');
    const redirect = (location) => {
      res.writeHead(302, { Location: location, 'Cache-Control': 'no-store' });
      res.end();
      return true;
    };

    if (req.method === 'GET' && path === '/auth/google/start') {
      rateLimit(req, 'auth', 60);
      const target = url.searchParams.get('r') === 'web' ? 'web' : 'app';
      if (mock) {
        // Deneme modu: Google'a gitmeden örnek kullanıcıyla giriş
        const u = googleUser({ sub: 'mock-google-user', email: 'deneme@gostergem.test', name: 'Deneme Kullanıcı' });
        return redirect(finishUrl(target, { auth_token: newSession(u.id) }));
      }
      if (!env.GOOGLE_CLIENT_ID || !env.GOOGLE_CLIENT_SECRET || !env.PUBLIC_URL) {
        return redirect(finishUrl(target, { auth_error: 'Google ile giriş henüz yapılandırılmadı.' }));
      }
      const q = new URLSearchParams({
        client_id: env.GOOGLE_CLIENT_ID,
        redirect_uri: callbackUrl(),
        response_type: 'code',
        scope: 'openid email profile',
        state: signState(target),
        prompt: 'select_account',
      });
      return redirect(`https://accounts.google.com/o/oauth2/v2/auth?${q}`);
    }
    if (req.method === 'GET' && path === '/auth/google/callback') {
      rateLimit(req, 'auth', 60);
      return redirect(await googleCallback(url));
    }

    if (!path.startsWith('/api/auth/') && !path.startsWith('/api/me')) return false;

    if (req.method === 'POST' && path === '/api/auth/register') {
      rateLimit(req, 'auth', 20);
      send(res, 200, register(await readJson(req)));
      return true;
    }
    if (req.method === 'POST' && path === '/api/auth/login') {
      rateLimit(req, 'auth', 20);
      send(res, 200, login(await readJson(req)));
      return true;
    }
    if (req.method === 'POST' && path === '/api/auth/logout') {
      const { tokenHash } = userFromReq(req);
      st.delSession.run(tokenHash);
      send(res, 200, { ok: true });
      return true;
    }
    if (path === '/api/me' && req.method === 'GET') {
      send(res, 200, { user: publicUser(userFromReq(req).user) });
      return true;
    }
    if (path === '/api/me' && req.method === 'DELETE') {
      // Hesap silme: kullanıcı, oturumlar ve yedek tamamen silinir.
      const { user } = userFromReq(req);
      st.delGarage.run(user.id);
      st.delSessions.run(user.id);
      st.delUser.run(user.id);
      send(res, 200, { ok: true });
      return true;
    }
    if (path === '/api/me/garage' && req.method === 'GET') {
      const { user } = userFromReq(req);
      const row = st.getGarage.get(user.id);
      send(res, 200, { data: row?.garage ? JSON.parse(row.garage) : null, updatedAt: row?.updated_at || null });
      return true;
    }
    if (path === '/api/me/garage' && req.method === 'PUT') {
      const { user } = userFromReq(req);
      rateLimit(req, 'sync', 200);
      const body = await readJson(req);
      const json = JSON.stringify(body?.data ?? null);
      if (json.length > MAX_GARAGE) throw new AuthError(413, 'Yedek çok büyük.');
      const now = Date.now();
      st.putGarage.run(user.id, json, now);
      send(res, 200, { ok: true, updatedAt: now });
      return true;
    }
    throw new AuthError(404, 'Bulunamadı.');
  }

  return { handle, userCount: () => Number(st.count.get().n) };
}
