'use strict';
const CATS = {
  motor: 'Motor', dpf: 'DPF / dizel', dizel: 'Dizel', turbo: 'Turbo', elektrik: 'Oto elektrik',
  sanziman: 'Şanzıman', sogutma: 'Radyatör / soğutma', egzoz: 'Egzoz', yakit: 'Enjektör / yakıt', genel: 'Genel bakım',
};
const $ = (id) => document.getElementById(id);
let loc = null;

for (const [k, v] of Object.entries(CATS)) {
  const label = document.createElement('label');
  label.className = 'check';
  const input = document.createElement('input');
  input.type = 'checkbox';
  input.value = k;
  label.append(input, ' ', v);
  $('cats').append(label);
}

$('locate').addEventListener('click', () => {
  const status = $('loc-status');
  if (!navigator.geolocation) {
    status.textContent = 'Tarayıcınız konum desteklemiyor; adres yeterli.';
    return;
  }
  status.textContent = 'Konum alınıyor…';
  navigator.geolocation.getCurrentPosition(
    (p) => {
      loc = { lat: Number(p.coords.latitude.toFixed(6)), lng: Number(p.coords.longitude.toFixed(6)) };
      status.textContent = 'Konum eklendi.';
    },
    () => { status.textContent = 'Konum alınamadı; adres yeterli.'; },
    { enableHighAccuracy: true, timeout: 15000 },
  );
});

function show(text, ok) {
  const m = $('msg');
  m.textContent = text;
  m.className = 'msg ' + (ok ? 'ok' : 'err');
}

$('form').addEventListener('submit', async (e) => {
  e.preventDefault();
  if (!$('name').value.trim()) return show('Servis adını yazın.', false);
  if ($('phone').value.replace(/\D/g, '').length < 10) return show('Geçerli bir telefon numarası yazın.', false);
  if (!$('consent').checked) return show('Devam etmek için onay kutusunu işaretleyin.', false);
  const btn = e.submitter;
  if (btn) btn.disabled = true;
  try {
    const res = await fetch('/api/service-applications', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        name: $('name').value, contactName: $('contactName').value, phone: $('phone').value,
        city: $('city').value, district: $('district').value, address: $('address').value,
        brands: $('brands').value, note: $('note').value, website: $('website').value,
        categories: [...document.querySelectorAll('#cats input:checked')].map((i) => i.value),
        lat: loc?.lat, lng: loc?.lng,
      }),
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(data.error || 'Gönderilemedi.');
    $('form').reset();
    loc = null;
    $('loc-status').textContent = '';
    show('Başvurunuz alındı. Teşekkürler! Kısa süre içinde sizi arayacağız.', true);
  } catch (err) {
    show(err.message, false);
  } finally {
    if (btn) btn.disabled = false;
  }
});
