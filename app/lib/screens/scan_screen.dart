import 'package:flutter/material.dart';

import '../obd/dtc_database.dart';
import '../obd/models.dart';
import '../obd/obd_service.dart';
import '../services/telemetry.dart';
import '../services/garage.dart';
import '../theme.dart';
import '../widgets/app_download.dart';
import '../widgets/common.dart';
import 'connect_sheet.dart';
import 'fault_detail_screen.dart';
import 'no_adapter_screen.dart';
import 'services_screen.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final obd = ObdService.instance;
  bool _scanning = false;

  Future<void> _scan() async {
    if (!obd.isReady && !await showConnectSheet(context)) return;
    setState(() => _scanning = true);
    try {
      final r = await obd.readFaults();
      final codes = r.allCodes.take(10).toList();
      await _record(r);
      if (codes.isEmpty) {
        Telemetry.instance.track('scan');
      } else {
        for (final c in codes) {
          Telemetry.instance.track('scan', code: c);
        }
      }
    } catch (e) {
      if (mounted) showSnack(context, 'Tarama başarısız: $e');
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  /// Taramayı aracın karnesine yazar; destekleniyorsa kilometre ve akü voltajını da okur.
  Future<void> _record(ScanResultData r) async {
    final garage = Garage.instance;
    final v = await garage.ensureActive();
    try {
      final km = await obd.readOdometer();
      if (km != null && km > 0) await garage.setEcuKm(v, km);
      final volts = await obd.readVoltage();
      if (volts != null) await garage.setBattery(v, volts);
    } catch (_) {/* desteklemeyen araç */}
    final infos = r.allCodes.map(lookupDtc).toList();
    final worst = infos.isEmpty
        ? null
        : infos.map((i) => i.severity).reduce((a, b) => a.index <= b.index ? a : b);
    await garage.addHistory(
      kind: 'scan',
      title: infos.isEmpty ? 'Tarama · sorun yok' : 'Tarama · ${infos.length} arıza kodu',
      detail: infos.map((i) => '${i.code} ${i.title}').join('\n'),
      codes: r.allCodes,
      severity: worst,
      vehicle: v,
    );
  }

  Future<void> _clear() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Arıza kodları silinsin mi?'),
        content: const Text(
          'Motor arıza lambası söner ve kayıtlı kodlar silinir. Arıza giderilmediyse lamba tekrar yanar. '
          'Servise gitmeden önce silmeyin; servis kodları görmek isteyebilir.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
        ],
      ),
    );
    if (yes != true) return;
    final ok = await obd.clearFaults();
    if (!mounted) return;
    showSnack(context, ok ? 'Arıza kodları silindi.' : 'Kodlar silinemedi. Motor çalışmıyorken, kontak açıkken deneyin.');
    if (ok) await obd.readFaults();
  }

  @override
  Widget build(BuildContext context) {
    if (!ObdService.isSupportedPlatform) {
      return _CenteredMessage(
        icon: Icons.phone_iphone,
        title: 'Adaptörle tarama mobil uygulamada',
        text: 'Adaptör bağlantısı tarayıcıda çalışmaz. Telefon uygulamasını indir ya da web sürümünde lamba fotoğrafı, arıza kodu veya belirti ile teşhis yap.',
        action: Column(mainAxisSize: MainAxisSize.min, children: [
          const AppDownloadButtons(),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NoAdapterScreen())),
            child: const Text('Adaptörsüz teşhis'),
          ),
        ]),
      );
    }
    return ListenableBuilder(
      listenable: obd,
      builder: (context, _) {
        final scan = obd.lastScan;
        if (scan == null || _scanning) {
          return _CenteredMessage(
            icon: Icons.search,
            title: _scanning ? 'Taranıyor…' : 'Arıza taraması',
            text: _scanning
                ? 'Motor beyninden arıza kodları okunuyor.'
                : 'Adaptörü takın, kontağı açın ve taramayı başlatın.',
            action: _scanning
                ? const CircularProgressIndicator()
                : FilledButton(onPressed: _scan, child: const Text('Taramayı başlat')),
          );
        }

        final stored = scan.storedCodes.map(lookupDtc).toList();
        final pending = scan.pendingCodes.map(lookupDtc).toList();
        final all = [...stored, ...pending];
        int count(Severity s) => all.where((i) => i.severity == s).length;

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          children: [
            const Text('Tarama sonucu', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
            const SizedBox(height: 16),
            Row(children: [
              _CountBox(count(Severity.urgent), 'Acil', Severity.urgent),
              const SizedBox(width: 8),
              _CountBox(count(Severity.watch), 'Takip et', Severity.watch),
              const SizedBox(width: 8),
              _CountBox(count(Severity.info), 'Bilgi', Severity.info),
            ]),
            const SizedBox(height: 20),
            if (all.isEmpty)
              const Panel(
                color: AppColors.okBg,
                borderColor: AppColors.okBg,
                child: Text('Motor beyninde kayıtlı arıza yok.',
                    style: TextStyle(color: AppColors.ok, fontWeight: FontWeight.w500)),
              ),
            if (stored.isNotEmpty) ...[
              const SectionLabel('Bulunan arızalar'),
              for (final i in stored) _FaultTile(i),
            ],
            if (pending.isNotEmpty) ...[
              const SizedBox(height: 8),
              const SectionLabel('Bekleyen (henüz lamba yakmamış)'),
              for (final i in pending) _FaultTile(i),
            ],
            const SizedBox(height: 8),
            const DisclaimerText(
                'Bu tarama yalnızca motor ve emisyon (OBD-II) kodlarını okur. ABS, airbag gibi sistemler araca göre okunamayabilir.'),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: _scan, child: const Text('Tekrar tara'))),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ServicesScreen(
                        category: all.isEmpty ? 'genel' : all.first.serviceCategory,
                        standalone: true,
                      ),
                    ),
                  ),
                  child: const Text('Servis bul'),
                ),
              ),
            ]),
            if (all.isNotEmpty)
              TextButton(onPressed: _clear, child: const Text('Arıza kodlarını sil')),
          ],
        );
      },
    );
  }
}

class _CountBox extends StatelessWidget {
  final int count;
  final String label;
  final Severity s;
  const _CountBox(this.count, this.label, this.s);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: severityBg(s), borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$count', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: severityColor(s))),
            Text(label, style: TextStyle(fontSize: 12, color: severityColor(s))),
          ]),
        ),
      );
}

class _FaultTile extends StatelessWidget {
  final DtcInfo info;
  const _FaultTile(this.info);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Panel(
          onTap: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => FaultDetailScreen(code: info.code))),
          child: Row(children: [
            Container(
              width: 6,
              height: 56,
              decoration: BoxDecoration(
                  color: severityColor(info.severity), borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(info.code, style: const TextStyle(fontWeight: FontWeight.w600)),
                  const Spacer(),
                  SeverityBadge(info.severity),
                ]),
                const SizedBox(height: 6),
                Text(info.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                const SizedBox(height: 4),
                Text(info.system, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
              ]),
            ),
          ]),
        ),
      );
}

class _CenteredMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final Widget action;
  const _CenteredMessage({required this.icon, required this.title, required this.text, required this.action});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 48, color: AppColors.ok),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, height: 1.45)),
            const SizedBox(height: 20),
            action,
          ]),
        ),
      );
}
