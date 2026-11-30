import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/garage.dart' show trNum;
import '../services/telemetry.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'services_hub.dart' show showQuoteSheet;

/// Mağazadaki bir adaptör. Fiyatlar örnektir (Kasım 2026 Türkiye piyasası); satış başlayınca güncellenir.
class Adapter {
  final String name;
  final String connection; // Bluetooth LE | Wi-Fi | Bluetooth | USB kablo
  final String phones; // hangi telefonlarla çalışır
  final int priceTry;
  final String? badge;
  final IconData icon;
  final List<String> features;
  const Adapter(this.name, this.connection, this.phones, this.priceTry, this.icon, this.features, [this.badge]);
}

const adapters = <Adapter>[
  Adapter('Vgate iCar Pro BLE 4.0', 'Bluetooth LE', 'iPhone ve Android', 1990, Icons.bluetooth, [
    'Göstergem ile en sorunsuz çalışan model',
    'iPhone ve Android, otomatik eşleşme',
    'Araç kapalıyken uyku modu, aküyü bitirmez',
    'Arıza kodu, canlı veri, akü ve muayene kontrolü',
  ], 'Önerilen'),
  Adapter('ELM327 v1.5 Wi-Fi', 'Wi-Fi', 'iPhone ve Android', 1490, Icons.wifi, [
    'iPhone ile de çalışır',
    'Telefon adaptörün Wi-Fi ağına bağlanır',
    'Bağlıyken internet olmayabilir',
  ]),
  Adapter('ELM327 v1.5 Mini Bluetooth', 'Bluetooth', 'Sadece Android', 1390, Icons.bluetooth_audio, [
    'En ekonomik seçenek',
    'Android telefonlarda çalışır, iPhone desteklemez',
    'Arıza kodu ve temel canlı veri',
  ], 'Ekonomik'),
  Adapter('ELM327 USB kablo', 'USB kablo', 'Android (OTG) ve Windows', 2990, Icons.usb, [
    'Kablolu, kesintisiz bağlantı',
    'Android telefonda OTG çevirici ile',
    'Servis ve ustalar için uygun',
  ]),
  Adapter('vLinker MC+ Bluetooth', 'Bluetooth + BLE', 'iPhone, Android, Windows', 5990, Icons.settings_input_component_outlined, [
    'Profesyonel seviye, hızlı ve kararlı',
    'Ford ve GM\'nin özel ağlarını da okur',
    'Usta ve filo kullanımı için',
  ], 'Profesyonel'),
];

/// Adaptör mağazası: örnek ürünler, uyumluluk sorgusu ve sipariş.
class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

enum _Fuel { benzin, dizel }

class _ShopScreenState extends State<ShopScreen> {
  final _year = TextEditingController();

  @override
  void initState() {
    super.initState();
    Telemetry.instance.track('shop_open');
  }

  _Fuel _fuel = _Fuel.benzin;
  String? _result;
  bool? _ok;

  /// Avrupa'da OBD (EOBD) zorunluluğu: benzinli 2001+, dizel 2004+.
  void _check() {
    final y = int.tryParse(_year.text.trim());
    if (y == null || y < 1980 || y > DateTime.now().year + 1) {
      setState(() {
        _ok = null;
        _result = 'Geçerli bir model yılı girin.';
      });
      return;
    }
    final min = _fuel == _Fuel.benzin ? 2001 : 2004;
    setState(() {
      _ok = y >= min;
      _result = _ok!
          ? 'Aracınız büyük ihtimalle uyumlu (OBD-II / EOBD).'
          : '$min öncesi ${_fuel.name} araçlarda OBD soketi olmayabilir. Direksiyon altını kontrol edin.';
    });
  }

  Future<void> _open(Uri uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) {
      showSnack(context, 'Açılamadı.');
    }
  }

  /// Sipariş: WhatsApp numarası varsa WhatsApp'tan, mağaza linki varsa oradan; yoksa sipariş talebi bırakılır.
  Future<void> _order(Adapter a) async {
    Telemetry.instance.track('shop_open');
    if (AppConfig.whatsappOrderNumber.isNotEmpty) {
      return _open(Uri.parse(
        'https://wa.me/${AppConfig.whatsappOrderNumber}?text=${Uri.encodeComponent('Merhaba, ${a.name} sipariş etmek istiyorum.')}',
      ));
    }
    if (!AppConfig.shopUrl.contains('ornek-magaza')) return _open(Uri.parse(AppConfig.shopUrl));
    await showQuoteSheet(
      context,
      kind: 'order',
      subject: 'Sipariş: ${a.name} (${tl(a.priceTry)})',
      detail: 'Adaptör siparişi',
    );
  }

  static String tl(int n) => '₺${trNum(n)}';

  void _details(Adapter a) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(a.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
              const SizedBox(height: 4),
              Text('${a.connection} · ${a.phones}', style: const TextStyle(fontSize: 13, color: AppColors.muted)),
              const SizedBox(height: 14),
              for (final f in a.features)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    const Icon(Icons.check_rounded, size: 18, color: AppColors.ok),
                    const SizedBox(width: 10),
                    Expanded(child: Text(f, style: const TextStyle(fontSize: 14))),
                  ]),
                ),
              const SizedBox(height: 8),
              Row(children: [
                Text(tl(a.priceTry), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w300)),
                const SizedBox(width: 8),
                const Text('KDV dahil · örnek fiyat', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ]),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  _order(a);
                },
                child: const Text('Sipariş ver'),
              ),
            ]),
          ),
        ),
      );

  @override
  void dispose() {
    _year.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mağaza')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            const Text('Telefonunu aracına bağlayan adaptörler. Hangisini seçeceğini bilmiyorsan "Önerilen"i al.',
                style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.muted)),
            const SizedBox(height: 14),
            for (final a in adapters)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  onTap: () => _details(a),
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: a.badge == 'Önerilen' ? AppColors.navy : const Color(0xFFEEF2F8),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(a.icon, size: 30, color: a.badge == 'Önerilen' ? AppColors.amber : AppColors.navy),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (a.badge != null)
                          Container(
                            margin: const EdgeInsets.only(bottom: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: a.badge == 'Önerilen' ? AppColors.accentBg : AppColors.bg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(a.badge!,
                                style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: a.badge == 'Önerilen' ? AppColors.warn : AppColors.muted)),
                          ),
                        Text(a.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                        const SizedBox(height: 2),
                        Text('${a.connection} · ${a.phones}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                        const SizedBox(height: 6),
                        Text(tl(a.priceTry), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
                      ]),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                  ]),
                ),
              ),
            const Text('Fiyatlar örnektir ve KDV dahildir; satış başladığında güncellenir.',
                style: TextStyle(fontSize: 11, color: AppColors.muted)),
            const SizedBox(height: 12),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Aracın uyumlu mu?', style: TextStyle(fontWeight: FontWeight.w500)),
                const SizedBox(height: 10),
                SegmentedButton<_Fuel>(
                  segments: const [
                    ButtonSegment(value: _Fuel.benzin, label: Text('Benzinli / LPG')),
                    ButtonSegment(value: _Fuel.dizel, label: Text('Dizel')),
                  ],
                  selected: {_fuel},
                  onSelectionChanged: (s) => setState(() => _fuel = s.first),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _year,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      decoration: const InputDecoration(hintText: 'Model yılı', counterText: ''),
                      onSubmitted: (_) => _check(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(96, 54)),
                    onPressed: _check,
                    child: const Text('Sorgula'),
                  ),
                ]),
                if (_result != null) ...[
                  const SizedBox(height: 10),
                  Text(_result!,
                      style: TextStyle(
                          color: _ok == true ? AppColors.ok : _ok == false ? AppColors.warn : AppColors.muted)),
                ],
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
