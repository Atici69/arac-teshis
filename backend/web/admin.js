'use strict';
// Yönetim paneli. Tüm metinler textContent ile yazılır (kullanıcı verisi HTML olarak işlenmez).

const CATS = {
  genel: 'Genel', motor: 'Motor', dpf: 'DPF / dizel', dizel: 'Dizel', turbo: 'Turbo', elektrik: 'Oto elektrik',
  sanziman: 'Şanzıman', sogutma: 'Radyatör / soğutma', egzoz: 'Egzoz', yakit: 'Enjektör / yakıt',
};
const EVENT_LABELS = {
  scan: 'Adaptörle tarama', code_lookup: 'Kod sorgusu', photo_analysis: 'Fotoğraf analizi',
  symptom_analysis: 'Belirti analizi', service_search: 'Servis araması', service_contact: 'Servisle iletişim',
  shop_open: 'Mağaza ziyareti', adapter_connect: 'Adaptör bağlantısı', app_open: 'Uygulama açılışı',
};
const COST_LABELS = { ai: 'Yapay zekâ', places_search: 'Servis listesi (Google)', places_details: 'Servis telefonu (Google)' };

const $ = (id) => document.getElementById(id);

function el(tag, attrs = {}, ...children) {
  const n = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v === undefined || v === null || v === false) continue;
    if (k === 'class') n.className = v;
    else if (k.startsWith('on')) n.addEventListener(k.slice(2), v);
    else n.setAttribute(k, v === true ? '' : v);
  }
  for (const c of children.flat()) {
    if (c === null || c === undefined || c === false) continue;
    n.append(c instanceof Node ? c : document.createTextNode(String(c)));
  }
  return n;
}

const nf = new Intl.NumberFormat('tr-TR');
const dateFmt = new Intl.DateTimeFormat('tr-TR', { dateStyle: 'medium', timeStyle: 'short' });

async function api(path, opts = {}) {
  const res = await fetch('/admin/api/' + path, {
    method: opts.method || 'GET',
    headers: { 'Content-Type': 'application/json', 'X-Admin': '1' },
    credentials: 'same-origin',
    body: opts.body ? JSON.stringify(opts.body) : undefined,
  });
  const data = await res.json().catch(() => ({}));
  if (res.status === 401 && path !== 'login') {
    showLogin();
    throw new Error(data.error || 'Oturum yok.');
  }
  if (!res.ok) throw new Error(data.error || 'Hata: ' + res.status);
  return data;
}

// ---------------------------------------------------------------- giriş

function showLogin() {
  $('app').classList.add('hidden');
  $('login').classList.remove('hidden');
  $('password').focus();
}

function showApp() {
  $('login').classList.add('hidden');
  $('app').classList.remove('hidden');
  loadSummary();
  refreshBadges();
}

$('login-form').addEventListener('submit', async (e) => {
  e.preventDefault();
  const msg = $('login-msg');
  msg.classList.add('hidden');
  try {
    await api('login', { method: 'POST', body: { password: $('password').value } });
    $('password').value = '';
    showApp();
  } catch (err) {
    msg.textContent = err.message;
    msg.classList.remove('hidden');
  }
});

$('logout').addEventListener('click', async () => {
  await api('logout', { method: 'POST' }).catch(() => {});
  showLogin();
});

// ---------------------------------------------------------------- sekmeler

function selectIn(container, btn) {
  for (const b of container.querySelectorAll('[aria-selected]')) b.setAttribute('aria-selected', String(b === btn));
}

document.querySelector('[role=tablist]').addEventListener('click', (e) => {
  const btn = e.target.closest('[data-tab]');
  if (!btn) return;
  selectIn(btn.parentElement, btn);
  for (const t of ['summary', 'services', 'feedback', 'quotes']) $('tab-' + t).classList.toggle('hidden', t !== btn.dataset.tab);
  if (btn.dataset.tab === 'summary') loadSummary();
  if (btn.dataset.tab === 'services') loadServices();
  if (btn.dataset.tab === 'feedback') loadFeedback();
  if (btn.dataset.tab === 'quotes') loadQuotes();
});

async function refreshBadges() {
  try {
    const s = await api('summary?days=365');
    setBadge('badge-services', s.services.pending);
    setBadge('badge-feedback', s.feedback.open);
    const q = await api('quotes');
    setBadge('badge-quotes', q.open);
  } catch { /* önemsiz */ }
}
function setBadge(id, n) {
  const b = $(id);
  b.textContent = n;
  b.classList.toggle('hidden', !n);
}

// ---------------------------------------------------------------- özet

$('days').addEventListener('change', loadSummary);

async function loadSummary() {
  const s = await api('summary?days=' + $('days').value);
  const analyses = (s.byType.code_lookup || 0) + (s.byType.photo_analysis || 0) + (s.byType.symptom_analysis || 0);
  const fbRate = s.feedback.yes + s.feedback.no ? Math.round((100 * s.feedback.yes) / (s.feedback.yes + s.feedback.no)) + '%' : '–';
  const kpi = (label, value, sub) =>
    el('div', { class: 'panel kpi' }, el('div', { class: 'label' }, label), el('div', { class: 'value' }, value), sub ? el('div', { class: 'sub' }, sub) : null);

  $('kpis').replaceChildren(
    kpi('Bugün aktif', nf.format(s.users.today), '7 gün: ' + nf.format(s.users.d7) + ' · dönem: ' + nf.format(s.users.d30)),
    kpi('Adaptörle tarama', nf.format(s.byType.scan || 0)),
    kpi('Adaptörsüz analiz', nf.format(analyses), 'kod, fotoğraf, belirti'),
    kpi('Servisle iletişim', nf.format(s.byType.service_contact || 0), 'arama: ' + nf.format(s.byType.service_search || 0)),
    kpi('Tahmini maliyet', '$' + s.totalCostUsd.toFixed(2), 'dönem toplamı'),
    kpi('"İşe yaradı" oranı', fbRate, nf.format(s.feedback.total) + ' geri bildirim'),
  );

  drawChart(s);

  $('top-codes').replaceChildren(
    el('thead', {}, el('tr', {}, el('th', {}, 'Kod'), el('th', { class: 'num' }, 'Görülme'))),
    el('tbody', {}, s.topCodes.length
      ? s.topCodes.map((c) => el('tr', {}, el('td', {}, c.code), el('td', { class: 'num' }, nf.format(c.n))))
      : el('tr', {}, el('td', { colspan: '2', class: 'muted' }, 'Henüz veri yok'))),
  );

  $('costs').replaceChildren(
    el('thead', {}, el('tr', {}, el('th', {}, 'Kalem'), el('th', { class: 'num' }, 'İstek'), el('th', { class: 'num' }, 'Önbellek'), el('th', { class: 'num' }, 'Tutar'))),
    el('tbody', {}, s.costs.length
      ? s.costs.map((c) => el('tr', {},
          el('td', {}, COST_LABELS[c.kind] || c.kind),
          el('td', { class: 'num' }, nf.format(c.calls)),
          el('td', { class: 'num' }, nf.format(c.cached || 0)),
          el('td', { class: 'num' }, '$' + (c.usd || 0).toFixed(2))))
      : el('tr', {}, el('td', { colspan: '4', class: 'muted' }, 'Henüz veri yok'))),
  );
}

function drawChart(s) {
  const NS = 'http://www.w3.org/2000/svg';
  const svgEl = (tag, attrs) => {
    const n = document.createElementNS(NS, tag);
    for (const [k, v] of Object.entries(attrs)) n.setAttribute(k, v);
    return n;
  };
  // Dönemdeki her gün (verisi olmayan günler 0)
  const byDay = Object.fromEntries(s.daily.map((d) => [d.day, d.users]));
  const days = [];
  for (let t = Date.parse(s.since); t <= Date.parse(s.today); t += 86400000) days.push(new Date(t).toISOString().slice(0, 10));
  const W = 1000, H = 180, padB = 22, padT = 18;
  const max = Math.max(1, ...days.map((d) => byDay[d] || 0));
  const bw = W / days.length;
  const svg = svgEl('svg', { viewBox: `0 0 ${W} ${H}`, role: 'img', 'aria-label': 'Günlük aktif kullanıcı sayısı', preserveAspectRatio: 'none' });
  days.forEach((d, i) => {
    const v = byDay[d] || 0;
    const h = ((H - padB - padT) * v) / max;
    const bar = svgEl('rect', { x: i * bw + bw * 0.15, y: H - padB - h, width: bw * 0.7, height: Math.max(h, v ? 1 : 0), class: d === s.today ? 'bar today' : 'bar' });
    const title = svgEl('title', {});
    title.textContent = `${d}: ${v} kullanıcı`;
    bar.append(title);
    svg.append(bar);
  });
  const lbl = (x, text, anchor) => {
    const t = svgEl('text', { x, y: H - 6, class: 'axis', 'text-anchor': anchor });
    t.textContent = text;
    svg.append(t);
  };
  lbl(2, days[0].slice(5).split('-').reverse().join('.'), 'start');
  lbl(W - 2, 'bugün', 'end');
  const top = svgEl('text', { x: 2, y: 12, class: 'axis' });
  top.textContent = 'en yüksek: ' + max;
  svg.append(top);
  $('chart').replaceChildren(svg);
}

// ---------------------------------------------------------------- servisler

let svcStatus = 'pending';

$('svc-filter').addEventListener('click', (e) => {
  const btn = e.target.closest('[data-status]');
  if (!btn) return;
  selectIn($('svc-filter'), btn);
  svcStatus = btn.dataset.status;
  loadServices();
});

$('a-cats').append(...Object.entries(CATS).map(([k, v]) =>
  el('label', { class: 'check' }, el('input', { type: 'checkbox', value: k }), v)));

$('svc-add-toggle').addEventListener('click', () => $('svc-add').classList.toggle('hidden'));

function parseLoc(text) {
  const m = String(text || '').match(/(-?\d{1,2}[.,]\d+)\s*[,; ]\s*(-?\d{1,3}[.,]\d+)/);
  if (!m) return null;
  const lat = Number(m[1].replace(',', '.'));
  const lng = Number(m[2].replace(',', '.'));
  return Math.abs(lat) <= 90 && Math.abs(lng) <= 180 ? { lat, lng } : null;
}

$('svc-add').addEventListener('submit', async (e) => {
  e.preventDefault();
  const msg = $('svc-add-msg');
  const loc = parseLoc($('a-loc').value);
  if ($('a-loc').value.trim() && !loc) {
    msg.className = 'msg err';
    msg.textContent = 'Konum anlaşılamadı. Örnek: 41.0123, 28.9876';
    return;
  }
  try {
    await api('services', {
      method: 'POST',
      body: {
        name: $('a-name').value, phone: $('a-phone').value, city: $('a-city').value, district: $('a-district').value,
        address: $('a-address').value, lat: loc?.lat ?? null, lng: loc?.lng ?? null, featured: $('a-featured').checked,
        categories: [...$('a-cats').querySelectorAll('input:checked')].map((i) => i.value).join(',') || 'genel',
      },
    });
    $('svc-add').reset();
    msg.className = 'msg ok';
    msg.textContent = 'Servis eklendi ve onaylandı.';
    loadServices();
  } catch (err) {
    msg.className = 'msg err';
    msg.textContent = err.message;
  }
});

async function patchService(id, body) {
  await api('services/' + id, { method: 'PATCH', body });
  loadServices();
  refreshBadges();
}

async function loadServices() {
  const { services } = await api('services?status=' + svcStatus);
  const list = $('svc-list');
  if (!services.length) return list.replaceChildren(el('p', { class: 'empty' }, 'Bu listede servis yok.'));

  list.replaceChildren(...services.map((s) => {
    const locInput = el('input', { type: 'text', value: s.lat != null ? `${s.lat}, ${s.lng}` : '', placeholder: '41.0123, 28.9876', 'aria-label': 'Konum' });
    const saveLoc = el('button', {
      class: 'btn small', type: 'button',
      onclick: async () => {
        const loc = parseLoc(locInput.value);
        if (!loc) return alert('Konum anlaşılamadı. Örnek: 41.0123, 28.9876');
        await patchService(s.id, loc);
      },
    }, 'Konumu kaydet');

    return el('div', { class: 'card' },
      el('div', { class: 'head' },
        el('div', {},
          el('strong', {}, s.name), ' ',
          el('span', { class: 'pill ' + s.status }, { pending: 'Onay bekliyor', approved: 'Onaylı', rejected: 'Reddedildi' }[s.status]),
          s.featured ? el('span', { class: 'pill star' }, ' Öne çıkan') : null),
        el('span', { class: 'muted small' }, dateFmt.format(s.createdAt), ' · ', s.source === 'admin' ? 'panelden' : 'başvuru')),
      el('div', { class: 'meta' },
        [s.phone, s.contactName, [s.district, s.city].filter(Boolean).join(' / '), s.address].filter(Boolean).join(' · ')),
      el('div', { class: 'meta' }, 'Uzmanlık: ', s.categories.map((c) => CATS[c] || c).join(', '), s.brands ? ' · Markalar: ' + s.brands : ''),
      s.note ? el('div', { class: 'meta' }, 'Not: ', s.note) : null,
      s.lat == null ? el('div', { class: 'meta' }, el('span', { class: 'pill pending' }, 'Konum yok'), ' Uygulamada görünmesi için konum girin.') : null,
      el('div', { class: 'row actions' }, el('div', { class: 'grow' }, locInput), saveLoc),
      el('div', { class: 'row actions' },
        s.status !== 'approved' ? el('button', { class: 'btn small primary', type: 'button', onclick: () => patchService(s.id, { status: 'approved' }) }, 'Onayla') : null,
        s.status !== 'rejected' ? el('button', { class: 'btn small danger', type: 'button', onclick: () => patchService(s.id, { status: 'rejected' }) }, 'Reddet') : null,
        s.status === 'approved'
          ? el('button', { class: 'btn small', type: 'button', onclick: () => patchService(s.id, { featured: !s.featured }) }, s.featured ? 'Öne çıkarmayı kaldır' : 'Öne çıkar')
          : null,
        s.phone ? el('a', { class: 'btn small', href: 'tel:' + s.phone.replace(/\s/g, '') }, 'Ara') : null));
  }));
}

// ---------------------------------------------------------------- geri bildirim

let fbStatus = 'new';
const KIND_LABELS = { code: 'Arıza kodu', photo: 'Fotoğraf', symptom: 'Belirti', app: 'Uygulama' };

$('fb-filter').addEventListener('click', (e) => {
  const btn = e.target.closest('[data-status]');
  if (!btn) return;
  selectIn($('fb-filter'), btn);
  fbStatus = btn.dataset.status;
  loadFeedback();
});

async function loadFeedback() {
  const { feedback } = await api('feedback' + (fbStatus ? '?status=' + fbStatus : ''));
  const list = $('fb-list');
  if (!feedback.length) return list.replaceChildren(el('p', { class: 'empty' }, 'Geri bildirim yok.'));
  list.replaceChildren(...feedback.map((f) =>
    el('div', { class: 'card' },
      el('div', { class: 'head' },
        el('div', {},
          el('strong', {}, KIND_LABELS[f.kind] || f.kind), f.code ? ' · ' + f.code : '', ' ',
          f.helpful === true ? el('span', { class: 'pill yes' }, 'İşe yaradı') : null,
          f.helpful === false ? el('span', { class: 'pill no' }, 'İşe yaramadı') : null),
        el('span', { class: 'muted small' }, dateFmt.format(f.ts))),
      f.comment ? el('p', {}, f.comment) : null,
      f.status === 'new'
        ? el('div', { class: 'actions' }, el('button', {
            class: 'btn small', type: 'button',
            onclick: async () => { await api('feedback/' + f.id, { method: 'PATCH', body: { status: 'done' } }); loadFeedback(); refreshBadges(); },
          }, 'Tamamlandı'))
        : null)));
}

// ---------------------------------------------------------------- talepler

const QUOTE_KINDS = { quote: 'Teklif isteği', price: 'Fiyat kontrolü', ask: 'Ustaya sor', order: 'Adaptör siparişi' };
const QUOTE_STATUS = { new: 'Yeni', sent: 'Servise iletildi', done: 'Tamamlandı', cancelled: 'İptal' };

async function loadQuotes() {
  const { quotes } = await api('quotes');
  const list = $('q-list');
  if (!quotes.length) return list.replaceChildren(el('p', { class: 'empty' }, 'Talep yok.'));
  const setStatus = async (q, status) => {
    await api('quotes/' + q.id, { method: 'PATCH', body: { status } });
    loadQuotes();
    refreshBadges();
  };
  list.replaceChildren(...quotes.map((q) =>
    el('div', { class: 'card' },
      el('div', { class: 'head' },
        el('div', {},
          el('strong', {}, QUOTE_KINDS[q.kind] || q.kind), ' · ', q.subject, ' ',
          el('span', { class: 'pill' + (q.status === 'new' ? ' no' : ' yes') }, QUOTE_STATUS[q.status] || q.status)),
        el('span', { class: 'muted small' }, dateFmt.format(q.createdAt))),
      el('p', {}, [q.name, q.phone, [q.city, q.district].filter(Boolean).join(' / '), q.vehicle].filter(Boolean).join(' · ')),
      q.priceTry ? el('p', {}, 'Servisin söylediği fiyat: ₺' + q.priceTry.toLocaleString('tr-TR')) : null,
      q.detail ? el('p', { class: 'muted small' }, q.detail) : null,
      el('div', { class: 'actions' },
        el('a', { class: 'btn small', href: 'tel:' + q.phone }, 'Ara'),
        q.status !== 'sent' ? el('button', { class: 'btn small', type: 'button', onclick: () => setStatus(q, 'sent') }, 'Servise iletildi') : null,
        q.status !== 'done' ? el('button', { class: 'btn small', type: 'button', onclick: () => setStatus(q, 'done') }, 'Tamamlandı') : null,
        q.status !== 'cancelled' ? el('button', { class: 'btn small', type: 'button', onclick: () => setStatus(q, 'cancelled') }, 'İptal') : null))));
}

// ---------------------------------------------------------------- başlangıç

api('session').then(showApp).catch(showLogin);
