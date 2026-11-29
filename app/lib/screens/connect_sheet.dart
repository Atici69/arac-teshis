import 'package:flutter/material.dart';

import '../obd/obd_service.dart';
import '../services/telemetry.dart';
import '../theme.dart';
import '../widgets/common.dart';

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
                const Text('Adaptöre bağlan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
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
                      child: Text(obd.errorMessage!, style: const TextStyle(color: Color(0xFFFECACA))),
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
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: obd.found.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Text(
                              obd.state == ObdState.scanning ? 'Adaptör aranıyor…' : 'Adaptör bulunamadı.',
                              style: const TextStyle(color: AppColors.muted),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: obd.found.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final a = obd.found[i];
                              return Panel(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                onTap: () => _connect(a),
                                child: Row(children: [
                                  Icon(Icons.bluetooth,
                                      color: a.looksLikeObd ? AppColors.accent : AppColors.muted),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  ),
                                  if (a.looksLikeObd) const SeverityBadgeLike('OBD'),
                                ]),
                              );
                            },
                          ),
                  ),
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
        decoration: BoxDecoration(color: AppColors.accentBg, borderRadius: BorderRadius.circular(999)),
        child: Text(text,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.accent)),
      );
}
