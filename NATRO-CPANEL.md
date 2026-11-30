# Backend'i Natro cPanel'e kurma

Göstergem'in sunucusu (fotoğraf teşhisi, yakın servisler, yönetim paneli, yasal sayfalar)
cPanel'deki **Setup Node.js App** bölümüyle çalışır. Ek paket kurulumu gerekmez.

Örnek adres olarak `api.gostergem.com.tr` kullanıldı; kendi alan adınla değiştir.

---

## 0. Kontrol et

cPanel'e gir, arama kutusuna **Node** yaz.

- **Setup Node.js App** (veya *Node.js Uygulaması Kur*) görünüyor mu?
- İçinde **Node.js 22** (22.13 veya üstü) seçilebiliyor mu?

İkisinden biri yoksa Natro destekten iste: *"cPanel hesabımda Node.js 22 ile Setup Node.js App
kullanmak istiyorum."* Paylaşımlı pakette yoksa VPS gerekir.

## 1. Alt alan adı ve SSL

1. **Domains** (veya *Subdomains*) → `api` alt alan adını oluştur → `api.gostergem.com.tr`.
2. **SSL/TLS Status** → `api.gostergem.com.tr` seç → **Run AutoSSL**. Birkaç dakika sonra
   adres `https://` ile açılır.

## 2. Dosyaları yükle

1. `gostergem-backend.zip` dosyasını al (depodaki `backend` klasörünün içeriği).
2. **File Manager** → ana klasörde (public_html'in **dışında**) `gostergem-api` adında klasör aç.
3. Zip'i bu klasöre **Upload** et → sağ tık **Extract**. Klasörde `app.cjs`, `server.js`,
   `web/` görünmeli.
4. Ana klasörde ayrıca `gostergem-data` adında boş bir klasör aç (veritabanı burada durur,
   güncellemelerde silinmez).

## 3. Node.js uygulamasını oluştur

**Setup Node.js App** → **Create Application**:

| Alan | Değer |
|---|---|
| Node.js version | 22.x (listedeki en yüksek 22 veya üstü) |
| Application mode | Production |
| Application root | `gostergem-api` |
| Application URL | `api.gostergem.com.tr` |
| Application startup file | `app.cjs` |

**Environment variables** bölümünde **Add Variable** ile ekle:

| Ad | Değer | Not |
|---|---|---|
| `MOCK` | `1` | Deneme modu (örnek cevaplar). Gerçek yapay zekâya geçince **sil**. |
| `ADMIN_PASSWORD` | en az 10 karakter | Yönetim paneli şifresi |
| `ADMIN_SESSION_SECRET` | 40+ karakter rastgele | Panel oturum anahtarı |
| `DB_PATH` | `/home/KULLANICIADI/gostergem-data/gostergem.db` | KULLANICIADI = cPanel kullanıcı adın |
| `ALLOWED_ORIGIN` | `*` | |
| `HOSTING_INFO` | `Natro Bilişim (sunucular Türkiye'de)` | Yasal sayfalarda görünür |
| `COMPANY_NAME` ve diğer `COMPANY_*` | şirket bilgileri | Bkz. YAYINA-ALMA.md › Yasal sayfalar |

**Create** (veya **Save**) → ardından **Restart**.

> `Run NPM Install` gerekmez (bağımlılık yok); basarsan da zararı olmaz.

## 4. Dene

Tarayıcıda:

- `https://api.gostergem.com.tr/health` → `{"ok":true,"mock":true,...}` görmelisin.
- `https://api.gostergem.com.tr/yasal` → yasal sayfalar.
- `https://api.gostergem.com.tr/admin` → yönetim paneli girişi.

## 5. Uygulamayı sunucuya bağla

1. GitHub → `Atici69/arac-teshis` → **Settings › Secrets and variables › Actions**
   → **Variables** sekmesi → **New repository variable**
   - Name: `API_BASE_URL`
   - Value: `https://api.gostergem.com.tr` (sonda `/` olmadan)
2. Yeni bir derleme başlat (Actions › Derleme › **Run workflow**) ya da Claude'a "derle" de.
3. Yeni APK'da **Deneme modu** etiketi kaybolur; uygulama sunucuya bağlanır.

## 6. Gerçek yapay zekâ teşhisi

1. console.anthropic.com → API anahtarı al (YAYINA-ALMA.md › 1. adım).
2. cPanel › Setup Node.js App → uygulamayı düzenle → `ANTHROPIC_API_KEY` ekle,
   `MOCK` değişkenini **sil** → **Restart**.
3. Yakın servisler için `GOOGLE_MAPS_API_KEY` (YAYINA-ALMA.md › 2. adım).

## 7. Üyelik ve Google ile giriş

E-posta ile üyelik ek ayar gerektirmez. **Google ile giriş** için:

1. https://console.cloud.google.com → yeni proje (örn. "Göstergem").
2. **APIs & Services › OAuth consent screen**: uygulama adı *Göstergem*, destek e-postası, logo;
   kapsamlar: `email`, `profile`, `openid`. Yayın durumunu **In production** yap.
3. **APIs & Services › Credentials › Create credentials › OAuth client ID**
   - Application type: **Web application**
   - Authorized redirect URIs: `https://api.gostergem.com.tr/auth/google/callback`
4. Çıkan **Client ID** ve **Client secret**'ı cPanel › Setup Node.js App › Environment variables'a ekle:

| Ad | Değer |
|---|---|
| `GOOGLE_CLIENT_ID` | …apps.googleusercontent.com |
| `GOOGLE_CLIENT_SECRET` | GOCSPX-… |
| `PUBLIC_URL` | `https://api.gostergem.com.tr` |
| `WEB_APP_URL` | web sitesinin adresi (şimdilik `https://atici69.github.io/arac-teshis/`) |
| `AUTH_SECRET` | 40+ karakter rastgele |

5. **Restart**. Uygulamada Profil › Üye ol / Giriş yap › *Google ile devam et* ile dene.

> Android ve iPhone için ayrıca SHA-1 parmak izi ya da iOS istemcisi gerekmez; giriş tarayıcıda yapılıp
> `gostergem://auth` adresiyle uygulamaya dönülür.

## Güncelleme

Yeni sürümde: `gostergem-api` klasöründeki dosyaların üzerine yeni zip'i aç
(`gostergem-data` klasörüne dokunma) → Setup Node.js App → **Restart**.

## Sorun giderme

| Belirti | Çözüm |
|---|---|
| Sayfa "Incomplete response" / 503 | `gostergem-api/stderr.log` dosyasına bak |
| Log'da "en az Node.js 22.13 ister" | Uygulamada Node.js sürümünü 22 veya üstü seç |
| `Cannot find module` | Application root `gostergem-api` mı, dosyalar zip'ten doğru çıktı mı kontrol et |
| `/health` açılıyor ama uygulama bağlanamıyor | `API_BASE_URL` GitHub'da doğru mu, yeni APK kuruldu mu |
| Panel verileri her güncellemede siliniyor | `DB_PATH` `gostergem-data` klasörünü göstermeli |
