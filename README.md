# Göstergem — Uygulama + Backend

Tek Flutter kod tabanı ile **Android, iOS ve web**; yanında bağımlılıksız bir **Node.js backend**.

```
arac_teshis/
├── app/                 Flutter uygulaması
│   ├── lib/
│   │   ├── main.dart            Alt menülü iskelet
│   │   ├── config.dart          Backend adresi, mağaza linki, WhatsApp no
│   │   ├── theme.dart           Tasarım şablonundaki renkler
│   │   ├── obd/                 Adaptör bağlantısı ve arıza kodları
│   │   │   ├── obd_service.dart     ELM327 BLE bağlantısı, AT komutları, tarama, canlı veri
│   │   │   ├── dtc_parser.dart      ELM cevaplarını çözen saf fonksiyonlar
│   │   │   ├── dtc_database.dart    Sık kodların Türkçe açıklamaları (34 kod)
│   │   │   └── models.dart
│   │   ├── services/api_client.dart Backend istemcisi
│   │   ├── screens/             8 ekran (tasarım şablonuyla aynı akış)
│   │   └── widgets/common.dart
│   └── test/dtc_parser_test.dart
└── backend/
    ├── server.js        Yapay zekâ (fotoğraf/belirti/kod) + Google Places
    └── test/            MOCK modunda uç nokta testleri
```

## Platformlara göre özellikler

| Özellik | Android | iOS | Web |
|---|---|---|---|
| Adaptörle arıza tarama, kod silme, canlı veri | ✓ | ✓ (BLE adaptör şart) | – |
| Lamba fotoğrafı / kod yazma / belirti anlatma | ✓ | ✓ | ✓ |
| Yakın servisler (ara, WhatsApp, yol tarifi) | ✓ | ✓ | ✓ |
| Mağaza: ürünler, sepet, kartla ödeme (iyzico), havale/EFT, sipariş takibi | ✓ | ✓ | ✓ |

Web'de adaptör yok: iPhone'daki Safari Web Bluetooth desteklemiyor, Android Chrome'da da araç
adaptörleriyle güvenilir değil. Web sürümü kullanıcıyı adaptörsüz teşhise yönlendirir.

---

## Otomatik derleme (GitHub Actions)

`main` dalına her gönderimde `.github/workflows/build.yml` çalışır ve üç dosya üretir:

| Dosya | Ne işe yarar |
|---|---|
| `arac-teshis-android-apk` | Telefona doğrudan kurulabilen APK |
| `arac-teshis-web` | Web sürümü (herhangi bir statik barındırmaya yüklenir) |
| `arac-teshis-ios-unsigned` | İmzasız iOS derlemesi — iPhone'a kurmak için Apple imzası gerekir |

İndirmek için: depo › **Actions** › son çalışma › sayfanın altındaki **Artifacts**.
Backend adresini **Settings › Secrets and variables › Actions › Variables** altına
`API_BASE_URL` adıyla ekle.

## 1. Backend'i çalıştır

Node.js 22.13 veya üstü gerekli (yerleşik SQLite için), `npm install` gerekmez.

```bash
cd backend
npm run mock          # anahtarsız, örnek cevaplarla — arayüzü denemek için
npm test              # 23 test
```

Gerçek kullanım:

```bash
ANTHROPIC_API_KEY=sk-ant-...  \
GOOGLE_MAPS_API_KEY=AIza...   \
ALLOWED_ORIGIN=https://senin-alanin.com \
node server.js
```

| Değişken | Açıklama |
|---|---|
| `ANTHROPIC_API_KEY` | Fotoğraf, belirti ve bilinmeyen kod açıklaması için (console.anthropic.com) |
| `ANTHROPIC_MODEL` | Varsayılan `claude-haiku-5-5` (ucuz). Daha isabetli fotoğraf analizi için `claude-sonnet-5-5` |
| `GOOGLE_MAPS_API_KEY` | Google Cloud'da **Places API (New)** açık olmalı |
| `ALLOWED_ORIGIN` | Web sürümünün adresi (CORS). Varsayılan `*` |
| `RATE_LIMIT` | IP başına 10 dakikada istek sınırı. Varsayılan 30 |
| `PORT` | Varsayılan 8787 |
| `ADMIN_PASSWORD` | Yönetim paneli şifresi (en az 10 karakter). Tanımlı değilse panel kapalıdır |
| `ADMIN_SESSION_SECRET` | Panel oturum anahtarı. Verilmezse her açılışta yenisi üretilir (yeniden giriş gerekir) |
| `DB_PATH` | Veritabanı dosyası. Varsayılan `./data/arac-teshis.db` (Docker'da `/app/data/…`) |
| `RATE_LIMIT_LIGHT` | Kullanım kaydı ve geri bildirim için IP başına 10 dakikalık sınır. Varsayılan 300 |

Uç noktalar (hepsi `POST`, JSON): `/api/analyze-photo`, `/api/analyze-symptom`, `/api/service-details`,
`/api/explain-code`, `/api/services`, ayrıca `GET /health`.

**Maliyet koruması:** Arıza kodu açıklamaları 30 gün, servis listeleri (yaklaşık 1 km'lik bölge
bazında) 1 gün, servis telefon bilgileri 7 gün önbellekte tutulur. Servis listesi yalnızca ucuz
Places alanlarıyla çekilir; telefon ve açık/kapalı bilgisi kullanıcı "Ara" veya "WhatsApp"a
dokununca o tek servis için istenir. Önbellek isabetleri `GET /health` cevabında görünür.

Yayına alma adımları (Render, Railway, kendi sunucun): **[YAYINA-ALMA.md](YAYINA-ALMA.md)**

Tüm markalar ve detaylı teşhis analizi: **[docs/ANALIZ-tum-markalar.md](docs/ANALIZ-tum-markalar.md)**

## Yönetim paneli

Backend ile birlikte gelir, ayrı kurulum gerekmez: `https://<sunucu>/admin` (şifre `ADMIN_PASSWORD`).

| Bölüm | Ne var |
|---|---|
| Özet | Bugün / 7 gün / dönem aktif kullanıcı, günlük grafik, tarama ve analiz sayıları, servisle iletişim, en çok görülen arıza kodları, tahmini yapay zekâ ve Google maliyeti, "işe yaradı" oranı |
| Servisler | Başvuruları onaylama / reddetme, konum girme, öne çıkarma, panelden servis ekleme |
| Geri bildirim | Kullanıcıların "işine yaradı mı" cevapları ve yorumları |

Servislerin kendi başvurusu için herkese açık form: `https://<sunucu>/servis-basvuru` — bu bağlantıyı
ustalara WhatsApp'tan gönderebilirsin. Onaylanan ve konumu girilen servisler uygulamadaki listede
görünür; "öne çıkan" işaretliler en üstte ve "ÖNERİLEN" etiketiyle.

Uygulama anonim kullanım kaydı gönderir: rastgele bir cihaz kimliği, platform, olay türü ve varsa arıza
kodu ya da servis kategorisi. Ad, telefon, konum gibi kişisel veri gönderilmez.

## 2. Flutter uygulamasını kur

Flutter 3.27 veya üstü gerekli.

```bash
cd app
flutter create --platforms=android,ios,web --org com.aracteshis .   # platform klasörlerini üretir, lib/'e dokunmaz
flutter pub get
flutter test                                                          # arıza kodu çözümleyici testleri
```

Ardından izinleri ekle (bir kez yapılır). En kolayı: `python3 tool/patch_platforms.py`
Elle eklemek istersen gereken satırlar aşağıda.

### Android — `android/app/src/main/AndroidManifest.xml`

`<manifest>` etiketinin içine, `<application>`'dan önce:

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />

<queries>
  <intent><action android:name="android.intent.action.DIAL" /></intent>
  <intent><action android:name="android.intent.action.VIEW" /><data android:scheme="https" /></intent>
</queries>
```

`android/app/build.gradle` (veya `.kts`) içinde `minSdk` en az **21** olmalı.

### iOS — `ios/Runner/Info.plist`

`<dict>` içine:

```xml
<key>NSBluetoothAlwaysUsageDescription</key>
<string>Araç teşhis adaptörüne bağlanmak için Bluetooth gerekir.</string>
<key>NSLocationWhenInUseUsageDescription</key>
<string>Size en yakın servisleri göstermek için konumunuz kullanılır.</string>
<key>NSCameraUsageDescription</key>
<string>Gösterge panelindeki uyarı lambalarını tanımak için kamera kullanılır.</string>
<key>NSPhotoLibraryUsageDescription</key>
<string>Gösterge paneli fotoğrafını galeriden seçebilmeniz için.</string>
<key>LSApplicationQueriesSchemes</key>
<array><string>tel</string><string>https</string><string>whatsapp</string></array>
```

`ios/Podfile` başındaki satırı `platform :ios, '13.0'` yap.

## 3. Çalıştır

```bash
# Android telefon / iPhone (USB ile bağlı) — backend'in bilgisayardaki IP'si:
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8787

# Web
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8787

# Yayın derlemeleri
flutter build apk    --dart-define=API_BASE_URL=https://api.senin-alanin.com --dart-define=SHOP_URL=https://... --dart-define=WHATSAPP_ORDER=905xxxxxxxxx
flutter build ipa    --dart-define=API_BASE_URL=https://api.senin-alanin.com
flutter build web    --dart-define=API_BASE_URL=https://api.senin-alanin.com
```

> Telefonda `localhost` çalışmaz; bilgisayarının yerel IP'sini yaz. iOS gerçek cihazda `http://`
> adreslere izin vermez — test için backend'i `https` ile yayına alman en kolayı.

## Adaptörle test

1. Adaptörü direksiyon altındaki OBD soketine tak, kontağı aç (motoru çalıştırmak şart değil).
2. Uygulamada **Adaptöre Bağlan ve Tara** → listeden adaptörü seç.
3. **iPhone'da adaptörü Ayarlar › Bluetooth'tan eşleştirme**, sadece uygulamanın içinden bağlan.
4. "Araçla konuşamadı" hatası → kontak kapalı veya araç OBD-II/EOBD değil (benzinli 2001+, dizel 2004+).

Klasik Bluetooth (BLE olmayan) ucuz ELM327 klonları iPhone'da hiç görünmez, Android'de de bu
sürüm yalnızca BLE adaptörleri destekler.

## Sıradaki işler

- Mağaza: ürün adı, fiyat ve stok bilgisini backend'den çekmek (`shop_screen.dart` içindeki TODO)
- Kullanıcı hesabı ve araç geçmişi (taramaları kaydetme)
- Servislerin kendi kaydını yapabildiği panel (ileride ücretli öne çıkarma)
- Klasik Bluetooth desteği (Android) ve Wi-Fi adaptör desteği
- Markaya özel modüller (ABS, airbag, şanzıman) — üreticiye özel PID'ler gerekir
