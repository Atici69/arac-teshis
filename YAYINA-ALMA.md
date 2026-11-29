# Backend'i yayına alma

Uygulamanın fotoğraf analizi, belirti teşhisi, bilinmeyen kod açıklaması ve yakın servis listesi
backend üzerinden çalışır. Adaptörle tarama backend olmadan da çalışır.

Toplam süre: yaklaşık 20 dakika. Gerekenler:

| Ne | Nereden | Ücret |
|---|---|---|
| Anthropic API anahtarı | console.anthropic.com | Kullandıkça öde |
| Google Maps API anahtarı | console.cloud.google.com | Aylık ücretsiz kota var |
| Render hesabı | render.com (GitHub ile giriş) | Ücretsiz plan yeterli |

---

## 1. Anthropic API anahtarı

1. **console.anthropic.com** → hesap aç.
2. **Billing** → kredi yükle, ardından **Limits** bölümünden aylık harcama sınırı koy
   (başlangıç için düşük bir sınır yeterli).
3. **API Keys** → **Create Key** → adı `arac-teshis` → anahtarı kopyala (`sk-ant-...`).
   Anahtar bir daha gösterilmez, güvenli bir yere kaydet.

## 2. Google Maps API anahtarı

1. **console.cloud.google.com** → yeni proje: `arac-teshis`.
2. **APIs & Services › Library** → **Places API (New)** → **Enable**.
   (Eski "Places API" değil, adında **New** olan.)
3. Faturalandırma hesabı bağla (Google ücretsiz kota tanır, kart yine de istenir).
4. **APIs & Services › Credentials › Create credentials › API key**.
5. Anahtarı düzenle → **API restrictions › Restrict key** → yalnızca **Places API (New)** seç → kaydet.
6. **Billing › Budgets & alerts** → bütçe uyarısı ekle.

## 3. Render'a kur

1. **render.com** → **GitHub ile giriş yap** → `Atici69/arac-teshis` deposuna erişim ver.
2. **New › Blueprint** → `arac-teshis` deposunu seç. Render, depodaki `render.yaml`
   dosyasını okuyup `arac-teshis-api` servisini hazırlar.
3. Sorulan alanları doldur:
   - `ANTHROPIC_API_KEY` → 1. adımdaki anahtar
   - `GOOGLE_MAPS_API_KEY` → 2. adımdaki anahtar
   - `ADMIN_PASSWORD` → yönetim paneli şifresi, en az 10 karakter (kimseyle paylaşma)
4. **Apply** → kurulum 2–3 dakika sürer.
5. Servis adresi şuna benzer: `https://arac-teshis-api.onrender.com`
   Tarayıcıda `https://arac-teshis-api.onrender.com/health` aç → `{"ok":true,"mock":false}` görmelisin.

> **Önemli:** Render'ın ücretsiz planında disk kalıcı değildir. Panel verileri (onaylanan servisler,
> geri bildirimler, istatistikler) her yeniden kurulumda silinir. Kalıcı kullanım için aşağıdaki
> "Kendi sunucunda (VPS)" yolunu (Natro) kullan.
>
> Ücretsiz planda servis 15 dakika boşta kalınca uyur; uyandıktan sonraki ilk istek
> yaklaşık 1 dakika sürer. Kullanıcıya açmadan önce ücretli plana (Starter) geçmen önerilir.

## 4. Uygulamayı backend'e bağla

1. GitHub'da depo → **Settings › Secrets and variables › Actions › Variables** →
   **New repository variable**:
   - Ad: `API_BASE_URL`
   - Değer: `https://arac-teshis-api.onrender.com` (sondaki `/` olmadan)
2. İsteğe bağlı aynı yerden: `SHOP_URL` (adaptör satış sayfan), `WHATSAPP_ORDER`
   (sipariş numaran, `905xxxxxxxxx` biçiminde).
3. **Actions › Derleme › Run workflow** → yeni APK birkaç dakikada hazır olur.

## 5. Web sürümü için güvenlik (sonra)

Web sürümünü kendi alan adında yayına aldığında Render'da `ALLOWED_ORIGIN` değerini
`*` yerine o adresle değiştir (örn. `https://arac-teshis.com`). Böylece başka siteler
backend'ini senin adına kullanamaz.

---

## Railway kullanmak istersen

1. **railway.com** → GitHub ile giriş → **New Project › Deploy from GitHub repo** → `arac-teshis`.
2. Servis ayarları → **Root Directory**: `backend` (Dockerfile ve `railway.json` oradan okunur).
3. **Variables**: `ANTHROPIC_API_KEY`, `GOOGLE_MAPS_API_KEY`, `ALLOWED_ORIGIN=*`.
4. **Settings › Networking › Generate Domain** → çıkan adresi 4. adımdaki `API_BASE_URL` olarak kullan.

## Kendi sunucunda (VPS)

```bash
git clone https://github.com/Atici69/arac-teshis && cd arac-teshis
docker build -t arac-teshis-api backend
docker run -d --restart unless-stopped -p 8787:8787 \
  -v arac-teshis-data:/app/data \
  -e ANTHROPIC_API_KEY=sk-ant-... -e GOOGLE_MAPS_API_KEY=AIza... \
  -e ADMIN_PASSWORD='en-az-10-karakterlik-sifre' \
  -e ADMIN_SESSION_SECRET="$(openssl rand -hex 32)" \
  --name arac-teshis-api arac-teshis-api
```

`-v arac-teshis-data:/app/data` veritabanını kalıcı tutar; güncelleme yaparken konteyneri silip yeniden
kursan da veriler kalır. Yedek: `docker run --rm -v arac-teshis-data:/d -v "$PWD":/b alpine cp /d/arac-teshis.db /b/`

Önüne HTTPS için Caddy veya Nginx koy (iPhone `http://` adreslere bağlanmaz). Yönetim paneli de HTTPS
üzerinden açılmalı: `https://api.senin-alanin.com/admin`.

## Sorun giderme

| Belirti | Neden |
|---|---|
| Uygulamada "Sunucuya ulaşılamadı" | `API_BASE_URL` yanlış ya da APK değişkenden önce derlendi |
| "Yapay zekâ servisi yapılandırılmamış" | `ANTHROPIC_API_KEY` girilmemiş |
| "Servis arama yapılandırılmamış" | `GOOGLE_MAPS_API_KEY` girilmemiş |
| "Servis listesi alınamadı" | Places API (New) açık değil veya anahtar kısıtlaması yanlış |
| `/admin` "Yönetim paneli kapalı" diyor | `ADMIN_PASSWORD` tanımlı değil ya da 10 karakterden kısa |
| Onayladığım servis uygulamada çıkmıyor | Panelde servise konum girilmemiş ya da seçilen uzmanlık kategorisi aramayla uyuşmuyor |
| "Çok fazla istek" | IP başına 10 dakikada 30 istek sınırı; `RATE_LIMIT` ile değiştirilebilir |

Hata ayrıntıları Render'da servis › **Logs** sekmesinde görünür.


---

## Yasal sayfalar, çerez bildirimi ve güvenlik

Backend şu sayfaları sunar (uygulamadaki *Yasal ve gizlilik* ekranı ve kabul ekranı bunlara bağlanır):

| Adres | İçerik |
|---|---|
| `/yasal` | Tüm metinler + satıcı/veri sorumlusu künyesi |
| `/yasal/kvkk` | KVKK Aydınlatma Metni |
| `/yasal/gizlilik` | Gizlilik Politikası |
| `/yasal/cerez` | Çerez Politikası |
| `/yasal/kullanim-kosullari` | Kullanım Koşulları (araca izinli bağlanma, ön teşhis, sorumluluk) |
| `/yasal/acik-riza` | Açık Rıza Metni (yapay zekâ ve harita için yurt dışı aktarım) |
| `/yasal/on-bilgilendirme` | Ön Bilgilendirme Formu |
| `/yasal/mesafeli-satis` | Mesafeli Satış Sözleşmesi |
| `/yasal/iade` | İptal, İade ve Cayma |
| `/yasal/guvenlik` | Bilgi güvenliği ve açık bildirme |
| `/.well-known/security.txt` | Güvenlik iletişim bilgisi |
| `/cerez.js` | Çerez bildirimi (web uygulamasına derlemede otomatik eklenir) |

**Şirket bilgilerini ortam değişkeni olarak gir** (Render › Environment). Boş kalanlar sayfada
sarı `[...]` olarak görünür ve sunucu açılışta uyarı yazar:

| Değişken | Örnek |
|---|---|
| `COMPANY_NAME` | Ad Soyad / Şirket Unvanı |
| `COMPANY_ADDRESS` | Açık adres |
| `COMPANY_TAX` | Vergi dairesi ve numarası |
| `COMPANY_MERSIS` | MERSİS no (şirketse) |
| `COMPANY_EMAIL` | destek@gostergem.com.tr |
| `COMPANY_PHONE` | 0 (xxx) xxx xx xx |
| `COMPANY_KEP` | KEP adresi (varsa) |
| `KVKK_EMAIL` | kvkk@gostergem.com.tr (boşsa COMPANY_EMAIL) |
| `SECURITY_EMAIL` | guvenlik@gostergem.com.tr (boşsa COMPANY_EMAIL) |
| `SITE_URL` | https://gostergem.com.tr |
| `HOSTING_INFO` | Örn. "Natro Bilişim, sunucular Türkiye'de" |

**Yayından önce yapılacaklar (hukuki):**
- Metinleri bir avukata / KVKK danışmanına kontrol ettir; bu metinler şablon niteliğindedir.
- VERBİS kaydı yükümlülüğünü kontrol et (çalışan sayısı ve ciroya göre muafiyet olabilir).
- Yurt dışı aktarım (Anthropic, Google) için standart sözleşme imzalandıysa 5 iş günü içinde
  Kurum'a bildir; imzalanmadıysa uygulamadaki açık rıza akışı kullanılır.
- e-Ticaret yapıyorsan ETBİS kaydı yap.
- Veritabanı yedeklemesini kur (Bilgi Güvenliği sayfası yedek alındığını söyler).
