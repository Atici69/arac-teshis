import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../obd/dtc_database.dart';
import '../obd/models.dart';
import '../obd/obd_service.dart';
import '../services/garage.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'connect_sheet.dart';
import 'garage_screen.dart' show batteryLabel;
import 'services_screen.dart';

/// Hızlı kontrol türleri.
enum CheckKind { road, inspection, buyer, drive, km, ev }

extension CheckKindInfo on CheckKind {
  String get title => switch (this) {
        CheckKind.road => 'Yola hazır mı?',
        CheckKind.inspection => 'Muayeneden geçer mi?',
        CheckKind.buyer => 'Araç alırken kontrol',
        CheckKind.drive => 'Test sürüşü analizi',
        CheckKind.km => 'Kilometre kontrolü',
        CheckKind.ev => 'Batarya sağlığı',
      };

  String get intro => switch (this) {
        CheckKind.road =>
          'Uzun yol öncesi arıza kodları, motor sıcaklığı ve şarj sistemi kontrol edilir; ardından birkaç şeye senin bakman istenir. Motoru çalıştır.',
        CheckKind.inspection =>
          'TÜVTÜRK öncesi arıza lambası, kayıtlı kodlar ve emisyon hazırlık testleri kontrol edilir. Kesin sonuç muayenede belli olur. Kontağı aç.',
        CheckKind.buyer =>
          'İkinci el araçta gizli ya da yakın zamanda silinmiş arızaları, kilometre tutarlılığını ve aküyü kontrol eder. Ekspertizin yerini tutmaz.',
        CheckKind.drive =>
          'Sürüş boyunca motor sıcaklığı, devir, hız ve şarj voltajı kaydedilir; bitince özet çıkar. Telefonu sabitle, sürerken ekrana bakma.',
        CheckKind.km =>
          'Göstergedeki kilometreyi motor beyninin kaydıyla karşılaştırır (2019 sonrası birçok araç destekler) ve kodların ne zaman silindiğine bakar.',
        CheckKind.ev =>
          'Hibrit ve elektrikli araçlarda yüksek gerilim bataryasının kalan ömrünü okur (aracın standart veriyi desteklemesi gerekir).',
      };
}

enum Level { ok, warn, bad, info }

class CheckItem {
  final String title;
  final String detail;
  final Level level;
  const CheckItem(this.title, this.detail, this.level);
}

class ChecksScreen extends StatefulWidget {
  final CheckKind kind;
  const ChecksScreen({super.key, required this.kind});

  @override
  State<ChecksScreen> createState() => _ChecksScreenState();
}

class _ChecksScreenState extends State<ChecksScreen> {
  final obd = ObdService.instance;
  final _kmC = TextEditingController();
  bool _running = false;
  String _step = '';
  List<CheckItem>? _results;
  final Map<String, bool> _manual = {};

  // Test sürüşü
  Timer? _timer;
  DateTime? _driveStart;
  LiveSnapshot _live = const LiveSnapshot();
  final _samples = <LiveSnapshot>[];
  bool _sampling = false;

  static const _roadManual = [
    'Lastik basınçları ve diş derinliği',
    'Motor yağı ve antifriz seviyesi',
    'Silecek suyu ve silecekler',
    'Farlar, stop ve sinyaller',
    'Stepne, kriko, reflektör, ilk yardım çantası',
  ];

  @override
  void initState() {
    super.initState();
    final v = Garage.instance.active;
    if (v?.km != null) _kmC.text = '${v!.km}';
  }

  @override
  void dispose() {
    _timer?.cancel();
    _kmC.dispose();
    super.dispose();
  }

  Future<bool> _ensureAdapter() async {
    if (!ObdService.isSupportedPlatform) {
      showSnack(context, 'Bu kontrol adaptörle, mobil uygulamada çalışır.');
      return false;
    }
    if (obd.isReady) return true;
    return showConnectSheet(context);
  }

  void _stepTo(String s) {
    if (mounted) setState(() => _step = s);
  }

  Future<void> _start() async {
    if (!await _ensureAdapter() || !mounted) return;
    if (widget.kind == CheckKind.drive) {
      _startDrive();
      return;
    }
    setState(() {
      _running = true;
      _results = null;
    });
    try {
      final items = switch (widget.kind) {
        CheckKind.road => await _road(),
        CheckKind.inspection => await _inspection(),
        CheckKind.buyer => await _buyer(),
        CheckKind.km => await _km(),
        CheckKind.ev => await _ev(),
        CheckKind.drive => const <CheckItem>[],
      };
      await _save(items);
      if (mounted) setState(() => _results = items);
    } catch (e) {
      if (mounted) showSnack(context, 'Kontrol tamamlanamadı: $e');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  // ------------------------------------------------------------ kontroller

  Future<List<CheckItem>> _codes({bool pendingIsBad = false}) async {
    _stepTo('Arıza kodları okunuyor…');
    final r = await obd.readFaults();
    if (r.allCodes.isEmpty) return const [CheckItem('Arıza kodu yok', 'Motor beyninde kayıtlı veya bekleyen kod bulunmadı.', Level.ok)];
    return [
      for (final c in r.storedCodes)
        CheckItem('${lookupDtc(c).code} · ${lookupDtc(c).title}', lookupDtc(c).driveAdvice,
            lookupDtc(c).severity == Severity.urgent ? Level.bad : Level.warn),
      for (final c in r.pendingCodes)
        CheckItem('${lookupDtc(c).code} · bekleyen kod', '${lookupDtc(c).title}. Henüz lamba yakmamış ama sistem bir sorun görmüş.',
            pendingIsBad ? Level.bad : Level.warn),
    ];
  }

  Future<CheckItem?> _battery({required bool running}) async {
    _stepTo('Şarj voltajı ölçülüyor…');
    final v = await obd.readVoltage();
    if (v == null) return null;
    final g = Garage.instance;
    final veh = await g.ensureActive();
    if (!running) await g.setBattery(veh, v);
    final txt = '${v.toStringAsFixed(1).replaceAll('.', ',')} V';
    if (running) {
      if (v < 13.2) return CheckItem('Şarj zayıf · $txt', 'Motor çalışırken 13,5–14,8 V beklenir. Alternatör veya kayışı kontrol ettir.', Level.bad);
      if (v > 15.0) return CheckItem('Aşırı şarj · $txt', 'Voltaj regülatörü arızalı olabilir; akü zarar görebilir.', Level.bad);
      return CheckItem('Şarj sistemi iyi · $txt', 'Alternatör aküyü şarj ediyor.', Level.ok);
    }
    return CheckItem('Akü · $txt (${batteryLabel(v)})',
        v < 12.2 ? 'Akü zayıf; soğuk havada araç çalışmayabilir.' : 'Motor kapalıyken ölçüldü.', v < 12.2 ? Level.warn : Level.ok);
  }

  Future<List<CheckItem>> _road() async {
    final out = <CheckItem>[...await _codes()];
    _stepTo('Motor sıcaklığı ve devir okunuyor…');
    final live = await obd.readLive();
    final running = (live.rpm ?? 0) > 400;
    if (live.coolantC != null) {
      final c = live.coolantC!;
      out.add(c > 105
          ? CheckItem('Motor sıcaklığı yüksek · ${c.round()} °C', 'Hararet riski. Soğutma suyunu ve fanı kontrol ettir, yola çıkma.', Level.bad)
          : CheckItem('Motor sıcaklığı · ${c.round()} °C', running ? 'Normal aralıkta.' : 'Motor soğuk olabilir; çalışırken tekrar bakılabilir.', Level.ok));
    }
    final b = await _battery(running: running);
    if (b != null) out.add(b);
    if (!running) out.add(const CheckItem('Motor çalışmıyor', 'Şarj sistemini kontrol etmek için motoru çalıştırıp tekrar dene.', Level.info));
    return out;
  }

  Future<List<CheckItem>> _inspection() async {
    final out = <CheckItem>[];
    _stepTo('Emisyon hazırlık testleri okunuyor…');
    final m = await obd.readMonitors();
    if (m == null) {
      out.add(const CheckItem('Hazırlık testleri okunamadı', 'Araç bu bilgiyi vermedi. Kontağın açık olduğundan emin ol.', Level.warn));
    } else {
      out.add(m.milOn
          ? const CheckItem('Arıza lambası yanıyor', 'Motor arıza lambası yanan araç muayenede sorun yaşar. Önce arızayı gider.', Level.bad)
          : const CheckItem('Arıza lambası sönük', 'Lamba yanmıyor.', Level.ok));
      final inc = m.monitors.entries.where((e) => !e.value).map((e) => e.key).toList();
      if (m.monitors.isEmpty) {
        out.add(const CheckItem('Hazırlık testi bilgisi yok', 'Araç desteklenen test bildirmedi.', Level.info));
      } else if (inc.isEmpty) {
        out.add(CheckItem('Emisyon testleri tamam', '${m.monitors.length} testin hepsi tamamlanmış.', Level.ok));
      } else {
        out.add(CheckItem(
          '${inc.length} test tamamlanmamış',
          '${inc.join(', ')}. Akü sökülmüş ya da kodlar yakın zamanda silinmiş olabilir. 2–3 gün şehir içi ve yol karışık normal sürüşten sonra tekrar kontrol et.',
          inc.length >= 2 ? Level.bad : Level.warn,
        ));
      }
    }
    out.addAll(await _codes(pendingIsBad: false));
    final bad = out.any((i) => i.level == Level.bad);
    final warn = out.any((i) => i.level == Level.warn);
    out.insert(
      0,
      bad
          ? const CheckItem('Muayene için riskli', 'Aşağıdaki sorunlar giderilmeden emisyon/OBD kontrolünden kalma ihtimali yüksek.', Level.bad)
          : warn
              ? const CheckItem('Muayeneden geçebilir, dikkat', 'Uyarıları gözden geçir.', Level.warn)
              : const CheckItem('Muayeneye hazır görünüyor', 'Arıza lambası, kodlar ve hazırlık testleri temiz.', Level.ok),
    );
    return out;
  }

  Future<List<CheckItem>> _sinceClearItems() async {
    _stepTo('Kodların silinme geçmişine bakılıyor…');
    final s = await obd.readSinceClear();
    if (s.km == null && s.warmups == null) return const [];
    final txt = [if (s.km != null) '${trNum(s.km!)} km', if (s.warmups != null) '${s.warmups} ısınma'].join(', ');
    return [
      s.recentlyCleared
          ? CheckItem('Kodlar yakın zamanda silinmiş olabilir', 'Son silinmeden bu yana $txt. Satıcı arızayı gizlemiş olabilir; birkaç gün sonra tekrar tarat veya ekspertize götür.', Level.bad)
          : CheckItem('Yakın zamanda silinmemiş', 'Son silinmeden bu yana $txt geçmiş.', Level.ok),
    ];
  }

  Future<List<CheckItem>> _kmItems() async {
    _stepTo('Kilometre okunuyor…');
    final ecu = await obd.readOdometer();
    final shown = int.tryParse(_kmC.text.trim());
    final g = Garage.instance;
    final v = await g.ensureActive();
    if (shown != null) {
      v.km = shown;
      await g.updateVehicle(v);
    }
    if (ecu == null || ecu <= 0) {
      return const [CheckItem('Motor beyni kilometre vermiyor', 'Bu araç kilometreyi standart olarak paylaşmıyor; karşılaştırma yapılamadı.', Level.info)];
    }
    await g.setEcuKm(v, ecu);
    if (shown == null) return [CheckItem('Motor beyni: ${trNum(ecu)} km', 'Karşılaştırmak için göstergedeki kilometreyi yaz.', Level.info)];
    final diff = (shown - ecu).abs();
    return [
      diff > 1000
          ? CheckItem('Kilometre tutmuyor', 'Gösterge ${trNum(shown)} km, motor beyni ${trNum(ecu)} km. $diff km fark var; kilometre oynanmış olabilir.', Level.bad)
          : CheckItem('Kilometre tutarlı', 'Gösterge ${trNum(shown)} km, motor beyni ${trNum(ecu)} km.', Level.ok),
    ];
  }

  Future<List<CheckItem>> _buyer() async {
    final out = <CheckItem>[...await _codes(pendingIsBad: true)];
    out.addAll(await _sinceClearItems());
    _stepTo('Hazırlık testleri okunuyor…');
    final m = await obd.readMonitors();
    if (m != null && m.incomplete >= 2) {
      out.add(CheckItem('${m.incomplete} emisyon testi tamamlanmamış',
          'Akü sökülmüş veya kodlar silinmiş olabilir. Satıcıya sor.', Level.warn));
    }
    out.addAll(await _kmItems());
    final b = await _battery(running: false);
    if (b != null) out.add(b);
    return out;
  }

  Future<List<CheckItem>> _km() async => [...await _kmItems(), ...await _sinceClearItems()];

  Future<List<CheckItem>> _ev() async {
    _stepTo('Batarya bilgisi okunuyor…');
    final pct = await obd.readHybridBattery();
    if (pct == null) {
      return const [
        CheckItem('Batarya bilgisi okunamadı',
            'Aracın bu veriyi standart OBD üzerinden vermiyor. Togg ve bazı markalarda marka servisinin cihazı gerekir.', Level.info)
      ];
    }
    final p = pct.round();
    return [
      CheckItem('Batarya kalan ömrü · %$p', p >= 80 ? 'Sağlıklı.' : p >= 65 ? 'Yıpranma var, takip et.' : 'Belirgin yıpranma; servise danış.',
          p >= 80 ? Level.ok : p >= 65 ? Level.warn : Level.bad),
    ];
  }

  // ------------------------------------------------------------ test sürüşü

  void _startDrive() {
    _samples.clear();
    setState(() {
      _driveStart = DateTime.now();
      _results = null;
    });
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _sample());
  }

  Future<void> _sample() async {
    if (_sampling || !obd.isReady) return;
    _sampling = true;
    try {
      final s = await obd.readLive();
      _samples.add(s);
      if (mounted) setState(() => _live = s);
    } catch (_) {
    } finally {
      _sampling = false;
    }
  }

  Future<void> _stopDrive() async {
    _timer?.cancel();
    _timer = null;
    setState(() => _running = true);
    final out = <CheckItem>[];
    final mins = DateTime.now().difference(_driveStart!).inMinutes;
    double? maxOf(double? Function(LiveSnapshot) f) =>
        _samples.map(f).whereType<double>().fold<double?>(null, (a, b) => a == null || b > a ? b : a);
    double? minOf(double? Function(LiveSnapshot) f) =>
        _samples.map(f).whereType<double>().fold<double?>(null, (a, b) => a == null || b < a ? b : a);
    final maxC = maxOf((s) => s.coolantC);
    final maxRpm = maxOf((s) => s.rpm);
    final maxSpeed = maxOf((s) => s.speedKmh);
    final runningV = _samples.where((s) => (s.rpm ?? 0) > 500).map((s) => s.batteryV).whereType<double>().toList();
    final minV = runningV.isEmpty ? null : runningV.reduce((a, b) => a < b ? a : b);
    out.add(CheckItem('Sürüş · $mins dk', [
      if (maxSpeed != null) 'en yüksek hız ${maxSpeed.round()} km/s',
      if (maxRpm != null) 'en yüksek devir ${maxRpm.round()}',
      '${_samples.length} ölçüm',
    ].join(' · '), Level.info));
    if (maxC != null) {
      out.add(maxC > 105
          ? CheckItem('Hararet · en yüksek ${maxC.round()} °C', 'Motor fazla ısındı. Soğutma sistemini kontrol ettir.', Level.bad)
          : CheckItem('Motor sıcaklığı normal · en yüksek ${maxC.round()} °C', 'Sürüş boyunca normal aralıkta kaldı.', Level.ok));
    }
    if (minV != null) {
      out.add(minV < 13.0
          ? CheckItem('Şarj voltajı düştü · ${minV.toStringAsFixed(1).replaceAll('.', ',')} V', 'Sürüşte şarj zayıfladı; alternatör veya kayış kontrol edilmeli.', Level.warn)
          : const CheckItem('Şarj sistemi sürüşte iyi', 'Voltaj normal aralıkta kaldı.', Level.ok));
    }
    try {
      out.addAll(await _codes());
    } catch (_) {}
    await _save(out);
    if (mounted) {
      setState(() {
        _results = out;
        _running = false;
        _driveStart = null;
      });
    }
  }

  // ------------------------------------------------------------ kayıt

  Future<void> _save(List<CheckItem> items) async {
    if (items.isEmpty) return;
    final bad = items.where((i) => i.level == Level.bad).length;
    final warn = items.where((i) => i.level == Level.warn).length;
    final verdict = bad > 0 ? '$bad sorun' : warn > 0 ? '$warn uyarı' : 'sorun yok';
    await Garage.instance.addHistory(
      kind: 'check',
      title: '${widget.kind.title.replaceAll('?', '')} · $verdict',
      detail: items.map((i) => '• ${i.title}: ${i.detail}').join('\n'),
      severity: bad > 0 ? Severity.urgent : warn > 0 ? Severity.watch : null,
    );
  }

  // ------------------------------------------------------------ arayüz

  @override
  Widget build(BuildContext context) {
    final k = widget.kind;
    final driving = _driveStart != null;
    return Scaffold(
      appBar: AppBar(title: Text(k.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Text(k.intro, style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.muted)),
            const SizedBox(height: 16),
            if ((k == CheckKind.buyer || k == CheckKind.km) && _results == null) ...[
              TextField(
                controller: _kmC,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Göstergedeki kilometre'),
              ),
              const SizedBox(height: 14),
            ],
            if (driving) _DriveLive(start: _driveStart!, live: _live, samples: _samples.length),
            if (_running)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Row(children: [
                  const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
                  const SizedBox(width: 14),
                  Expanded(child: Text(_step.isEmpty ? 'Kontrol ediliyor…' : _step)),
                ]),
              )
            else if (driving)
              FilledButton(onPressed: _stopDrive, child: const Text('Sürüşü bitir ve özetle'))
            else if (_results == null)
              FilledButton(
                onPressed: _start,
                child: Text(k == CheckKind.drive ? 'Sürüşü başlat' : 'Kontrolü başlat'),
              ),
            if (_results != null) ...[
              for (final i in _results!) _ResultRow(i),
              if (k == CheckKind.road) ...[
                const SizedBox(height: 12),
                const SectionLabel('Senin bakman gerekenler'),
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (final m in _roadManual)
                      CheckboxListTile(
                        value: _manual[m] ?? false,
                        onChanged: (v) => setState(() => _manual[m] = v ?? false),
                        title: Text(m, style: const TextStyle(fontSize: 13)),
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: AppColors.navy,
                        dense: true,
                      ),
                  ]),
                ),
              ],
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _results = null),
                    child: const Text('Tekrar'),
                  ),
                ),
                if (_results!.any((i) => i.level == Level.bad || i.level == Level.warn)) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ServicesScreen(standalone: true)),
                      ),
                      child: const Text('Servis bul'),
                    ),
                  ),
                ],
              ]),
              const SizedBox(height: 10),
              const DisclaimerText(),
            ],
          ],
        ),
      ),
    );
  }
}

class _DriveLive extends StatelessWidget {
  final DateTime start;
  final LiveSnapshot live;
  final int samples;
  const _DriveLive({required this.start, required this.live, required this.samples});

  String _f(double? v, [int d = 0]) => v == null ? '–' : v.toStringAsFixed(d).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final sec = DateTime.now().difference(start).inSeconds;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Kaydediliyor · ${sec ~/ 60} dk ${sec % 60} sn', style: const TextStyle(fontWeight: FontWeight.w500)),
        const SizedBox(height: 10),
        Wrap(spacing: 18, runSpacing: 8, children: [
          Text('Hız ${_f(live.speedKmh)} km/s'),
          Text('Devir ${_f(live.rpm)}'),
          Text('Motor ${_f(live.coolantC)} °C'),
          Text('Voltaj ${_f(live.batteryV, 1)} V'),
        ]),
        const SizedBox(height: 8),
        Text('$samples ölçüm', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      ]),
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  final CheckItem i;
  const _ResultRow(this.i);

  @override
  Widget build(BuildContext context) {
    final (icon, color, bg) = switch (i.level) {
      Level.ok => (Icons.check_circle_outline_rounded, AppColors.ok, AppColors.okBg),
      Level.warn => (Icons.error_outline_rounded, AppColors.warn, AppColors.warnBg),
      Level.bad => (Icons.cancel_outlined, AppColors.danger, AppColors.dangerBg),
      Level.info => (Icons.info_outline_rounded, AppColors.info, AppColors.infoBg),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        color: bg,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i.title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: color)),
              if (i.detail.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(i.detail, style: const TextStyle(fontSize: 13, height: 1.45, color: AppColors.text)),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ Akü testi

/// İki adımlı akü testi: motor kapalıyken dinlenme voltajı, motor çalışırken şarj voltajı.
class BatteryScreen extends StatefulWidget {
  final Vehicle vehicle;
  const BatteryScreen({super.key, required this.vehicle});

  @override
  State<BatteryScreen> createState() => _BatteryScreenState();
}

class _BatteryScreenState extends State<BatteryScreen> {
  final obd = ObdService.instance;
  double? _rest;
  double? _running;
  bool _busy = false;

  Future<double?> _measure() async {
    if (!ObdService.isSupportedPlatform) {
      showSnack(context, 'Akü testi adaptörle, mobil uygulamada çalışır.');
      return null;
    }
    if (!obd.isReady && !await showConnectSheet(context)) return null;
    setState(() => _busy = true);
    try {
      return await obd.readVoltage();
    } catch (e) {
      if (mounted) showSnack(context, 'Ölçülemedi: $e');
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _step1() async {
    final v = await _measure();
    if (v == null || !mounted) return;
    setState(() => _rest = v);
    await Garage.instance.setBattery(widget.vehicle, v);
  }

  Future<void> _step2() async {
    final v = await _measure();
    if (v == null || !mounted) return;
    setState(() => _running = v);
    final rest = _rest;
    await Garage.instance.addHistory(
      kind: 'battery',
      title: 'Akü testi · ${rest == null ? '' : '${_fmt(rest)} V dinlenme, '}${_fmt(v)} V şarj',
      detail: _verdict(),
      severity: (rest != null && rest < 12.2) || v < 13.2 ? Severity.watch : null,
      vehicle: widget.vehicle,
    );
  }

  String _fmt(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

  String _verdict() {
    final parts = <String>[];
    final r = _rest, c = _running;
    if (r != null) {
      parts.add(r >= 12.6
          ? 'Akü dolu.'
          : r >= 12.4
              ? 'Akü iyi durumda.'
              : r >= 12.2
                  ? 'Akü zayıf; birkaç ay içinde değişim gerekebilir.'
                  : 'Akü boş ya da ömrünü doldurmuş; şarj edip tekrar test et.');
    }
    if (c != null) {
      parts.add(c < 13.2
          ? 'Motor çalışırken şarj zayıf: alternatör veya kayış kontrol edilmeli.'
          : c > 15
              ? 'Aşırı şarj: voltaj regülatörü kontrol edilmeli.'
              : 'Şarj sistemi normal çalışıyor.');
    }
    return parts.join(' ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Akü testi')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
          const Text('İki adımda aküyü ve şarj sistemini kontrol eder. Adaptör takılı olmalı.',
              style: TextStyle(fontSize: 13, height: 1.5, color: AppColors.muted)),
          const SizedBox(height: 16),
          _StepCard(
            n: 1,
            title: 'Motor kapalı, kontak açık',
            value: _rest == null ? null : '${_fmt(_rest!)} V · ${batteryLabel(_rest!)}',
            button: 'Ölç',
            onPressed: _busy ? null : _step1,
          ),
          const SizedBox(height: 10),
          _StepCard(
            n: 2,
            title: 'Şimdi motoru çalıştır',
            value: _running == null ? null : '${_fmt(_running!)} V',
            button: 'Ölç',
            onPressed: _busy || _rest == null ? null : _step2,
          ),
          if (_rest != null || _running != null) ...[
            const SizedBox(height: 16),
            Panel(color: AppColors.infoBg, child: Text(_verdict(), style: const TextStyle(fontSize: 14, height: 1.5))),
          ],
          const SizedBox(height: 12),
          const DisclaimerText('Voltaj ölçümü akünün durumu hakkında fikir verir; kesin sonuç için akü test cihazıyla ölçüm gerekir.'),
        ]),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final int n;
  final String title;
  final String? value;
  final String button;
  final VoidCallback? onPressed;
  const _StepCard({required this.n, required this.title, required this.value, required this.button, required this.onPressed});

  @override
  Widget build(BuildContext context) => Panel(
        child: Row(children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle),
            child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
              if (value != null) Text(value!, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
            ]),
          ),
          SizedBox(
            width: 88,
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
              onPressed: onPressed,
              child: Text(button),
            ),
          ),
        ]),
      );
}
