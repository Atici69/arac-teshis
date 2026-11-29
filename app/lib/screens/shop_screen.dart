import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/telemetry.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Adaptör satış sayfası. Ürün adı ve fiyat backend/mağaza hazır olunca doldurulacak.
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

  @override
  void dispose() {
    _year.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Teşhis adaptörü')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Container(
              height: 180,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: const Center(child: Icon(Icons.settings_input_component, size: 72, color: AppColors.accent)),
            ),
            const SizedBox(height: 16),
            // TODO: Ürün adı ve fiyat — mağaza hazır olunca backend'den çekilecek.
            const Text('OBD-II Bluetooth LE Adaptör', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            for (final t in const [
              'iPhone ve Android ile çalışır (Bluetooth LE)',
              '2001+ benzinli, 2004+ dizel araçlar',
              'Uygulamayla otomatik eşleşir, kurulum 1 dakika',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  const Icon(Icons.check, size: 18, color: AppColors.accent),
                  const SizedBox(width: 10),
                  Expanded(child: Text(t)),
                ]),
              ),
            const SizedBox(height: 12),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Aracın uyumlu mu?', style: TextStyle(fontWeight: FontWeight.w600)),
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
                          color: _ok == true ? AppColors.accent : _ok == false ? AppColors.warn : AppColors.muted)),
                ],
              ]),
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: () => _open(Uri.parse(AppConfig.shopUrl)), child: const Text('Satın al')),
            if (AppConfig.whatsappOrderNumber.isNotEmpty) ...[
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => _open(Uri.parse(
                  'https://wa.me/${AppConfig.whatsappOrderNumber}?text=${Uri.encodeComponent('Merhaba, OBD adaptör sipariş etmek istiyorum.')}',
                )),
                child: const Text('WhatsApp ile sipariş ver'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
