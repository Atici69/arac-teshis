# Teşhis Sonucundan Yedek Parça Pazaryerine

## Mevcut durum (29.11.2026)
- `app/lib/screens/shop_screen.dart` mevcut; şu an OBD-II Bluetooth LE adaptörü için tanıtım/uyumluluk ve dış satın alma bağlantısı ekranıdır.
- Dosyada ürün adı/fiyatının backend'den gelmesi mağaza hazır olunca yapılacak olarak TODO bırakılmış.
- Arıza teşhisi sonucundan yedek parça kataloğuna, satıcı listesine veya uygulama içi sipariş/komisyon akışına bağlanan bir özellik henüz yok.
- Bu nedenle mevcut mağaza ekranı kaldırılmayacak; adaptör ürünü mağazada kalacak, mağaza kapsamı genişletilecek.

## Araç kimliği ve parça uyumluluğu (kritik gereksinim)
- Kullanıcıdan ilk aşamada ruhsatın fotoğrafını veya tam şasi numarasını zorunlu isteme. Önce marka, model, model yılı, motor tipi/yakıt, motor hacmi/gücü ve gerekiyorsa kasa/şanzıman seçimiyle aracı tanımlat.
- Araç seçimi için mümkünse marka-model-yıl ve motor/kasa alt seçenekleriyle araç kataloğu (fitment) kullan; serbest metin tek başına uyumluluk kanıtı sayılmasın.
- VIN/şasi numarası (17 karakterli VIN olan araçlarda) isteğe bağlı, kullanıcı açıkça onay verirse ve güvenilir bir VIN çözümleme/araç kataloğu entegrasyonu mevcutsa kullanılsın. VIN tek başına her parçanın uyumunu garanti etmez; üretim tarihi, motor kodu, donanım/PR kodu, OEM parça numarası veya fiziksel ölçü gibi ek bilgiler gerekebilir.
- Ruhsattan veri girişi yapılacaksa kullanıcı alanları elle seçebilsin; fotoğraf yükleme zorunlu olmasın. Fotoğraftan otomatik okuma daha sonra, açık rıza ve güvenli veri işleme ile eklenebilir. Gereksiz ruhsat alanları (ad, adres, plaka) saklanmasın.
- Arıza kodu -> olası sistem/arıza nedenleri -> teknisyen doğrulaması/ek belirti -> olası parça/OEM referansı -> araç fitment kontrolü -> satıcı teklifleri sırası izlenir. DTC tek başına “şu parça kesin arızalı, değiştir” sonucuna dönüştürülmez.
- Parça eşleşmesinde OEM numarası, üretici çapraz referansı, araç katalog fitment verisi ve satıcı tarafından sağlanan uyumluluk listesi karşılaştırılır. Kaynak ve kontrol seviyesi kayıt altına alınır.
- Ürün kartında uyumluluk durumu açıkça gösterilir: “Araç bilgileriyle eşleşti”, “Ek bilgi gerekli” veya “Uyumluluk doğrulanmadı”. “Kesin uyumlu” etiketi yalnızca güvenilir fitment verisiyle doğrulanmışsa kullanılabilir.
- Satın almadan önce araç bilgileri ve parça numarası kullanıcıya son kez gösterilir; emin olunmayan eşleşmelerde satın alma yerine uzman/satıcı teyidi istenir.
- Veri saklama: VIN/ruhsat verisi kişisel veriyle ilişkilendirilebilir. Asgari veri, açık bilgilendirme, erişim kontrolü, saklama süresi ve silme mekanizması tasarlanır; VIN varsayılan olarak sipariş/hesapta sürekli tutulmaz.

## Hedef kullanıcı akışı
1. Teşhis sonucu bir veya daha fazla olası parça/ürün eşleştirmesi sunar. Kod tek başına kesin parça değişimi emri değildir; öneri, belirsizlik ve gerekli kontrol adımları açıkça gösterilir.
2. Kullanıcı araç bilgilerini seçer; marka/model/yıl ve motor/kasa bilgileriyle başlar. Gerekirse isteğe bağlı VIN veya OEM numarasıyla eşleşmeyi daraltır.
3. Uygun parçalar satıcı teklifleriyle listelenir: marka, parça numarası/OEM referansı, uyumluluk, fiyat, stok, kargo, satıcı ve iade koşulu.
4. Ürün ayrıntısı, sepet ve sipariş/ödeme akışı aynı uygulamada yer alır; gerçek ödeme sağlayıcısı ve satıcı sözleşmeleri yapılandırılmadan ödeme alınmaz.
5. Sipariş kaydı, satıcıya sipariş bildirimi, kargo durumu, iptal/iade ve müşteri destek akışları eklenir.

## Satıcı ve gelir modeli
- Satıcı başvurusu, doğrulama/onay, mağaza profili ve ürün/teklif yönetimi.
- Platform komisyonu sipariş satırında açıkça hesaplanır; oran yönetim panelinden yapılandırılır, örnek oran sabit kodlanmaz.
- Komisyon yalnızca tamamlanmış ve iade/iptal kuralları netleşmiş satışlara göre muhasebeleştirilir.
- Ödeme sağlayıcısının pazar yeri/alt üye işyeri desteği, satıcı ödemeleri, fatura ve vergi sorumlulukları ayrıca tasarlanır.

## İlk geliştirme sırası
1. Mağaza ekranını kategori/arama ve ürün listeleme girişine dönüştür; OBD adaptörünü ürün olarak koru.
2. Backend veri modeli ve API: ürün, satıcı, teklif/stok/fiyat, araç-ürün uyumluluğu, sepet, sipariş ve komisyon.
3. Araç tanımlama/fitment modülü ve teşhis sonuçlarına parça eşleştirme alanı ekle.
4. Satıcı paneli ve yönetici onay/moderasyon.
5. Ödeme, sipariş, kargo, iptal/iade ve komisyon hesaplama.
6. Testler: uyumluluk hatası, stok/fiyat güncellemesi, çift sipariş, iptal/iade, komisyon ve ödeme güvenliği.

## Güvenlik ve doğruluk
- Arıza kodundan doğrudan kesin parça değişimi iddiası yapılmaz.
- Araç uyumluluğu teyit edilmeden “kesin uyumlu” etiketi gösterilmez.
- Ürün/satıcı içeriği doğrulanır; fiyat ve stok için güncellik zamanı gösterilir.
- Kart/ödeme bilgileri uygulama backend'inde saklanmaz; PCI uyumlu ödeme sağlayıcısı kullanılır.
- Satıcı ve müşteri kişisel verileri için KVKK, mesafeli satış, satıcı sözleşmesi, fatura ve iade süreçleri hukuk/uzman incelemesiyle tamamlanır.

## Kapsam notu
Bu doküman geliştirme kapsamını kaydeder; tek başına çalışan ürün kataloğu, ödeme veya pazar yeri kurulduğu anlamına gelmez. Uygulama kodu adım adım geliştirilecek ve test edilecektir.
