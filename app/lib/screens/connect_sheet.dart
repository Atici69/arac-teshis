import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:usb_serial/usb_serial.dart' show UsbDevice;

import '../obd/obd_links.dart';
import '../obd/obd_service.dart';
import '../services/telemetry.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'no_adapter_screen.dart';
import 'shop_screen.dart';

/// Yakındaki adaptörleri listeleyip bağlanmayı sağlayan alt sayfa.
/// Bağlantı kurulursa true döner.
Future<bool> showConnectSheet(BuildContext context) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surfaceAlt,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => const _ConnectSheet(),
  );
  return ok ?? false;
}

class _ConnectSheet extends StatefulWidget {
  const _ConnectSheet();

  @override
  State<_ConnectSheet> createState() => _ConnectSheetState();
}

enum _Via { bluetooth, wifi, usb }

class _ConnectSheetState extends State<_ConnectSheet> {
  final obd = ObdService.instance;
  _Via _via = _Via.bluetooth;

  /// Adı OBD adaptörüne benzemeyen cihazlar (yazıcı, kulaklık…) varsayılan olarak gizlidir.
  bool _showOthers = false;

  // Wi-Fi
  final _host = TextEditingController(text: defaultWifiHost);
  final _port = TextEditingController(text: '$defaultWifiPort');
  bool _wifiAdvanced = false;

  // USB
  List<UsbDevice>? _usbDevices;
  bool _usbSearching = false;

  @override
  void initState() {
    super.initState();
    obd.startDiscovery();
  }

  @override
  void dispose() {
    if (obd.state == ObdState.scanning) obd.stopDiscovery();
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  void _select(_Via v) {
    if (v == _via) return;
    setState(() => _via = v);
    obd.clearError();
    if (v == _Via.bluetooth) {
      obd.startDiscovery();
    } else if (obd.state == ObdState.scanning) {
      obd.stopDiscovery();
    }
    if (v == _Via.usb && _usbDevices == null) _searchUsb();
  }

  Future<void> _done(bool ok) async {
    if (!mounted || !ok) return;
    Telemetry.instance.track('adapter_connect');
    Navigator.pop(context, true);
  }

  Future<void> _connect(FoundAdapter a) async => _done(await obd.connect(a));

  Future<void> _connectWifi() async {
    final host = _host.text.trim().isEmpty ? defaultWifiHost : _host.text.trim();
    final port = int.tryParse(_port.text.trim()) ?? defaultWifiPort;
    await _done(await obd.connectWifi(host: host, port: port));
  }

  Future<void> _searchUsb() async {
    setState(() => _usbSearching = true);
    List<UsbDevice> list = const [];
    try {
      list = await listUsbDevices();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _usbDevices = list;
      _usbSearching = false;
    });
  }

  Future<void> _connectUsb(UsbDevice d) async => _done(await obd.connectUsb(d));

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: ListenableBuilder(
          listenable: obd,
          builder: (context, _) {
            final busy = obd.state == ObdState.connecting || obd.state == ObdState.initializing;
            final Widget content = switch (_via) {
              _Via.bluetooth => _bluetooth(context),
              _Via.wifi => _wifi(),
              _Via.usb => _usb(),
            };
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Adaptöre bağlan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  const Text(
                    'Adaptörü direksiyon altındaki OBD soketine tak ve kontağı aç. Adaptörünün türünü seç:',
                    style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.muted),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<_Via>(
                      showSelectedIcon: false,
                      segments: [
                        const ButtonSegment(value: _Via.bluetooth, icon: Icon(Icons.bluetooth, size: 18), label: Text('Bluetooth')),
                        const ButtonSegment(value: _Via.wifi, icon: Icon(Icons.wifi, size: 18), label: Text('Wi-Fi')),
                        if (usbSupported)
                          const ButtonSegment(value: _Via.usb, icon: Icon(Icons.usb, size: 18), label: Text('Kablo')),
                      ],
                      selected: {_via},
                      onSelectionChanged: busy ? null : (s) => _select(s.first),
                      style: ButtonStyle(
                        shape: const WidgetStatePropertyAll(StadiumBorder()),
                        backgroundColor: WidgetStateProperty.resolveWith(
                            (s) => s.contains(WidgetState.selected) ? AppColors.navy : AppColors.surface),
                        foregroundColor: WidgetStateProperty.resolveWith(
                            (s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.navy),
                        side: const WidgetStatePropertyAll(BorderSide(color: AppColors.border)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (obd.errorMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Panel(
                        color: AppColors.dangerBg,
                        borderColor: AppColors.dangerBg,
                        child: Text(obd.errorMessage!, style: const TextStyle(color: AppColors.danger, height: 1.45)),
                      ),
                    ),
                  if (busy)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Row(children: [
                        const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
                        const SizedBox(width: 14),
                        Text(obd.state == ObdState.connecting ? 'Bağlanıyor…' : 'Araçla konuşuluyor…'),
                      ]),
                    )
                  else
                    content,
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _bluetooth(BuildContext context) {
    final obdList = obd.found.where((f) => f.looksLikeObd).toList();
    final others = obd.found.where((f) => !f.looksLikeObd).toList();
    final shown = [...obdList, if (_showOthers) ...others];
    final scanning = obd.state == ObdState.scanning;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (defaultTargetPlatform == TargetPlatform.iOS)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text('iPhone\'da adaptörü telefonun Bluetooth ayarlarından eşleştirme, buradan bağlan.',
              style: TextStyle(fontSize: 13, color: AppColors.muted)),
        ),
      // Kalabalık Bluetooth listesinde adaptörü tanımaya yardım
      Material(
        color: AppColors.accentBg,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => showAdapterHelp(context),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.help_outline_rounded, size: 18, color: AppColors.navy),
              SizedBox(width: 8),
              Text('Adaptörümü nasıl tanırım?',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.navy)),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 12),
      if (obdList.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: scanning
              ? const Row(children: [
                  SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 12),
                  Text('OBD adaptörü aranıyor…', style: TextStyle(color: AppColors.muted)),
                ])
              : const _NoAdapterHelp(),
        ),
      for (final a in shown) ...[
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          onTap: () => _connect(a),
          child: Row(children: [
            Icon(Icons.bluetooth, color: a.looksLikeObd ? AppColors.ok : AppColors.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                if (a.isNear) const Text('Çok yakında', style: TextStyle(fontSize: 11, color: AppColors.muted)),
              ]),
            ),
            if (a.looksLikeObd) const SeverityBadgeLike('OBD'),
          ]),
        ),
        const SizedBox(height: 8),
      ],
      if (others.isNotEmpty)
        TextButton(
          onPressed: () => setState(() => _showOthers = !_showOthers),
          child: Text(
            _showOthers ? 'Diğer cihazları gizle' : 'Diğer Bluetooth cihazları (${others.length}) · adaptörün adı farklıysa',
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: scanning ? null : obd.startDiscovery,
        child: Text(scanning ? 'Aranıyor…' : 'Tekrar ara'),
      ),
    ]);
  }

  Widget _wifi() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _NumberedStep(1, 'Adaptörü aracın OBD soketine tak ve kontağı aç.'),
      const _NumberedStep(2,
          'Telefonun Ayarlar › Wi-Fi bölümünden adaptörün ağına bağlan. Ağın adı genelde "WiFi_OBDII", "V-LINK", "OBDII" gibidir.'),
      const _NumberedStep(3, 'Bu ekrana dön ve "Bağlan"a bas.'),
      const SizedBox(height: 4),
      const Text(
        'Adaptörün ağına bağlıyken internet olmayabilir. Android "internet yok" uyarısı verirse "Bağlı kal" seç; '
        'bağlanamazsan mobil veriyi geçici olarak kapat.',
        style: TextStyle(fontSize: 12, height: 1.45, color: AppColors.muted),
      ),
      TextButton(
        onPressed: () => setState(() => _wifiAdvanced = !_wifiAdvanced),
        child: Text(_wifiAdvanced ? 'Gelişmiş ayarları gizle' : 'Gelişmiş: adres ve port',
            style: const TextStyle(color: AppColors.muted, fontSize: 13)),
      ),
      if (_wifiAdvanced) ...[
        Row(children: [
          Expanded(
            flex: 3,
            child: TextField(
              controller: _host,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Adres'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: TextField(
              controller: _port,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Port'),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        const Text('Çoğu adaptör: 192.168.0.10 ve 35000. Bazıları: 192.168.1.10 veya 192.168.4.1.',
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 10),
      ],
      const SizedBox(height: 6),
      FilledButton.icon(icon: const Icon(Icons.wifi), label: const Text('Bağlan'), onPressed: _connectWifi),
    ]);
  }

  Widget _usb() {
    final list = _usbDevices ?? const <UsbDevice>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _NumberedStep(1, 'USB OBD kablosunu (ELM327 USB) aracın OBD soketine tak ve kontağı aç.'),
      const _NumberedStep(2,
          'Kablonun USB ucunu telefona tak. Telefonunda USB-C girişi varsa bir OTG çevirici (USB-A → USB-C) gerekir.'),
      const _NumberedStep(3, 'Aşağıda kablo görününce üstüne bas ve Android\'in USB iznini onayla.'),
      const SizedBox(height: 6),
      if (_usbSearching)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 12),
            Text('Kablo aranıyor…', style: TextStyle(color: AppColors.muted)),
          ]),
        )
      else if (list.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Text('Takılı USB kablo bulunamadı. Kablonun ve OTG çeviricinin tam oturduğundan emin olup tekrar ara.',
              style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.muted)),
        )
      else
        for (final d in list) ...[
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            onTap: () => _connectUsb(d),
            child: Row(children: [
              const Icon(Icons.usb, color: AppColors.ok),
              const SizedBox(width: 12),
              Expanded(child: Text(usbDeviceName(d), style: const TextStyle(fontWeight: FontWeight.w500))),
              const SeverityBadgeLike('USB'),
            ]),
          ),
          const SizedBox(height: 8),
        ],
      const SizedBox(height: 8),
      OutlinedButton(onPressed: _usbSearching ? null : _searchUsb, child: const Text('Kabloyu ara')),
      const SizedBox(height: 10),
      const Text('Not: iPhone kablolu OBD adaptörlerini desteklemez; iPhone\'da Bluetooth veya Wi-Fi adaptör kullan.',
          style: TextStyle(fontSize: 12, color: AppColors.muted)),
    ]);
  }
}

class _NumberedStep extends StatelessWidget {
  final int n;
  final String text;
  const _NumberedStep(this.n, this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle),
            child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14, height: 1.45))),
        ]),
      );
}

class SeverityBadgeLike extends StatelessWidget {
  final String text;
  const SeverityBadgeLike(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: AppColors.okBg, borderRadius: BorderRadius.circular(999)),
        child: Text(text,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.ok)),
      );
}

/// OBD adaptörü bulunamadığında gösterilen yardım ve alternatifler.
class _NoAdapterHelp extends StatelessWidget {
  const _NoAdapterHelp();

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('OBD adaptörü bulunamadı', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        const Text(
          '• Adaptör aracın OBD soketine takılı mı?\n'
          '• Kontak açık mı? (Motoru çalıştırmak gerekmez)\n'
          '• Adaptör başka bir telefona ya da uygulamaya bağlı olmasın.',
          style: TextStyle(fontSize: 13, height: 1.6, color: AppColors.muted),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () {
                final nav = Navigator.of(context); // alt sayfa kapanmadan önce al
                nav.pop(false);
                nav.push(MaterialPageRoute(builder: (_) => const NoAdapterScreen()));
              },
              child: const Text('Adaptörsüz teşhis'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(
              onPressed: () {
                final nav = Navigator.of(context); // alt sayfa kapanmadan önce al
                nav.pop(false);
                nav.push(MaterialPageRoute(builder: (_) => const ShopScreen()));
              },
              child: const Text('Adaptör al'),
            ),
          ),
        ]),
      ]);
}

/// "Adaptörümü nasıl tanırım?" yardımı: örnek adlar, adaptör olmayanlar ve çıkar-tak testi.
Future<void> showAdapterHelp(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        maxChildSize: 0.95,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Adaptörümü nasıl tanırım?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
            const SizedBox(height: 6),
            const Text(
              'Etrafındaki tüm Bluetooth cihazları listelenir. Senin adaptörün genelde aşağıdaki gibi bir ad taşır.',
              style: TextStyle(fontSize: 13, height: 1.5, color: AppColors.muted),
            ),
            const SizedBox(height: 18),
            const _HelpTitle(icon: Icons.check_circle_outline_rounded, color: AppColors.ok, text: 'Adaptör böyle görünür'),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final n in const [
                'OBDII', 'OBD2', 'ELM327', 'V-LINK', 'IOS-Vlink', 'vLinker', 'Vgate iCar', 'Veepeak', 'KONNWEI', 'Carista',
              ])
                _NameChip(n, ok: true),
            ]),
            const SizedBox(height: 22),
            const _HelpTitle(icon: Icons.block_rounded, color: AppColors.danger, text: 'Bunlar adaptör değil'),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final n in const ['Yazıcı (örn. L3250 Series)', 'Kulaklık / AirPods', 'Akıllı saat', 'Televizyon', 'Hoparlör'])
                _NameChip(n, ok: false),
            ]),
            const SizedBox(height: 10),
            const Text(
              'Aracın kendi Bluetooth\'u (müzik/telefon sistemi, örn. "MY CAR", "Ford SYNC") da adaptör değildir.',
              style: TextStyle(fontSize: 13, height: 1.5, color: AppColors.muted),
            ),
            const SizedBox(height: 22),
            const _HelpTitle(icon: Icons.lightbulb_outline_rounded, color: AppColors.warn, text: 'Emin değilsen bu testi yap'),
            const SizedBox(height: 10),
            const _Step(n: 1, text: 'Adaptörü aracın OBD soketinden çıkar ve "Tekrar ara"ya bas.'),
            const _Step(n: 2, text: 'Adaptörü geri tak, kontağı aç ve yine "Tekrar ara"ya bas.'),
            const _Step(
                n: 3,
                text: 'Listeye yeni gelen cihaz senin adaptörün. Adı tanıdık değilse '
                    '"Diğer Bluetooth cihazları" altında görünür.'),
            const SizedBox(height: 14),
            Panel(
              color: AppColors.bg,
              child: const Text(
                'İpucu: Adaptörün adı genelde üzerindeki etikette veya kutusunda yazar. '
                'Araç içindeysen adaptörün yanında "Çok yakında" yazar.',
                style: TextStyle(fontSize: 13, height: 1.5),
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Anladım')),
          ],
        ),
      ),
    );

class _HelpTitle extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  const _HelpTitle({required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 8),
        Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
      ]);
}

class _NameChip extends StatelessWidget {
  final String text;
  final bool ok;
  const _NameChip(this.text, {required this.ok});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: ok ? AppColors.okBg : AppColors.dangerBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ok ? Icons.bluetooth : Icons.close_rounded, size: 14, color: ok ? AppColors.ok : AppColors.danger),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(fontSize: 13, color: ok ? AppColors.ok : AppColors.danger)),
        ]),
      );
}

class _Step extends StatelessWidget {
  final int n;
  final String text;
  const _Step({required this.n, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle),
            child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14, height: 1.45))),
        ]),
      );
}
