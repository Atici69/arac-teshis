# Araç Teşhis — Tüm Markalar ve Detaylı Teşhis Analizi

29 Kasım 2026 · Yakup

> Düzenlenebilir sürüm: [Claude dokümanı](https://claude.ai/artifact/CbUoHgcZdnUrvsSBArWWhR)

## Özet

Tüm markalarda ayrıntılı teşhis mümkün, ama yüzde yüz kapsama hiçbir üründe yok; profesyonel cihazlarda bile boşluklar var. Gerçekçi hedef: Türkiye'deki araçların büyük çoğunluğunda motor dışındaki sistemleri de (ABS, airbag, şanzıman, gövde) okuyabilen bir uygulama.

Bunun için üç şey gerekiyor:

- **Haberleşme:** Tüm beyinleri (modülleri) tarayan UDS ve KWP2000 desteği, marka marka modül adresleriyle.
- **Veri:** Markaya özel kodların anlamı. Kendimiz toplayamayız; MOTOR, Autodata veya TecAlliance gibi bir sağlayıcıdan lisanslanmalı.
- **Donanım:** Ucuz ELM327 klonları yetmez; STN çipli (veya muadili) adaptör gerekir.

En büyük engel yeni araçlardaki güvenlik ağ geçitleri. Kodları okumak çoğu zaman mümkün; silmek ve test çalıştırmak resmi yetkilendirme ister. Bypass aparatlarından uzak durulmalı.

Ana karar önerisi: önce ek maliyet olmadan standart OBD'yi sonuna kadar kullanmak, ardından Türkiye'de en yaygın 6 marka grubu için tam modül taramasına geçmek.

## İki katman

Uygulama bugün birinci katmanın bir kısmını okuyor; asıl iş ikinci katman.

| Katman | Ne kapsıyor | Markalar | Bugün durum | Gereken |
| --- | --- | --- | --- | --- |
| 1. Standart OBD | Motor ve emisyon kodları (P0xxx), canlı veri, arıza anı verisi, hazırlık testleri, VIN | Tümü (benzinli 2001+, dizel 2004+) | Kodlar ve canlı veri var | Mod 02, 06, 09, 0A eklenecek |
| 2. Markaya özel | ABS, airbag, şanzıman, klima, gövde, ağ; üreticiye özel kodlar (P1xxx, Bxxxx, Cxxxx, Uxxxx) ve alt durum bilgisi | Marka marka eklenir | Yok | Protokol + modül adresleri + lisanslı veritabanı + iyi adaptör |

## Teknik yol: tüm modülleri taramak

Yeni araçlarda standart yol UDS (ISO 14229): bu protokol açık olan araçlarda tarama cihazı tüm elektronik ünitelere ulaşabilir ([Wikipedia](https://www.wikipedia.org/wiki/Unified_Diagnostic_Services)). Eski araçlarda KWP2000 kullanılır.

| UDS servisi | İşi | Bizdeki kullanımı |
| --- | --- | --- |
| 0x10 | Teşhis oturumu açar | Modüle bağlanmadan önce |
| 0x19 | Arıza kodlarını okur; duruma göre süzer, arıza anı kayıtlarını ve ek kayıtları verir ([kaynak](https://www.cselectricalandelectronics.com/?p=65004)) | Ana tarama komutu |
| 0x14 | Kayıtlı kodları siler | Onayla, ağ geçidi izin veriyorsa |
| 0x22 | Veri tanımlayıcıyla değer okur | Modül parça no, markaya özel canlı veri |
| 0x3E | Oturumu açık tutar | Uzun taramalarda |

Yazılım tarafı bellidir. Asıl emek, her marka ve kasa için modül adreslerini (CAN kimlikleri) ve hangi protokolün kullanıldığını tek tek tanımlamak. Çıktı olarak kullanıcıya modül adı, kod, açıklama ve durum (aktif / geçmiş / aralıklı) gösterilir.

## Kod veritabanı: kimden lisanslanabilir

Markaya özel kodların anlamını kendimiz derleyemeyiz; lisanslı bir sağlayıcı gerekiyor. Fiyatlar açık değil, teklif istenmeli.

| Sağlayıcı | Kapsam | Teslim | Not |
| --- | --- | --- | --- |
| [MOTOR](https://motor.com/products-services/data-products/diagnostic-trouble-codes) | Genel ve markaya özel kodlar; motor, şasi, gövde, ağ (P, C, B, U); teşhis akış şemaları | API, toplu veri, SaaS | Veriyi doğrudan üreticilerden alıyor; ağırlıklı ABD pazarı |
| [Autodata](https://www.autodata-group.com/corporate/api/) | 142 üretici, 34.000+ model | API | Avrupa araçlarında güçlü |
| [TecAlliance / HaynesPro](https://a.storyblok.com/f/297549/x/d6dca87535/gtc-en.pdf) | Avrupa bağımsız yedek parça ve servis pazarı | Lisanslı veritabanı | "Restricted access" lisansında veri yalnızca giriş yapan kullanıcılara gösterilebilir |
| Üreticiden doğrudan ([ETI](https://etools.org/page-484509)) | Marka marka teşhis verisi | Lisans sözleşmesi | Örnek: Hino yıllık 5.000 $; BMW ve Kia ayrı lisans ister |

Türkiye için en uygun aday Avrupa kapsamı güçlü olan Autodata veya TecAlliance. Lisans tipi önemli: kişiye açık uygulamada veriyi göstermek için uygun lisans sözleşmesi gerekecek.

## Yasal zemin

AB'de üreticiler, bağımsız şirketlere OBD bilgisine, teşhis araçlarına ve teknik dokümanlara kısıtlamasız, standart ve ayrım gözetmeyen erişim vermek zorunda ([2018/858 Madde 61](https://legislation.gov.uk/eur/2018/858/chapter/XIV/adopted)). 2026'da güncellenen kurallar, üreticilerin bu erişimi yalnızca yönetmelikte sayılan koşullara bağlayabileceğini netleştiriyor ([2026/699](https://eur-lex.europa.eu/eli/reg_del/2026/699/oj/eng)).

Güvenlikle ilgili işlevlere (anahtar, imobilizer vb.) erişim ise onaylı bağımsız işletmelerle sınırlı; bunun için SERMI onay süreci var ([2021/1244](https://eur-lex.europa.eu/eli/reg_del/2021/1244/oj)). Bu işlevler uygulamanın kapsamı dışında kalmalı.

Türkiye'deki uygulaması bir avukata sorulmalı (açık soru).

## Engel: güvenlik ağ geçitleri

Yeni araçlarda OBD soketinin arkasında bir güvenlik modülü (SGW) var; kod okumayı çoğu zaman serbest bırakıyor, silme ve testleri yetkilendirmeye bağlıyor.

| Marka grubu | Durum | Okuma | Silme / test |
| --- | --- | --- | --- |
| Stellantis (Fiat, Jeep, Alfa Romeo) | 2018 modellerinden itibaren SGW ([kaynak](https://www.vehicleservicepros.com/service-repair/the-garage/ask-the-expert-and-tech-tips/blog/55299783/bosch-diagnostics-tech-tip-secure-gateway-access-sgw)) | Serbest: dış cihazlara "sadece görüntüleme" izni ([NHTSA](https://static.nhtsa.gov/odi/tsbs/2022/MC-10221422-9999.pdf)) | AutoAuth ile, sertifikalı ve internete bağlı cihaz |
| VW, Audi, SEAT, Skoda | Kısmi kilit (SFD) ([Bosch](https://ap.boschaftermarket.com/au/en/news/latest-news/sda/)) | Çoğunlukla serbest | Üretici yetkilendirmesi |
| Mercedes-Benz | Güvenlik anahtarı, yeni modellerde SGW | Kısmen | Yetkilendirme |
| Ford | Bazı modüllerde (özellikle sürüş destek sistemleri) kilit | Genelde serbest | Yetkilendirme |
| Hyundai, Kia | Güvenlik anahtarı | Genelde serbest | Yetkilendirme |

Piyasada SGW'yi atlatan bypass aparatları satılıyor. Bunlar üreticinin siber güvenlik önlemini devre dışı bırakıyor; uygulamada önerilmemeli veya satılmamalı. Doğru yol AutoAuth gibi resmi yetkilendirme sistemleriyle entegrasyon.

## Donanım: adaptör seçimi

Markaya özel tarama için STN çipli (veya muadili) bir adaptör şart; ucuz ELM327 klonları bu işte yetersiz kalır.

| Özellik | ELM327 klon | STN çipli (örn. OBDLink) |
| --- | --- | --- |
| Tüm OBD-II protokolleri | Evet | Evet |
| Genişletilmiş komut seti | Hayır | Evet |
| Güncellenebilir yazılım | Hayır | Evet |
| Büyük mesaj belleği (çok kareli UDS cevapları) | Hayır | Evet |
| Uyku modu, hız | Zayıf | İyi |

Kaynaklar: [STN1110 vs ELM327](https://forums.parallax.com/uploads/attachments/47054/82053.pdf), [ScanTool SSS](https://scantool.net/faqs/).

Kendi markalı adaptör siparişinde üreticiden STN2120 veya eşdeğer çip, BLE ve CAN desteği istenmeli. Mevcut ucuz adaptör sahipleri için uygulama 1. katmanla çalışmaya devam eder.

## Türkiye pazarına göre öncelik

Trafikteki araçların ortalama yaşı 14,2 ([TÜİK, Aralık 2025](https://www.alomaliye.com/2026/01/16/2025-yilinda-2-milyon-368-bin-538-adet-tasitin-trafige-kaydi-yapildi/)); yani filonun büyük kısmı güvenlik ağ geçidi öncesi ve erişimi kolay araçlar. Kayıtlı otomobillerin %32,0'ı dizel, %31,0'ı benzinli, %29,1'i LPG'li ([Eylül 2026](https://www.24saatgazetesi.com/trafige-kaydi-yapilan-tasit-sayisi-eylul-ayinda-yuzde-18-azaldi)); dizel payı DPF, EGR ve enjektör kodlarını öne çıkarıyor.

| Öncelik | Marka grubu | Neden |
| --- | --- | --- |
| 1 | Renault, Dacia | Eylül 2026 yeni kayıtlarda %16,1 ile lider; trafikte de en yaygın |
| 2 | Fiat ve Stellantis (Peugeot, Citroën, Opel) | Eski filoda çok yaygın; 2018+ Fiat'ta SGW var, okuma serbest |
| 3 | Volkswagen grubu (VW, Audi, SEAT, Skoda) | Yeni kayıtlarda %7,1; geniş eski filo |
| 4 | Hyundai, Kia | Yeni kayıtlarda Hyundai %8,6 |
| 5 | Toyota | İlk sıralarda; hibrit payı artıyor |
| 6 | Ford | Ticari araçlarda yaygın |
| Ayrı çalışma | TOGG | Yeni kayıtlarda %9,8; elektrikli, teşhis erişimi ayrıca araştırılmalı |

Yeni kayıt payları: [TÜİK, Eylül 2026](https://www.24saatgazetesi.com/trafige-kaydi-yapilan-tasit-sayisi-eylul-ayinda-yuzde-18-azaldi). Eski filonun marka dağılımı yeni kayıtlardan farklı; sıralama TÜİK'in toplam filo verisiyle kesinleştirilmeli.

## Yol haritası

Önce ücretsiz katman, sonra lisanslı tam tarama.

```
┌─ 1. Standart OBD'yi tamamla ─────────────────────────── şimdi, ek maliyet yok ─┐
│ Tüm markalar: VIN ile otomatik araç tanıma, arıza anı verisi (mod 02)          │
│ Hazırlık testleri ve mod 06 sonuçları, kalıcı kodlar (mod 0A)                  │
│ Ucuz adaptörlerle de çalışır                                                   │
└────────────────────────────────────────────────────────────────────────────────┘
   ◇ Kapı: veri lisansı imzalandı, STN çipli adaptör numunesi test edildi
┌─ 2. Tüm modüller: öncelikli 6 marka grubu ─────────────────────────────────────┐
│ Renault/Dacia, Fiat ve Stellantis, VW grubu, Hyundai/Kia, Toyota, Ford         │
│ UDS 0x19 ve KWP2000 ile ABS, airbag, şanzıman, gövde taraması                  │
│ Lisanslı veritabanından Türkçe açıklama                                        │
└────────────────────────────────────────────────────────────────────────────────┘
   ◇ Kapı: şirket kaydı, AutoAuth ve VW SFD yetkilendirmesi
┌─ 3. Yetkili işlemler ──────────────────────────────────────────────────────────┐
│ Güvenlik ağ geçidi olan araçlarda kod silme ve testler                         │
│ Yalnızca resmi yetkilendirmeyle, bypass aparatı yok                            │
└────────────────────────────────────────────────────────────────────────────────┘
   │
┌─ 4. Kendi verimiz ─────────────────────────────────────────────────────────────┐
│ Hangi kodun hangi parçayla çözüldüğü: kullanıcı ve servis verisi               │
│ Yapay zekâ kodu, arıza anı verisini ve araç modelini birlikte yorumlar         │
│ Rakiplerin kopyalayamayacağı avantaj                                           │
└────────────────────────────────────────────────────────────────────────────────┘
```

Birinci aşama hemen başlayabilir ve tüm markalarda çalışır. İkinci aşama veri lisansı ve iyi adaptörle, üçüncüsü resmi yetkilendirmeyle açılır. Dördüncü aşama baştan itibaren veri toplayarak büyür.

## Veri sağlayıcılarına teklif talebi

Aşağıdaki metin MOTOR, Autodata ve TecAlliance'a aynı şekilde gönderilebilir. Köşeli parantezleri doldur.

**Konu:** Request for quote — DTC data licensing for a consumer diagnostic app (Turkey)

Dear [Company] team,

We are [COMPANY NAME], building a consumer vehicle diagnostics app for Android, iOS and web in Turkey. Drivers connect a Bluetooth LE OBD adapter (sold by us) and see their fault codes explained in Turkish, with referral to nearby repair shops.

We would like a quote for licensing your diagnostic trouble code data:

1. Coverage: generic and manufacturer-specific DTCs (P, C, B, U) for passenger cars and light commercial vehicles, model years 2000 to current.
2. Priority makes: Renault, Dacia, Fiat, Peugeot, Citroën, Opel, Volkswagen, Audi, SEAT, Skoda, Hyundai, Kia, Toyota, Ford.
3. Content: code description, probable causes, related components; diagnostic flowcharts if available. Module (ECU) addressing and enhanced PID definitions if you offer them.
4. Delivery: API (preferred) or bulk data, with update frequency.
5. Licence: display to logged-in end users in a mobile app; translation of descriptions into Turkish by us or by you.
6. Pricing: setup fee, annual fee, and per-lookup or per-user pricing. Expected volume: [X] lookups / month in year one.
7. Trial or sample dataset for evaluation.

Best regards,
[NAME], [TITLE]
[PHONE] · [EMAIL] · [WEBSITE]

## Açık sorular ve sonraki adımlar

- [ ] Veri sağlayıcılarına teklif talebini gönder (MOTOR, Autodata, TecAlliance)
- [ ] AB 2018/858 kurallarının Türkiye'deki karşılığını bir avukata sor
- [ ] TOGG'un teşhis erişim politikasını araştır
- [ ] Adaptör üreticisinden STN2120 veya eşdeğer çipli numune iste
- [ ] TÜİK toplam filo marka dağılımıyla öncelik sırasını kesinleştir
- [ ] 1. aşamayı (mod 02, 06, 09, 0A ve VIN ile otomatik araç tanıma) uygulamaya ekle
- [ ] AutoAuth ve VW SFD için şirket kaydı şartlarını öğren (3. aşama öncesi)
