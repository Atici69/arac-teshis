import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/common.dart';

/// Gösterge lambası sözlüğü (internetsiz çalışır).
class Lamp {
  final String name;
  final String color; // kırmızı | sarı | yeşil | mavi
  final String meaning;
  final String advice;
  final String tags; // arama için
  const Lamp(this.name, this.color, this.meaning, this.advice, [this.tags = '']);
}

const lamps = <Lamp>[
  // Kırmızı: hemen dur
  Lamp('Yağ basıncı (yağdanlık)', 'kırmızı', 'Motor yağ basıncı düştü; motor yağsız kalabilir.',
      'Güvenli yerde hemen dur, motoru kapat. Yağ seviyesine bak; servisi ara.', 'yağ oil'),
  Lamp('Hararet (termometre)', 'kırmızı', 'Motor aşırı ısındı.', 'Dur, motoru kapat. Motor soğumadan radyatör kapağını açma; servisi ara.', 'sıcaklık su antifriz'),
  Lamp('Akü / şarj', 'kırmızı', 'Alternatör aküyü şarj etmiyor.', 'Gereksiz elektrik tüketicilerini kapat, en yakın servise git; araç birazdan durabilir.', 'akü alternatör kayış'),
  Lamp('Fren sistemi (!)', 'kırmızı', 'El freni çekili, fren hidroliği az ya da fren sisteminde arıza.',
      'El frenini kontrol et. Sönmüyorsa sürme; fren hidroliğini kontrol ettir.', 'fren el freni hidrolik'),
  Lamp('Hava yastığı', 'kırmızı', 'Hava yastığı / emniyet kemeri gergi sisteminde arıza.', 'Kazada hava yastığı açılmayabilir. Kısa sürede servise git.', 'airbag srs'),
  Lamp('Direksiyon (direksiyon simidi !)', 'kırmızı', 'Elektrikli direksiyon yardımcısında arıza.', 'Direksiyon ağırlaşabilir. Dikkatli sür, servise git.', 'eps direksiyon'),
  Lamp('Emniyet kemeri', 'kırmızı', 'Kemer takılı değil.', 'Kemerini tak.', 'kemer'),
  Lamp('Kapı / bagaj açık', 'kırmızı', 'Bir kapı, kaput veya bagaj tam kapanmamış.', 'Durup kapıları kontrol et.', 'kapı bagaj kaput'),
  // Sarı: kısa sürede kontrol
  Lamp('Motor arıza (motor şekli)', 'sarı', 'Motor beyni bir arıza kaydetti. Yanıp sönüyorsa ciddi tekleme var.',
      'Sabit yanıyorsa birkaç gün içinde kodu okut. Yanıp sönüyorsa yavaşla ve servise git.', 'check engine mil motor lambası'),
  Lamp('ABS', 'sarı', 'ABS sistemi devre dışı; normal fren çalışır.', 'Ani frende tekerlek kilitlenebilir. Kısa sürede kontrol ettir.', 'abs fren'),
  Lamp('ESP / ESC (kayan araba)', 'sarı', 'Yanıp sönüyorsa sistem çalışıyor; sabit yanıyorsa arıza veya kapalı.',
      'Sabit yanıyorsa dikkatli sür ve kontrol ettir.', 'esp esc traction çekiş'),
  Lamp('Lastik basıncı (TPMS)', 'sarı', 'Bir veya daha fazla lastiğin basıncı düşük.', 'Lastikleri kontrol et ve şişir; patlak olabilir.', 'tpms lastik basınç'),
  Lamp('Kızdırma bujisi (yay şekli)', 'sarı', 'Dizelde motor ısıtılıyor; sönünce çalıştır. Sürerken yanıyorsa arıza.',
      'Sürerken yanıyor ya da yanıp sönüyorsa servise git.', 'kızdırma dizel glow'),
  Lamp('DPF (partikül filtresi)', 'sarı', 'Dizel partikül filtresi doldu, temizlenmesi gerekiyor.',
      '20 dakika boyunca 2.500 devir civarında yolda sür. Sönmezse servise git.', 'dpf partikül dizel'),
  Lamp('AdBlue', 'sarı', 'AdBlue (üre) seviyesi az veya sistemde arıza.', 'AdBlue ekle. Arıza sürerse servise git; araç belli km sonra çalışmayabilir.', 'adblue scr üre'),
  Lamp('Yakıt seviyesi', 'sarı', 'Yakıt rezervde.', 'En kısa sürede yakıt al.', 'benzin mazot yakıt'),
  Lamp('Fren balatası', 'sarı', 'Fren balataları aşınmış.', 'Kısa sürede balataları değiştir.', 'balata'),
  Lamp('Yıkama suyu', 'sarı', 'Cam suyu deposu azaldı.', 'Cam suyu ekle.', 'cam suyu'),
  Lamp('Şanzıman', 'sarı', 'Şanzımanda arıza veya aşırı ısınma.', 'Yumuşak sür, kısa sürede kontrol ettir.', 'vites şanzıman'),
  Lamp('LPG arıza', 'sarı', 'LPG sisteminde arıza; araç benzine geçmiş olabilir.', 'LPG ayarı ve filtreleri kontrol ettir.', 'lpg otogaz'),
  Lamp('Servis / bakım (anahtar)', 'sarı', 'Periyodik bakım zamanı geldi.', 'Bakımı planla; bakımdan sonra gösterge sıfırlanır.', 'bakım servis anahtar'),
  Lamp('Hibrit / elektrikli sistem', 'sarı', 'Yüksek gerilim sisteminde uyarı.', 'Kısa sürede yetkili servise git.', 'hibrit elektrik ev'),
  // Yeşil / mavi: bilgi
  Lamp('Kısa far / park lambası', 'yeşil', 'Farlar açık.', 'Bilgi amaçlıdır.', 'far'),
  Lamp('Sinyal', 'yeşil', 'Sinyal veriliyor. Hızlı yanıp sönüyorsa bir ampul yanmış.', 'Hızlı yanıyorsa ampulleri kontrol et.', 'sinyal dörtlü'),
  Lamp('Hız sabitleyici', 'yeşil', 'Hız sabitleyici devrede.', 'Bilgi amaçlıdır.', 'cruise'),
  Lamp('Uzun far', 'mavi', 'Uzun farlar açık.', 'Karşıdan araç gelirken kapat.', 'uzun far'),
  Lamp('Düşük sıcaklık (mavi termometre)', 'mavi', 'Motor henüz soğuk.', 'Motor ısınana kadar yüksek devirden kaçın.', 'soğuk'),
];

class LampsScreen extends StatefulWidget {
  const LampsScreen({super.key});

  @override
  State<LampsScreen> createState() => _LampsScreenState();
}

class _LampsScreenState extends State<LampsScreen> {
  String _q = '';

  static Color colorOf(String c) => switch (c) {
        'kırmızı' => AppColors.danger,
        'sarı' => AppColors.amber,
        'yeşil' => AppColors.ok,
        _ => AppColors.info,
      };

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = q.isEmpty
        ? lamps
        : lamps.where((l) => '${l.name} ${l.tags} ${l.color}'.toLowerCase().contains(q)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Lamba sözlüğü')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
          const Text('Kırmızı: hemen dur · Sarı: kısa sürede kontrol · Yeşil/mavi: bilgi. İnternetsiz çalışır.',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(hintText: 'Lamba ara (örn. yağ, abs, dpf)', prefixIcon: Icon(Icons.search)),
          ),
          const SizedBox(height: 12),
          for (final l in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Panel(
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 12,
                    height: 12,
                    margin: const EdgeInsets.only(top: 4),
                    decoration: BoxDecoration(color: colorOf(l.color), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(l.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                      const SizedBox(height: 3),
                      Text(l.meaning, style: const TextStyle(fontSize: 13, height: 1.4)),
                      const SizedBox(height: 3),
                      Text(l.advice, style: TextStyle(fontSize: 13, height: 1.4, color: colorOf(l.color) == AppColors.amber ? AppColors.warn : colorOf(l.color))),
                    ]),
                  ),
                ]),
              ),
            ),
          const DisclaimerText('Lamba şekli ve rengi markaya göre değişebilir; aracının kullanım kılavuzu esastır.'),
        ]),
      ),
    );
  }
}
