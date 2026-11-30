// Sunucu yayında değilken yasal sayfaları ve örnek raporu statik site olarak üretir
// (GitHub Pages'te web uygulamasının yanına konur).
// Kullanım: node backend/tools/static-site.mjs <çıktı klasörü> [/taban-yol]
// Örnek:    node backend/tools/static-site.mjs app/build/web-pages /arac-teshis
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { LEGAL_PAGES, renderPage } from '../legal.js';
import { SAMPLE_REPORT, renderReport } from '../features.js';

const [out, base = ''] = process.argv.slice(2);
if (!out) {
  console.error('Kullanım: node backend/tools/static-site.mjs <çıktı klasörü> [/taban-yol]');
  process.exit(1);
}
const web = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'web');
// Kök göreli bağlantıları taban yola göre düzelt: href="/yasal" → href="/arac-teshis/yasal"
const rebase = (html) => html.replace(/(href|src)="\/(?!\/)/g, `$1="${base}/`);
const write = (rel, content) => {
  const f = path.join(out, rel);
  fs.mkdirSync(path.dirname(f), { recursive: true });
  fs.writeFileSync(f, content);
};

for (const slug of ['', ...LEGAL_PAGES.map(([s]) => s)]) {
  write(path.join('yasal', slug, 'index.html'), rebase(renderPage(slug, process.env)));
}
write('rapor/ornek/index.html', rebase(renderReport(SAMPLE_REPORT, { demo: true })));
for (const f of ['yasal.css', 'rapor.css', 'cerez.js']) write(f, fs.readFileSync(path.join(web, f)));
console.log(`Statik sayfalar yazıldı: ${out} (taban: ${base || '/'})`);
