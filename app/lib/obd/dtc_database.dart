import 'models.dart';

/// Sık görülen genel (SAE) arıza kodlarının Türkçe karşılıkları.
/// Listede olmayan kodlar için [lookupDtc] kod grubuna göre genel bir açıklama üretir
/// ve uygulama ayrıntılı açıklamayı backend'deki yapay zekâdan ister.
const _db = <String, DtcInfo>{
  'P0087': DtcInfo(code: 'P0087', title: 'Yakıt rayı basıncı çok düşük', system: 'Yakıt', severity: Severity.urgent,
      explanation: 'Enjektörlere giden yakıt basıncı olması gerekenden düşük. Motor tekleyebilir, güç kaybedebilir veya stop edebilir.',
      driveAdvice: 'Uzun yola çıkmayın, en kısa sürede servise gidin.',
      possibleCauses: ['Tıkalı yakıt filtresi', 'Yakıt pompası', 'Basınç sensörü'], serviceCategory: 'yakit'),
  'P0100': DtcInfo(code: 'P0100', title: 'Hava akış (MAF) sensörü devre arızası', system: 'Motor', severity: Severity.watch,
      explanation: 'Motora giren havayı ölçen sensörden sinyal alınamıyor. Yakıt tüketimi artabilir.',
      driveAdvice: 'Sürülebilir, ama birkaç gün içinde kontrol ettirin.',
      possibleCauses: ['Kirli veya arızalı MAF sensörü', 'Soket/kablo', 'Hava kaçağı']),
  'P0101': DtcInfo(code: 'P0101', title: 'Hava akış (MAF) sensörü ölçüm hatası', system: 'Motor', severity: Severity.watch,
      explanation: 'Ölçülen hava miktarı beklenen değerlerle uyuşmuyor.',
      driveAdvice: 'Sürülebilir, kontrol ettirin.',
      possibleCauses: ['Kirli MAF sensörü', 'Hava filtresi', 'Emme kaçağı']),
  'P0113': DtcInfo(code: 'P0113', title: 'Emme havası sıcaklık sensörü sinyali yüksek', system: 'Motor', severity: Severity.info,
      explanation: 'Emme havası sıcaklık sensöründen gelen sinyal normalin dışında.',
      driveAdvice: 'Acil değil, bakımda kontrol ettirin.',
      possibleCauses: ['Sensör', 'Kopuk kablo veya soket']),
  'P0115': DtcInfo(code: 'P0115', title: 'Motor sıcaklık sensörü devre arızası', system: 'Soğutma', severity: Severity.watch,
      explanation: 'Motor suyu sıcaklığını ölçen sensörden doğru bilgi gelmiyor. Fan zamanında çalışmayabilir.',
      driveAdvice: 'Hararet göstergesini izleyin, kısa sürede kontrol ettirin.',
      possibleCauses: ['Sensör', 'Kablo/soket'], serviceCategory: 'sogutma'),
  'P0128': DtcInfo(code: 'P0128', title: 'Motor yeterince ısınmıyor (termostat)', system: 'Soğutma', severity: Severity.watch,
      explanation: 'Motor çalışma sıcaklığına geç ulaşıyor. Genellikle termostat açık kalmıştır; tüketim artar, kalorifer geç ısınır.',
      driveAdvice: 'Sürülebilir, termostatı değiştirtin.',
      possibleCauses: ['Termostat açık kalmış', 'Sıcaklık sensörü'], serviceCategory: 'sogutma'),
  'P0130': DtcInfo(code: 'P0130', title: 'Oksijen (lambda) sensörü devre arızası', system: 'Emisyon', severity: Severity.watch,
      explanation: 'Egzozdaki oksijen sensörü düzgün çalışmıyor. Yakıt ayarı bozulabilir.',
      driveAdvice: 'Sürülebilir, kontrol ettirin.', possibleCauses: ['Lambda sensörü', 'Kablo', 'Egzoz kaçağı']),
  'P0133': DtcInfo(code: 'P0133', title: 'Oksijen sensörü yavaş tepki veriyor', system: 'Emisyon', severity: Severity.watch,
      explanation: 'Lambda sensörü yaşlanmış olabilir; yakıt tüketimi artabilir.',
      driveAdvice: 'Sürülebilir, kontrol ettirin.', possibleCauses: ['Eskimiş lambda sensörü', 'Egzoz kaçağı']),
  'P0171': DtcInfo(code: 'P0171', title: 'Karışım fakir (fazla hava, az yakıt)', system: 'Motor', severity: Severity.watch,
      explanation: 'Motor, yakmak için gereğinden az yakıt alıyor. Çoğunlukla hava kaçağı veya yakıt beslemesi kaynaklıdır.',
      driveAdvice: 'Sürülebilir, ama ihmal edilirse motor zarar görebilir.',
      possibleCauses: ['Vakum/hava kaçağı', 'Kirli MAF', 'Yakıt basıncı düşük', 'Tıkalı enjektör']),
  'P0172': DtcInfo(code: 'P0172', title: 'Karışım zengin (fazla yakıt)', system: 'Motor', severity: Severity.watch,
      explanation: 'Motor gereğinden fazla yakıt alıyor; tüketim artar, katalizör zarar görebilir.',
      driveAdvice: 'Sürülebilir, kontrol ettirin.', possibleCauses: ['Kaçıran enjektör', 'MAF sensörü', 'Lambda sensörü']),
  'P0201': DtcInfo(code: 'P0201', title: 'Enjektör devre arızası – 1. silindir', system: 'Yakıt', severity: Severity.urgent,
      explanation: '1. silindirin enjektörüne elektrik sinyali gitmiyor veya enjektör arızalı. Motor tekler.',
      driveAdvice: 'Zorlamadan en yakın servise gidin.', possibleCauses: ['Enjektör', 'Kablo/soket'], serviceCategory: 'yakit'),
  'P0234': DtcInfo(code: 'P0234', title: 'Turbo basıncı aşırı yüksek', system: 'Turbo', severity: Severity.urgent,
      explanation: 'Turbo gereğinden fazla basınç üretiyor. Motor korumaya geçebilir.',
      driveAdvice: 'Gaza yüklenmeyin, servise gidin.', possibleCauses: ['Wastegate/aktüatör', 'Basınç sensörü', 'Vakum hortumu'], serviceCategory: 'turbo'),
  'P0299': DtcInfo(code: 'P0299', title: 'Turbo basıncı düşük', system: 'Turbo', severity: Severity.watch,
      explanation: 'Turbo yeterli basınç üretmiyor; araçta belirgin güç kaybı olur.',
      driveAdvice: 'Sürülebilir ama güç düşük olur; kısa sürede kontrol ettirin.',
      possibleCauses: ['Turbo hortumu çatlak/kaçak', 'Turbo', 'EGR', 'Basınç sensörü'], serviceCategory: 'turbo'),
  'P0300': DtcInfo(code: 'P0300', title: 'Birden fazla silindirde ateşleme hatası', system: 'Ateşleme', severity: Severity.urgent,
      explanation: 'Motor tekliyor. Yanmayan yakıt katalizörü bozabilir.',
      driveAdvice: 'Motor lambası yanıp sönüyorsa sürüşü durdurun.',
      possibleCauses: ['Bujiler', 'Ateşleme bobinleri', 'Enjektörler', 'Hava kaçağı'], serviceCategory: 'motor'),
  'P0301': DtcInfo(code: 'P0301', title: 'Ateşleme hatası – 1. silindir', system: 'Ateşleme', severity: Severity.urgent,
      explanation: '1. silindir düzgün yanmıyor, motor tekliyor.',
      driveAdvice: 'Uzun yola çıkmayın, kısa sürede servise gidin.', possibleCauses: ['Buji', 'Bobin', 'Enjektör'], serviceCategory: 'motor'),
  'P0302': DtcInfo(code: 'P0302', title: 'Ateşleme hatası – 2. silindir', system: 'Ateşleme', severity: Severity.urgent,
      explanation: '2. silindir düzgün yanmıyor, motor tekliyor.',
      driveAdvice: 'Uzun yola çıkmayın, kısa sürede servise gidin.', possibleCauses: ['Buji', 'Bobin', 'Enjektör'], serviceCategory: 'motor'),
  'P0303': DtcInfo(code: 'P0303', title: 'Ateşleme hatası – 3. silindir', system: 'Ateşleme', severity: Severity.urgent,
      explanation: '3. silindir düzgün yanmıyor, motor tekliyor.',
      driveAdvice: 'Uzun yola çıkmayın, kısa sürede servise gidin.', possibleCauses: ['Buji', 'Bobin', 'Enjektör'], serviceCategory: 'motor'),
  'P0304': DtcInfo(code: 'P0304', title: 'Ateşleme hatası – 4. silindir', system: 'Ateşleme', severity: Severity.urgent,
      explanation: '4. silindir düzgün yanmıyor, motor tekliyor.',
      driveAdvice: 'Uzun yola çıkmayın, kısa sürede servise gidin.', possibleCauses: ['Buji', 'Bobin', 'Enjektör'], serviceCategory: 'motor'),
  'P0335': DtcInfo(code: 'P0335', title: 'Krank mili sensörü arızası', system: 'Motor', severity: Severity.urgent,
      explanation: 'Motor devrini ölçen sensörden sinyal yok. Araç çalışmayabilir veya yolda stop edebilir.',
      driveAdvice: 'Yolda kalma riski var, servise gidin.', possibleCauses: ['Krank sensörü', 'Kablo/soket'], serviceCategory: 'motor'),
  'P0340': DtcInfo(code: 'P0340', title: 'Eksantrik mili sensörü arızası', system: 'Motor', severity: Severity.watch,
      explanation: 'Eksantrik konum sensöründen sinyal alınamıyor; marş geç alabilir.',
      driveAdvice: 'Kısa sürede kontrol ettirin.', possibleCauses: ['Sensör', 'Kablo', 'Triger kayması'], serviceCategory: 'motor'),
  'P0380': DtcInfo(code: 'P0380', title: 'Kızdırma bujisi devre arızası', system: 'Dizel', severity: Severity.watch,
      explanation: 'Dizel motorda soğukta ilk çalıştırmayı kolaylaştıran kızdırma sistemi çalışmıyor.',
      driveAdvice: 'Sürülebilir; soğuk havalarda marş zorlanabilir.', possibleCauses: ['Kızdırma bujisi', 'Kızdırma rölesi'], serviceCategory: 'dizel'),
  'P0400': DtcInfo(code: 'P0400', title: 'EGR akış arızası', system: 'Emisyon', severity: Severity.watch,
      explanation: 'Egzoz gazı geri dönüş (EGR) sisteminde akış sorunu var.',
      driveAdvice: 'Sürülebilir, kontrol ettirin.', possibleCauses: ['EGR valfi kirli/arızalı', 'Vakum hortumu'], serviceCategory: 'dizel'),
  'P0401': DtcInfo(code: 'P0401', title: 'EGR akışı yetersiz', system: 'Emisyon', severity: Severity.watch,
      explanation: 'EGR valfi kurumla tıkanmış olabilir. Rölantide titreme ve güç kaybı görülebilir.',
      driveAdvice: 'Sürülebilir, temizletin veya kontrol ettirin.', possibleCauses: ['EGR valfi tıkalı', 'EGR soğutucusu', 'Sensör'], serviceCategory: 'dizel'),
  'P0420': DtcInfo(code: 'P0420', title: 'Katalizör verimi düşük', system: 'Emisyon', severity: Severity.watch,
      explanation: 'Katalitik konvertör egzoz gazlarını yeterince temizlemiyor. Muayeneden geçmeyebilir.',
      driveAdvice: 'Sürülebilir, ama muayene öncesi çözülmeli.', possibleCauses: ['Katalizör', 'Arka lambda sensörü', 'Egzoz kaçağı'], serviceCategory: 'egzoz'),
  'P0442': DtcInfo(code: 'P0442', title: 'Yakıt buharı sisteminde küçük kaçak', system: 'Emisyon', severity: Severity.info,
      explanation: 'Çoğu zaman yakıt deposu kapağının iyi kapanmamasından olur.',
      driveAdvice: 'Depo kapağını kontrol edin; lamba birkaç sürüşte sönebilir.', possibleCauses: ['Depo kapağı', 'EVAP hortumu', 'Kanister valfi']),
  'P0455': DtcInfo(code: 'P0455', title: 'Yakıt buharı sisteminde büyük kaçak', system: 'Emisyon', severity: Severity.info,
      explanation: 'Yakıt buharı sisteminde belirgin bir kaçak var; benzin kokusu gelebilir.',
      driveAdvice: 'Depo kapağını kontrol edin, koku varsa servise gidin.', possibleCauses: ['Depo kapağı', 'Kopuk EVAP hortumu']),
  'P0500': DtcInfo(code: 'P0500', title: 'Araç hız sensörü arızası', system: 'Şanzıman', severity: Severity.watch,
      explanation: 'Hız bilgisi alınamıyor; kilometre saati ve vites geçişleri etkilenebilir.',
      driveAdvice: 'Kısa sürede kontrol ettirin.', possibleCauses: ['Hız sensörü', 'Kablo', 'ABS sensörü']),
  'P0505': DtcInfo(code: 'P0505', title: 'Rölanti kontrol sistemi arızası', system: 'Motor', severity: Severity.watch,
      explanation: 'Rölanti devri düzensiz; araç rölantide stop edebilir.',
      driveAdvice: 'Sürülebilir, kontrol ettirin.', possibleCauses: ['Kirli gaz kelebeği', 'Rölanti motoru', 'Hava kaçağı']),
  'P0562': DtcInfo(code: 'P0562', title: 'Sistem voltajı düşük', system: 'Elektrik', severity: Severity.urgent,
      explanation: 'Aracın elektrik voltajı düşük. Akü veya şarj dinamosu (alternatör) sorunlu olabilir.',
      driveAdvice: 'Yolda kalma riski var, aküyü ve şarjı ölçtürün.', possibleCauses: ['Zayıf akü', 'Alternatör', 'Gevşek akü kutup başı'], serviceCategory: 'elektrik'),
  'P0606': DtcInfo(code: 'P0606', title: 'Motor beyni (ECU) iç arızası', system: 'Elektronik', severity: Severity.urgent,
      explanation: 'Motor kontrol ünitesi kendi iç testinde hata buldu.',
      driveAdvice: 'Servise gidin; önce akü ve şaseler kontrol edilmeli.', possibleCauses: ['ECU', 'Zayıf akü/voltaj', 'Şase bağlantısı'], serviceCategory: 'elektrik'),
  'P0700': DtcInfo(code: 'P0700', title: 'Şanzıman kontrol sistemi arızası', system: 'Şanzıman', severity: Severity.watch,
      explanation: 'Otomatik şanzıman beyni bir arıza kaydetti. Ayrıntı için şanzıman modülünün taranması gerekir.',
      driveAdvice: 'Vites geçişleri sertse servise gidin.', possibleCauses: ['Şanzıman sensör/selenoidleri', 'Şanzıman yağı'], serviceCategory: 'sanziman'),
  'P2002': DtcInfo(code: 'P2002', title: 'Partikül filtresi (DPF) verimi düşük', system: 'Emisyon', severity: Severity.urgent,
      explanation: 'Egzozdaki kurumu tutan filtre dolmuş veya hasarlı olabilir. Kısa mesafe kullanımda filtre kendini temizleyemez; motor gücü düşebilir.',
      driveAdvice: 'Kısa süre sürülebilir ama ihmal edilirse turbo zarar görebilir. Bu hafta servise gidin.',
      possibleCauses: ['DPF tıkanması', 'Fark basınç sensörü', 'Sensör hortumu kaçağı'], serviceCategory: 'dpf'),
  'P242F': DtcInfo(code: 'P242F', title: 'Partikül filtresinde (DPF) kül birikimi', system: 'Emisyon', severity: Severity.urgent,
      explanation: 'DPF içinde rejenerasyonla yakılamayan kül birikmiş. Filtre temizlenmeli veya değişmeli.',
      driveAdvice: 'Servise gidin; araç güç kaybı moduna geçebilir.', possibleCauses: ['DPF kül dolumu', 'Yüksek yağ tüketimi'], serviceCategory: 'dpf'),
  'U0100': DtcInfo(code: 'U0100', title: 'Motor beyni ile iletişim kaybı', system: 'Ağ (CAN)', severity: Severity.urgent,
      explanation: 'Aracın elektronik üniteleri motor beyniyle haberleşemiyor.',
      driveAdvice: 'Servise gidin; önce akü voltajı ve sigortalar kontrol edilmeli.', possibleCauses: ['Akü/voltaj', 'CAN hattı kablosu', 'ECU'], serviceCategory: 'elektrik'),
};

const _systems = {
  'P': 'Motor / Şanzıman',
  'C': 'Şasi (fren, direksiyon)',
  'B': 'Gövde (airbag, klima, kapılar)',
  'U': 'Ağ / Haberleşme',
};

/// P0xxx alt grupları
const _pGroups = {
  '0': 'Yakıt ve hava ölçümü',
  '1': 'Yakıt ve hava ölçümü',
  '2': 'Yakıt enjeksiyonu',
  '3': 'Ateşleme / tekleme',
  '4': 'Emisyon kontrolü',
  '5': 'Hız ve rölanti kontrolü',
  '6': 'Motor beyni (ECU)',
  '7': 'Şanzıman',
  '8': 'Şanzıman',
  '9': 'Şanzıman',
};

bool isKnownDtc(String code) => _db.containsKey(code.toUpperCase());

/// Kodun Türkçe bilgisini döndürür. Veritabanında yoksa kod grubundan genel bir bilgi üretir.
DtcInfo lookupDtc(String code) {
  final c = code.toUpperCase();
  final known = _db[c];
  if (known != null) return known;

  final letter = c.isNotEmpty ? c[0] : 'P';
  var system = _systems[letter] ?? 'Bilinmeyen sistem';
  if (letter == 'P' && c.length >= 3 && c[1] == '0') {
    system = _pGroups[c[2]] ?? system;
  }
  final manufacturer = c.length >= 2 && (c[1] == '1' || c[1] == '3');
  return DtcInfo(
    code: c,
    title: manufacturer ? 'Üreticiye özel arıza kodu' : 'Arıza kodu: $system',
    explanation: manufacturer
        ? 'Bu kod araç markanıza özel. Ayrıntılı açıklama hazırlanıyor.'
        : 'Bu kod "$system" ile ilgili. Ayrıntılı açıklama hazırlanıyor.',
    driveAdvice: 'Lamba kırmızıysa veya araçta belirgin bir sorun varsa sürüşü durdurun.',
    severity: letter == 'U' || letter == 'C' ? Severity.urgent : Severity.watch,
    system: system,
  );
}
