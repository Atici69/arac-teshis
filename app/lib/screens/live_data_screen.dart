import 'dart:async';

import 'package:flutter/material.dart';

import '../obd/models.dart';
import '../obd/obd_service.dart';
import '../theme.dart';
import '../widgets/app_download.dart';
import '../widgets/common.dart';
import 'connect_sheet.dart';

class LiveDataScreen extends StatefulWidget {
  const LiveDataScreen({super.key});

  @override
  State<LiveDataScreen> createState() => _LiveDataScreenState();
}

class _LiveDataScreenState extends State<LiveDataScreen> {
  final obd = ObdService.instance;
  Timer? _timer;
  bool _busy = false;
  LiveSnapshot _data = const LiveSnapshot();

  bool get _running => _timer != null;

  Future<void> _start() async {
    if (!obd.isReady && !await showConnectSheet(context)) return;
    _tick();
    setState(() => _timer = Timer.periodic(const Duration(milliseconds: 1500), (_) => _tick()));
  }

  void _stop() {
    _timer?.cancel();
    setState(() => _timer = null);
  }

  Future<void> _tick() async {
    if (_busy || !obd.isReady) return;
    _busy = true;
    try {
      final d = await obd.readLive();
      if (mounted) setState(() => _data = d);
    } catch (_) {
      // tek okuma başarısız olabilir, bir sonraki turda tekrar denenir
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _f(double? v, {int digits = 0, String unit = ''}) =>
      v == null ? '–' : '${v.toStringAsFixed(digits).replaceAll('.', ',')}$unit';

  @override
  Widget build(BuildContext context) {
    if (!ObdService.isSupportedPlatform) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Canlı veri için telefon uygulaması ve adaptör gerekir. Adaptör bağlantısı tarayıcıda çalışmaz.',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
            SizedBox(height: 16),
            AppDownloadButtons(),
          ]),
        ),
      );
    }
    final coolant = _data.coolantC;
    final battery = _data.batteryV;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        Row(children: [
          const Text('Canlı veri', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
          const Spacer(),
          if (_running)
            const Row(children: [
              CircleAvatar(radius: 4, backgroundColor: AppColors.danger),
              SizedBox(width: 6),
              Text('CANLI', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.danger)),
            ]),
        ]),
        const SizedBox(height: 16),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(children: [
            Text(_f(_data.rpm), style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w600)),
            const Text('devir / dk', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: ((_data.rpm ?? 0) / 6000).clamp(0, 1),
                  minHeight: 12,
                  backgroundColor: AppColors.border,
                  color: (_data.rpm ?? 0) > 4500 ? AppColors.warn : AppColors.ok,
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.55,
          children: [
            StatTile(label: 'Hız', value: _f(_data.speedKmh, unit: ' km/s'), progress: (_data.speedKmh ?? 0) / 200),
            StatTile(
              label: 'Motor sıcaklığı',
              value: _f(coolant, unit: ' °C'),
              progress: (coolant ?? 0) / 130,
              valueColor: coolant != null && coolant > 105 ? AppColors.danger : AppColors.ok,
            ),
            StatTile(label: 'Motor yükü', value: _f(_data.engineLoadPct, unit: ' %'), progress: (_data.engineLoadPct ?? 0) / 100),
            StatTile(label: 'Gaz pedalı', value: _f(_data.throttlePct, unit: ' %'), progress: (_data.throttlePct ?? 0) / 100),
            StatTile(
              label: 'Akü',
              value: _f(battery, digits: 1, unit: ' V'),
              progress: ((battery ?? 0) - 10) / 5,
              valueColor: battery != null && battery < 12.0 ? AppColors.danger : AppColors.ok,
            ),
          ],
        ),
        const SizedBox(height: 16),
        _running
            ? OutlinedButton(onPressed: _stop, child: const Text('Durdur'))
            : FilledButton(onPressed: _start, child: const Text('Canlı veriyi başlat')),
        const SizedBox(height: 10),
        const DisclaimerText('Değerler aracın desteklediği ölçüde gösterilir; "–" o verinin okunamadığı anlamına gelir.'),
      ],
    );
  }
}
