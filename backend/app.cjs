// cPanel "Setup Node.js App" (Phusion Passenger) için başlangıç dosyası.
// Passenger uygulamayı require() ile başlattığı için bu dosya CommonJS'tir (.cjs);
// asıl sunucu (server.js, ES modülü) dinamik import ile yüklenir.
// cPanel'de "Application startup file" alanına: app.cjs
'use strict';

const [major, minor] = process.versions.node.split('.').map(Number);
if (major < 22 || (major === 22 && minor < 13)) {
  // Yerleşik SQLite (node:sqlite) Node 22.13 ile geldi.
  console.error(`Göstergem backend en az Node.js 22.13 ister; bu sunucuda ${process.versions.node} var. ` +
    'cPanel › Setup Node.js App bölümünden Node.js 22 (veya üstü) seçin.');
  process.exit(1);
}

process.env.NODE_ENV = process.env.NODE_ENV || 'production';

import('./server.js')
  .then(({ server }) => {
    // Passenger kendi portunu verir; listen() çağrısını o yakalar.
    const port = process.env.PORT || 3000;
    server.listen(port, () => console.log(`Göstergem backend çalışıyor (port ${port})`));
  })
  .catch((e) => {
    console.error('Göstergem backend başlatılamadı:', e);
    process.exit(1);
  });
