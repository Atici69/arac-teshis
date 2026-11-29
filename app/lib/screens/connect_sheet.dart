import 'package:flutter/material.dart';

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

class _ConnectSheetState extends State<_ConnectSheet> {
  final obd = ObdService.instance;

  /// Adı OBD adaptörüne benzemeyen cihazlar (yazıcı, kulaklık…) varsayılan olarak gizlidir.
  bool _showOthers = false;

  @override
  void initState() {
    super.initState();
    obd.startDiscovery();
  }

  @override
  void dispose() {
    if (obd.state == ObdState.scanning) obd.stopDiscovery();
    super.dispose();
  }

  Future<void> _connect(FoundAdapter a) async {
    final ok = await obd.connect(a);
    if (!mounted) return;
    if (ok) {
      Telemetry.instance.track('adapter_connect');
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: ListenableBuilder(
          listenable: obd,
          builder: (context, _) {
            final busy = obd.state == ObdState.connecting || obd.state == ObdState.initializing;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Adaptöre bağlan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                const Text(
                  'Adaptörü direksiyon altındaki OBD soketine takın ve kontağı açın. '
                  'iPhone\'da adaptörü telefonun Bluetooth ayarlarından eşleştirmeyin, buradan bağlanın.',
                  style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.muted),
                ),
                const SizedBox(height: 16),
                if (obd.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Panel(
                      color: AppColors.dangerBg,
                      borderColor: AppColors.dangerBg,
                      child: Text(obd.errorMessage!, style: const TextStyle(color: AppColors.danger)),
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
                else ...[
                  Builder(builder: (context) {
                    final obdList = obd.found.where((f) => f.looksLikeObd).toList();
                    final others = obd.found.where((f) => !f.looksLikeObd).toList();
                    final shown = [...obdList, if (_showOthers) ...others];
                    final scanning = obd.state == ObdState.scanning;
                    return ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 360),
                      child: ListView(
                        shrinkWrap: true,
                        children: [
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
                                Expanded(child: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w500))),
                                if (a.looksLikeObd) const SeverityBadgeLike('OBD'),
                              ]),
                            ),
                            const SizedBox(height: 8),
                          ],
                          if (others.isNotEmpty)
                            TextButton(
                              onPressed: () => setState(() => _showOthers = !_showOthers),
                              child: Text(
                                _showOthers
                                    ? 'Diğer cihazları gizle'
                                    : 'Diğer Bluetooth cihazları (${others.length}) · adaptörün adı farklıysa',
                                style: const TextStyle(color: AppColors.muted, fontSize: 13),
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: obd.state == ObdState.scanning ? null : obd.startDiscovery,
                    child: Text(obd.state == ObdState.scanning ? 'Aranıyor…' : 'Tekrar ara'),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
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
