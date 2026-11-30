// Göstergem çerez bildirimi. Hem bu sunucunun sayfalarında hem de Flutter web uygulamasında kullanılır.
// - Zorunlu çerezler için izin istenmez, yalnızca bilgi verilir.
// - İstatistik (web uygulamasındaki rastgele cihaz kimliği) yalnızca "Kabul et" ile açılır.
// - "Kabul et" ve "Reddet" eşit ağırlıkta gösterilir (KVKK Çerez Rehberi).
// Tercih: localStorage "gostergem_cerez" = {"analytics":true|false,"at":"ISO tarih"}, 12 ay geçerli.
// Flutter tarafı tercihi shared_preferences üzerinden "analytics_consent" anahtarıyla okur.
(function () {
  'use strict';
  var KEY = 'gostergem_cerez';
  var FLUTTER_KEY = 'flutter.analytics_consent';
  var MAX_AGE = 365 * 24 * 3600 * 1000;
  var script = document.currentScript;
  var base = '';
  // Betiğin bulunduğu klasör (GitHub Pages gibi alt yolda yayınlanınca da doğru çalışsın)
  try { base = new URL(script && script.src ? script.src : location.href).href.replace(/\/cerez\.js(\?.*)?$/, '').replace(/\/$/, ''); } catch (e) { base = ''; }

  function read() {
    try {
      var v = JSON.parse(localStorage.getItem(KEY) || 'null');
      if (v && typeof v.analytics === 'boolean' && Date.now() - Date.parse(v.at) < MAX_AGE) return v;
    } catch (e) { /* depolama kapalı */ }
    return null;
  }

  function save(analytics) {
    try {
      localStorage.setItem(KEY, JSON.stringify({ analytics: analytics, at: new Date().toISOString() }));
      localStorage.setItem(FLUTTER_KEY, analytics ? 'true' : 'false');
      if (!analytics) localStorage.removeItem('flutter.device_id');
    } catch (e) { /* depolama kapalı: tercih bu oturumla sınırlı kalır */ }
  }

  function css(el, s) { for (var k in s) el.style[k] = s[k]; return el; }

  function button(text, primary) {
    var b = document.createElement('button');
    b.type = 'button';
    b.textContent = text;
    css(b, {
      flex: '1 1 120px', height: '44px', padding: '0 18px', borderRadius: '999px', cursor: 'pointer',
      font: 'inherit', fontWeight: '500', fontSize: '14px',
      border: primary ? '0' : '1px solid #d5dbe3',
      background: primary ? '#0f1b2d' : '#ffffff', color: primary ? '#ffffff' : '#0f1b2d',
    });
    return b;
  }

  var box = null;
  function close() { if (box) { box.remove(); box = null; } }

  function show() {
    close();
    box = document.createElement('div');
    box.setAttribute('role', 'dialog');
    box.setAttribute('aria-label', 'Çerez tercihleri');
    css(box, {
      position: 'fixed', left: '12px', right: '12px', bottom: '12px', zIndex: '2147483647',
      maxWidth: '560px', margin: '0 auto', background: '#ffffff', color: '#0f1b2d',
      borderRadius: '20px', padding: '18px', boxShadow: '0 18px 40px -12px rgba(15,27,45,.45)',
      font: '14px/1.55 Manrope, system-ui, -apple-system, "Segoe UI", sans-serif',
    });
    var title = css(document.createElement('div'), { fontSize: '16px', fontWeight: '600', marginBottom: '6px' });
    title.textContent = 'Çerez tercihin';
    var text = css(document.createElement('p'), { margin: '0 0 14px', color: '#3e4a5c' });
    text.appendChild(document.createTextNode(
      'Sitenin çalışması için gerekli çerezleri kullanıyoruz. İzin verirsen, hangi özelliklerin kullanıldığını ' +
      'kimliğini bilmeden saymak için bir istatistik kimliği de kaydederiz. Reklam çerezi kullanmıyoruz. '));
    var link = document.createElement('a');
    link.href = base + '/yasal/cerez';
    link.target = '_blank';
    link.rel = 'noopener';
    link.textContent = 'Çerez Politikası';
    css(link, { color: '#0f1b2d' });
    text.appendChild(link);
    var row = css(document.createElement('div'), { display: 'flex', flexWrap: 'wrap', gap: '8px' });
    var reject = button('Reddet', false);
    var accept = button('Kabul et', true);
    reject.addEventListener('click', function () { save(false); close(); });
    accept.addEventListener('click', function () { save(true); close(); });
    row.appendChild(reject);
    row.appendChild(accept);
    box.appendChild(title);
    box.appendChild(text);
    box.appendChild(row);
    document.body.appendChild(box);
  }

  function init() {
    var buttons = document.querySelectorAll('[data-cerez-ayar]');
    for (var i = 0; i < buttons.length; i++) buttons[i].addEventListener('click', show);
    if (!read()) show();
  }

  window.GostergemCerez = { open: show, consent: function () { var v = read(); return v ? v.analytics : null; } };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init);
  else init();
})();
